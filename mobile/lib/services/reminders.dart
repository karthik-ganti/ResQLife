import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/appointment.dart';
import '../models/medicine.dart';

/// Local (on-phone) reminders for medicines and appointments. Works offline and costs nothing.
///
/// Strategy: whenever medicines or appointments change, [syncAll] cancels every scheduled
/// reminder and schedules them again from the current data. Simple and never leaves stale alarms.
class Reminders {
  Reminders._();

  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<NotificationResponse>.broadcast();
  bool _ready = false;
  bool _exact = false;

  /// Notification taps and button presses ("taken", "snooze"), handled by the app.
  Stream<NotificationResponse> get taps => _taps.stream;

  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _medicineChannel = AndroidNotificationDetails(
    'medicine_reminders',
    'Medicine reminders',
    channelDescription: 'Time to take your medicine',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    actions: [
      AndroidNotificationAction('taken', 'Taken', showsUserInterface: true),
      AndroidNotificationAction('snooze', 'Snooze 10 min', showsUserInterface: true),
    ],
  );

  static const _appointmentChannel = AndroidNotificationDetails(
    'appointment_reminders',
    'Appointment reminders',
    channelDescription: 'Upcoming doctor visits and checkups',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
  );

  /// Rings like a phone call, full screen over the lock screen, until answered or 60 s pass.
  static final _callChannel = AndroidNotificationDetails(
    'reminder_calls',
    'Reminder calls',
    channelDescription: 'The ResQLife assistant calls you before appointments',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.call,
    fullScreenIntent: true,
    ongoing: true,
    timeoutAfter: 60000,
    sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: keep ringing
    actions: const [
      AndroidNotificationAction('answer', 'Answer', showsUserInterface: true, cancelNotification: true),
      AndroidNotificationAction('decline', 'Decline', showsUserInterface: true, cancelNotification: true),
    ],
  );

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: _taps.add,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      // The app was opened from a notification; deliver it once listeners are attached.
      Future<void>.delayed(const Duration(milliseconds: 800), () => _taps.add(response));
    }
    _ready = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Whether reminders fire at the exact minute. Without it Android may delay them a few minutes.
  bool get exactAllowed => _exact;

  /// Asks for the notification permission (Android 13+; the system shows the prompt only once).
  Future<void> requestPermissions() async {
    if (!supported) return;
    await init();
    await _android?.requestNotificationsPermission();
    _exact = await _android?.canScheduleExactNotifications() ?? false;
  }

  /// Opens the system screen for exact alarms (Android 12+). Call only when the user asks.
  Future<bool> requestExactAlarms() async {
    if (!supported) return false;
    await init();
    await _android?.requestExactAlarmsPermission();
    _exact = await _android?.canScheduleExactNotifications() ?? false;
    return _exact;
  }

  AndroidScheduleMode get _mode =>
      _exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

  Future<void> syncAll({required List<Medicine> medicines, required List<Appointment> appointments}) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAllPendingNotifications();
    final now = tz.TZDateTime.now(tz.local);

    for (final m in medicines) {
      if (m.id == null || !m.active) continue;
      if (m.endDate != null && m.endDate!.isBefore(DateTime(now.year, now.month, now.day))) continue;
      final body = [m.dosage, m.instructions].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
      for (final t in m.times) {
        // Every day: one daily alarm per time. Some days: one weekly alarm per day and time.
        final days = m.everyDay ? [0] : m.daysOfWeek;
        for (final day in days) {
          final first = _nextInstance(now, t.hour, t.minute, weekday: day == 0 ? null : day,
              notBefore: m.startDate);
          await _plugin.zonedSchedule(
            id: notificationId('med|${m.id}|${t.hour}:${t.minute}|$day'),
            scheduledDate: first,
            notificationDetails: const NotificationDetails(android: _medicineChannel),
            androidScheduleMode: _mode,
            title: 'Time for ${m.name}',
            body: body.isEmpty ? 'Tap Taken once you have had it.' : body,
            payload: 'dose|${m.id}|${t.hour}:${t.minute}',
            matchDateTimeComponents:
                m.everyDay ? DateTimeComponents.time : DateTimeComponents.dayOfWeekAndTime,
          );
        }
      }
    }

    for (final a in appointments) {
      if (a.id == null || !a.isOpen) continue;
      final at = tz.TZDateTime.from(a.scheduledAt, tz.local);
      final where = [a.doctorName, a.hospital].whereType<String>().where((s) => s.isNotEmpty).join(', ');
      for (final (label, before) in [('tomorrow', const Duration(days: 1)), ('in 2 hours', const Duration(hours: 2))]) {
        final fireAt = at.subtract(before);
        if (!fireAt.isAfter(now)) continue;
        // The day-before reminder is a call; so is the 2-hour one if the patient asked to be called later.
        final asCall = a.callReminder && (before.inDays == 1 || a.status == 'callback_requested');
        if (asCall) {
          await _scheduleCall(a, fireAt, attempt: before.inDays == 1 ? 1 : 2);
          continue;
        }
        await _plugin.zonedSchedule(
          id: notificationId('appt|${a.id}|${before.inMinutes}'),
          scheduledDate: fireAt,
          notificationDetails: const NotificationDetails(android: _appointmentChannel),
          androidScheduleMode: _mode,
          title: '${a.kind == 'checkup' ? 'Checkup' : 'Appointment'} $label: ${a.title}',
          body: where.isEmpty ? null : where,
          payload: 'appt|${a.id}',
        );
      }
    }
  }

  Future<void> _scheduleCall(Appointment a, tz.TZDateTime at, {required int attempt}) => _plugin.zonedSchedule(
        id: notificationId('call|${a.id}|$attempt'),
        scheduledDate: at,
        notificationDetails: NotificationDetails(android: _callChannel),
        androidScheduleMode: _mode,
        title: 'ResQLife assistant is calling',
        body: 'About: ${a.title}',
        payload: 'call|${a.id}|$attempt',
      );

  /// Calls again after [after] (when the patient said "later" or declined), if still before the visit.
  Future<void> scheduleCallRetry(Appointment a, {required int attempt, Duration after = const Duration(hours: 1)}) async {
    if (!supported || a.id == null) return;
    await init();
    final at = tz.TZDateTime.now(tz.local).add(after);
    if (!at.isBefore(tz.TZDateTime.from(a.scheduledAt, tz.local))) return;
    await _scheduleCall(a, at, attempt: attempt);
  }

  /// One-off reminder 10 minutes from now for a snoozed dose.
  Future<void> snooze(Medicine m, DateTime slot) async {
    if (!supported) return;
    await init();
    await _plugin.zonedSchedule(
      id: notificationId('snooze|${m.id}|${slot.toIso8601String()}'),
      scheduledDate: tz.TZDateTime.now(tz.local).add(const Duration(minutes: 10)),
      notificationDetails: const NotificationDetails(android: _medicineChannel),
      androidScheduleMode: _mode,
      title: 'Reminder: ${m.name}',
      body: 'You snoozed this dose 10 minutes ago.',
      payload: 'dose|${m.id}|${slot.hour}:${slot.minute}',
    );
  }

  /// The next time [hour]:[minute] occurs (on [weekday] if given), not before [notBefore].
  static tz.TZDateTime _nextInstance(tz.TZDateTime now, int hour, int minute,
      {int? weekday, DateTime? notBefore}) {
    var start = now;
    if (notBefore != null) {
      final nb = tz.TZDateTime(tz.local, notBefore.year, notBefore.month, notBefore.day);
      if (nb.isAfter(start)) start = nb;
    }
    var candidate = tz.TZDateTime(tz.local, start.year, start.month, start.day, hour, minute);
    while (!candidate.isAfter(now) || candidate.isBefore(start) ||
        (weekday != null && candidate.weekday != weekday)) {
      candidate = tz.TZDateTime(tz.local, candidate.year, candidate.month, candidate.day + 1, hour, minute);
    }
    return candidate;
  }
}

/// Stable 31-bit notification id from a string key (FNV-1a), the same on every run.
int notificationId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

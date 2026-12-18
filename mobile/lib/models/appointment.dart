const appointmentStatusLabels = {
  'scheduled': 'Scheduled',
  'confirmed': 'Confirmed',
  'callback_requested': 'Callback requested',
  'completed': 'Completed',
  'cancelled': 'Cancelled',
};

class Appointment {
  Appointment({
    this.id,
    required this.userId,
    this.kind = 'appointment',
    required this.title,
    this.doctorName,
    this.hospital,
    required this.scheduledAt,
    this.repeatRule = 'none',
    this.repeatIntervalDays,
    this.notes,
    this.callReminder = true,
    this.status = 'scheduled',
  });

  final String? id;
  final String userId;
  String kind; // appointment | checkup
  String title;
  String? doctorName;
  String? hospital;
  DateTime scheduledAt; // local time
  String repeatRule; // none | monthly | custom
  int? repeatIntervalDays;
  String? notes;
  bool callReminder;
  String status;

  bool get isOpen => status == 'scheduled' || status == 'confirmed' || status == 'callback_requested';
  bool get repeats => repeatRule != 'none';

  /// When the next visit falls, for repeating checkups (null if it does not repeat).
  DateTime? nextOccurrence() {
    switch (repeatRule) {
      case 'monthly':
        return addMonths(scheduledAt, 1);
      case 'custom':
        final days = repeatIntervalDays;
        return (days == null || days < 1) ? null : scheduledAt.add(Duration(days: days));
    }
    return null;
  }

  Appointment copyForNext() => Appointment(
        userId: userId,
        kind: kind,
        title: title,
        doctorName: doctorName,
        hospital: hospital,
        scheduledAt: nextOccurrence()!,
        repeatRule: repeatRule,
        repeatIntervalDays: repeatIntervalDays,
        notes: notes,
        callReminder: callReminder,
      );

  factory Appointment.fromMap(Map<String, dynamic> m) => Appointment(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        kind: (m['kind'] as String?) ?? 'appointment',
        title: m['title'] as String,
        doctorName: m['doctor_name'] as String?,
        hospital: m['hospital'] as String?,
        scheduledAt: DateTime.parse(m['scheduled_at'] as String).toLocal(),
        repeatRule: (m['repeat_rule'] as String?) ?? 'none',
        repeatIntervalDays: m['repeat_interval_days'] as int?,
        notes: m['notes'] as String?,
        callReminder: (m['call_reminder'] as bool?) ?? true,
        status: (m['status'] as String?) ?? 'scheduled',
      );

  Map<String, dynamic> toMap() => {
        'user_id': userId,
        'kind': kind,
        'title': title.trim(),
        'doctor_name': _blank(doctorName),
        'hospital': _blank(hospital),
        'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        'repeat_rule': repeatRule,
        'repeat_interval_days': repeatRule == 'custom' ? repeatIntervalDays : null,
        'notes': _blank(notes),
        'call_reminder': callReminder,
        'status': status,
      };
}

/// Same day next month; clamps to the month's last day (31 Jan + 1 month = 28/29 Feb).
DateTime addMonths(DateTime d, int months) {
  final firstOfTarget = DateTime(d.year, d.month + months, 1);
  final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
  final day = d.day > lastDay ? lastDay : d.day;
  return DateTime(firstOfTarget.year, firstOfTarget.month, day, d.hour, d.minute);
}

String? _blank(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

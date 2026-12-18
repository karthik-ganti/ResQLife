import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'config.dart';
import 'models/call_log.dart';
import 'router.dart';
import 'services/reminders.dart';
import 'theme.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
  }
  await Reminders.instance.init();
  runApp(ResQLifeApp(state: AppState()));
}

class ResQLifeApp extends StatefulWidget {
  const ResQLifeApp({super.key, required this.state});

  final AppState state;

  @override
  State<ResQLifeApp> createState() => _ResQLifeAppState();
}

class _ResQLifeAppState extends State<ResQLifeApp> {
  late final _router = buildRouter(widget.state);
  StreamSubscription<NotificationResponse>? _taps;

  @override
  void initState() {
    super.initState();
    _taps = Reminders.instance.taps.listen(_onNotification);
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  /// Payloads: `dose|medicineId|h:m`, `appt|appointmentId` and `call|appointmentId|attempt`.
  Future<void> _onNotification(NotificationResponse r) async {
    final parts = (r.payload ?? '').split('|');
    final state = widget.state;
    if (!state.signedIn || state.profile?.onboarded != true) return;
    if (parts.first == 'appt') {
      _router.push('/checkups');
      return;
    }
    if (parts.first == 'call' && parts.length >= 3) {
      final attempt = int.tryParse(parts[2]) ?? 1;
      if (r.actionId == 'decline') {
        await _declineCall(parts[1], attempt);
      } else {
        _router.push('/call?appt=${parts[1]}&attempt=$attempt');
      }
      return;
    }
    if (parts.first != 'dose' || parts.length < 3) return;

    final action = r.actionId;
    if (action != 'taken' && action != 'snooze') {
      _router.push('/medicines');
      return;
    }
    try {
      final meds = await state.medicines!.list(state.userId);
      final medicine = meds.where((m) => m.id == parts[1]).firstOrNull;
      if (medicine == null) return;
      final hm = parts[2].split(':');
      final now = DateTime.now();
      final slot = DateTime(now.year, now.month, now.day, int.parse(hm[0]), int.parse(hm[1]));
      if (action == 'taken') {
        await state.medicines!.logDose(medicine, slot, 'taken');
        _snack('${medicine.name} marked as taken');
      } else {
        await state.medicines!.logDose(medicine, slot, 'snoozed');
        await Reminders.instance.snooze(medicine, slot);
        _snack('Reminder snoozed for 10 minutes');
      }
    } catch (e) {
      _snack('Could not update the dose: $e');
    }
  }

  /// Declined: log it and ring once more in 15 minutes (at most 3 attempts).
  Future<void> _declineCall(String appointmentId, int attempt) async {
    final state = widget.state;
    try {
      final appt = await state.appointments!.get(appointmentId);
      if (appt == null) return;
      await state.calls!.log(CallLog(
        appointmentId: appointmentId,
        userId: state.userId,
        calledUserId: state.userId,
        attempt: attempt,
        outcome: 'declined',
        response: 'none',
      ));
      if (attempt < 3) {
        await Reminders.instance.scheduleCallRetry(appt, attempt: attempt + 1, after: const Duration(minutes: 15));
        _snack('Call declined. The assistant will call again in 15 minutes.');
      }
    } catch (e) {
      _snack('Could not record the call: $e');
    }
  }

  void _snack(String m) => scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'ResQLife',
        theme: buildTheme(),
        routerConfig: _router,
        scaffoldMessengerKey: scaffoldMessengerKey,
        debugShowCheckedModeBanner: false,
      );
}

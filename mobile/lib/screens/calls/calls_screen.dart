import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app_state.dart';
import '../../models/appointment.dart';
import '../../models/call_log.dart';
import '../../widgets/form_helpers.dart';

/// History of AI reminder calls, and a test call for the next appointment.
class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  List<CallLog> _calls = [];
  Appointment? _next;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = widget.state;
      final results = await Future.wait([s.calls!.history(), s.appointments!.list(s.userId)]);
      _calls = results[0] as List<CallLog>;
      final now = DateTime.now();
      _next = (results[1] as List<Appointment>)
          .where((a) => a.isOpen && a.callReminder && a.scheduledAt.isAfter(now))
          .firstOrNull;
    } catch (e) {
      _error = 'Could not load calls: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _testCall() async {
    final next = _next;
    if (next == null) return showSnack(context, 'Add an upcoming appointment with "Reminder call" on first.');
    await context.push('/call?appt=${next.id}&attempt=1');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI reminder calls')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('How it works', style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 6),
                        const Text('The day before each appointment your phone rings like a call. The ResQLife '
                            'assistant reads out the details in your language and you answer "yes" or "later". '
                            'If you say later, it calls again. Turn calls on or off for each appointment in Checkups.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _testCall,
                          icon: const Icon(Icons.phone_in_talk),
                          label: Text(_next == null ? 'Try a test call' : 'Test call for "${_next!.title}"'),
                        ),
                      ]),
                    ),
                  ),
                  if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!)),
                  if (_calls.isEmpty && _error == null)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No calls yet.', textAlign: TextAlign.center),
                    ),
                  for (final c in _calls) _CallTile(call: c, me: widget.state.userId),
                ],
              ),
            ),
    );
  }
}

class _CallTile extends StatelessWidget {
  const _CallTile({required this.call, required this.me});

  final CallLog call;
  final String me;

  @override
  Widget build(BuildContext context) {
    final (icon, colour, label) = switch ((call.outcome, call.response)) {
      ('answered', 'confirm') => (Icons.check_circle, Colors.green, 'Confirmed'),
      ('answered', 'callback') => (Icons.schedule, Colors.orange, 'Asked to call later'),
      ('answered', _) => (Icons.call, Colors.blueGrey, 'Answered'),
      ('declined', _) => (Icons.call_end, Colors.orange, 'Declined'),
      ('missed', _) => (Icons.phone_missed, Colors.red, 'Missed'),
      _ => (Icons.ring_volume, Colors.blueGrey, 'Ringing'),
    };
    final about = call.appointmentTitle ?? 'Appointment';
    final who = call.toCaretaker ? (call.calledUserId == me ? 'You were called as caretaker' : 'Your caretaker was called') : null;
    return Card(
      child: ListTile(
        leading: Icon(icon, color: colour),
        title: Text('$label · $about'),
        subtitle: Text([
          DateFormat('d MMM, h:mm a').format(call.rangAt),
          if (call.attempt > 1) 'attempt ${call.attempt}',
          if (who != null) who,
          if ((call.speechText ?? '').isNotEmpty) 'said "${call.speechText}"',
        ].join(' · ')),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../models/appointment.dart';
import '../../widgets/form_helpers.dart';

/// Upcoming and past doctor appointments and health checkups.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  List<Appointment> _all = [];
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
      _all = await widget.state.appointments!.list(widget.state.userId);
    } catch (e) {
      _error = 'Could not load visits: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openForm([Appointment? a]) async {
    final changed = await context.push<bool>('/checkups/edit', extra: a);
    if (changed == true) _load();
  }

  Future<void> _complete(Appointment a) async {
    try {
      final next = await widget.state.appointments!.complete(a);
      await widget.state.syncReminders();
      if (mounted) {
        showSnack(context, next == null ? 'Marked as done' : 'Done. Next visit booked for ${dateTimeLabel.format(next.scheduledAt)}');
      }
      _load();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  Future<void> _cancel(Appointment a) async {
    if (!await confirm(context, 'Cancel this visit?', a.title, action: 'Cancel visit')) return;
    a.status = 'cancelled';
    try {
      await widget.state.appointments!.save(a);
      await widget.state.syncReminders();
      _load();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final upcoming = _all.where((a) => a.isOpen && a.scheduledAt.isAfter(now.subtract(const Duration(hours: 6)))).toList();
    final past = _all.where((a) => !upcoming.contains(a)).toList().reversed.toList();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Checkups & appointments'),
          bottom: TabBar(tabs: [Tab(text: 'Upcoming (${upcoming.length})'), const Tab(text: 'History')]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add),
          label: const Text('New visit'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                : TabBarView(children: [_list(upcoming, upcoming: true), _list(past, upcoming: false)]),
      ),
    );
  }

  Widget _list(List<Appointment> items, {required bool upcoming}) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(upcoming ? 'No upcoming visits. Tap "New visit" to add one.' : 'No past visits yet.',
              textAlign: TextAlign.center),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [for (final a in items) _card(a, upcoming)],
      ),
    );
  }

  Widget _card(Appointment a, bool upcoming) {
    final where = [a.doctorName, a.hospital].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final overdue = a.isOpen && a.scheduledAt.isBefore(DateTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
            leading: CircleAvatar(child: Icon(a.kind == 'checkup' ? Icons.monitor_heart : Icons.person)),
            title: Text(a.title),
            subtitle: Text([
              dateTimeLabel.format(a.scheduledAt),
              if (where.isNotEmpty) where,
              if (a.repeats) a.repeatRule == 'monthly' ? 'Repeats monthly' : 'Repeats every ${a.repeatIntervalDays} days',
            ].join('\n')),
            isThreeLine: true,
            trailing: Chip(
              label: Text(overdue ? 'Overdue' : appointmentStatusLabels[a.status] ?? a.status),
              visualDensity: VisualDensity.compact,
            ),
            onTap: () => _openForm(a),
          ),
          if (a.isOpen)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: () => _complete(a),
                  icon: const Icon(Icons.check),
                  label: const Text('Done'),
                ),
                OutlinedButton(onPressed: () => _cancel(a), child: const Text('Cancel visit')),
              ]),
            ),
        ]),
      ),
    );
  }
}

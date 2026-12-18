import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../logic/dose_schedule.dart';
import '../../models/medicine.dart';
import '../../services/reminders.dart';
import '../../widgets/form_helpers.dart';

/// Today's doses (Taken / Skip / Snooze) and the list of the user's medicines.
class MedicinesScreen extends StatefulWidget {
  const MedicinesScreen({super.key, required this.state});

  final AppState state;

  @override
  State<MedicinesScreen> createState() => _MedicinesScreenState();
}

class _MedicinesScreenState extends State<MedicinesScreen> {
  List<Medicine> _medicines = [];
  List<DoseSlot> _today = [];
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
      final repo = widget.state.medicines!;
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day);
      final meds = await repo.list(widget.state.userId);
      final logs = await repo.logsBetween(widget.state.userId, start, start.add(const Duration(days: 1)));
      setState(() {
        _medicines = meds;
        _today = dosesForDay(meds, logs, now, now: now);
      });
    } catch (e) {
      setState(() => _error = 'Could not load medicines: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _mark(DoseSlot slot, String status) async {
    try {
      await widget.state.medicines!.logDose(slot.medicine, slot.at, status);
      if (status == 'snoozed') await Reminders.instance.snooze(slot.medicine, slot.at);
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  Future<void> _openForm([Medicine? m]) async {
    final changed = await context.push<bool>('/medicines/edit', extra: m);
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Medicines'),
          bottom: const TabBar(tabs: [Tab(text: 'Today'), Tab(text: 'My medicines')]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add),
          label: const Text('Add medicine'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                : TabBarView(children: [_todayTab(), _listTab()]),
      ),
    );
  }

  Widget _todayTab() {
    if (_today.isEmpty) {
      return _empty(Icons.event_available, 'No doses today', 'Add a medicine with reminder times to see it here.');
    }
    final score = adherence(_today);
    final taken = _today.where((s) => s.state == DoseState.taken).length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (Reminders.instance.supported && !Reminders.instance.exactAllowed)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.alarm),
                title: const Text('Reminders may arrive a few minutes late'),
                subtitle: const Text('Allow exact alarms so they ring on time.'),
                trailing: TextButton(
                  onPressed: () async {
                    if (await Reminders.instance.requestExactAlarms()) {
                      await widget.state.syncReminders();
                    }
                    if (mounted) setState(() {});
                  },
                  child: const Text('Allow'),
                ),
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.insights),
              title: Text('$taken of ${_today.length} doses taken today'),
              subtitle: Text(score == null ? 'No doses due yet' : 'On time so far: ${(score * 100).round()}%'),
            ),
          ),
          const SizedBox(height: 12),
          for (final s in _today) _doseTile(s),
        ],
      ),
    );
  }

  Widget _doseTile(DoseSlot s) {
    final (label, color, icon) = switch (s.state) {
      DoseState.taken => ('Taken', Colors.green, Icons.check_circle),
      DoseState.skipped => ('Skipped', Colors.grey, Icons.remove_circle_outline),
      DoseState.snoozed => ('Snoozed', Colors.orange, Icons.snooze),
      DoseState.due => ('Due now', Colors.red, Icons.alarm),
      DoseState.missed => ('Missed', Colors.red.shade900, Icons.error_outline),
      DoseState.upcoming => ('Upcoming', Colors.blueGrey, Icons.schedule),
    };
    final time = formatTime(TimeOfDay.fromDateTime(s.at));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text('${s.medicine.name}${s.medicine.dosage == null ? '' : ' · ${s.medicine.dosage}'}'),
        subtitle: Text('$time · $label${s.medicine.instructions == null ? '' : '\n${s.medicine.instructions}'}'),
        isThreeLine: s.medicine.instructions != null,
        trailing: PopupMenuButton<String>(
          tooltip: 'Mark dose',
          onSelected: (status) => _mark(s, status),
          itemBuilder: (_) => [
            if (s.state != DoseState.taken) const PopupMenuItem(value: 'taken', child: Text('Taken')),
            if (s.state != DoseState.skipped) const PopupMenuItem(value: 'skipped', child: Text('Skip')),
            if (s.state != DoseState.taken) const PopupMenuItem(value: 'snoozed', child: Text('Snooze 10 min')),
          ],
          child: s.needsAction || s.state == DoseState.upcoming
              ? const Chip(label: Text('Mark'))
              : const Icon(Icons.more_vert),
        ),
      ),
    );
  }

  Widget _listTab() {
    if (_medicines.isEmpty) {
      return _empty(Icons.medication, 'No medicines yet', 'Tap "Add medicine" to set up reminders.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          for (final m in _medicines)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(child: Icon(m.active ? Icons.medication : Icons.pause)),
                title: Text(m.name),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.scheduleLabel),
                  if (m.lowStock)
                    Text('Only ${m.stockCount} left: time to refill',
                        style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                  if (m.expiresWithin(30))
                    Text(
                      m.expiresWithin(0)
                          ? 'Expired on ${dateLabel.format(m.expiryDate!)}'
                          : 'Expires ${dateLabel.format(m.expiryDate!)}',
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                ]),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openForm(m),
              ),
            ),
        ],
      ),
    );
  }

  Widget _empty(IconData icon, String title, String hint) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(hint, textAlign: TextAlign.center),
          ]),
        ),
      );
}

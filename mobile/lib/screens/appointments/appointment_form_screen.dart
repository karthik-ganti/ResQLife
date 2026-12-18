import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../models/appointment.dart';
import '../../widgets/form_helpers.dart';

class AppointmentFormScreen extends StatefulWidget {
  const AppointmentFormScreen({super.key, required this.state, this.appointment});

  final AppState state;
  final Appointment? appointment; // null = new

  @override
  State<AppointmentFormScreen> createState() => _AppointmentFormScreenState();
}

class _AppointmentFormScreenState extends State<AppointmentFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Appointment _a = widget.appointment ??
      Appointment(
        userId: widget.state.userId,
        title: '',
        scheduledAt: DateTime.now().add(const Duration(days: 1)).copyWith(hour: 10, minute: 0, second: 0),
      );
  late final _title = TextEditingController(text: _a.title);
  late final _doctor = TextEditingController(text: _a.doctorName);
  late final _hospital = TextEditingController(text: _a.hospital);
  late final _notes = TextEditingController(text: _a.notes);
  late final _interval = TextEditingController(text: _a.repeatIntervalDays?.toString() ?? '90');
  bool _saving = false;

  bool get _isNew => widget.appointment == null;

  @override
  void dispose() {
    for (final c in [_title, _doctor, _hospital, _notes, _interval]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _a.scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_a.scheduledAt));
    if (time == null) return;
    setState(() => _a.scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    _a
      ..title = _title.text
      ..doctorName = _doctor.text
      ..hospital = _hospital.text
      ..notes = _notes.text
      ..repeatIntervalDays = _a.repeatRule == 'custom' ? parseIntOrNull(_interval.text) : null;
    setState(() => _saving = true);
    try {
      await widget.state.appointments!.save(_a);
      await widget.state.syncReminders();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete "${_a.title}"?', 'Its reminders will be removed.')) return;
    try {
      await widget.state.appointments!.delete(_a.id!);
      await widget.state.syncReminders();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New visit' : 'Edit visit'),
        actions: [
          if (!_isNew) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'appointment', label: Text('Doctor appointment'), icon: Icon(Icons.person)),
                ButtonSegment(value: 'checkup', label: Text('Health checkup'), icon: Icon(Icons.monitor_heart)),
              ],
              selected: {_a.kind},
              onSelectionChanged: (s) => setState(() {
                _a.kind = s.first;
                if (_isNew && _a.kind == 'checkup' && _a.repeatRule == 'none') _a.repeatRule = 'monthly';
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              decoration: InputDecoration(
                labelText: 'Title',
                hintText: _a.kind == 'checkup' ? 'Monthly sugar test' : 'Cardiology follow-up',
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _doctor, decoration: const InputDecoration(labelText: 'Doctor (optional)')),
            const SizedBox(height: 12),
            TextFormField(
                controller: _hospital, decoration: const InputDecoration(labelText: 'Hospital / lab (optional)')),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDateTime,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Date and time', suffixIcon: Icon(Icons.event)),
                child: Text(dateTimeLabel.format(_a.scheduledAt)),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _a.repeatRule,
              decoration: const InputDecoration(labelText: 'Repeat'),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('Does not repeat')),
                DropdownMenuItem(value: 'monthly', child: Text('Every month')),
                DropdownMenuItem(value: 'custom', child: Text('Every few days…')),
              ],
              onChanged: (v) => setState(() => _a.repeatRule = v ?? 'none'),
            ),
            if (_a.repeatRule == 'custom') ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _interval,
                decoration: const InputDecoration(labelText: 'Repeat every (days)'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return (n == null || n < 1 || n > 730) ? '1-730 days' : null;
                },
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('AI reminder call'),
              subtitle: const Text('Your phone rings the day before; say "confirm" or "call back".'),
              value: _a.callReminder,
              onChanged: (v) => setState(() => _a.callReminder = v),
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)', hintText: 'Fasting required'),
              maxLines: 2,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: _saving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

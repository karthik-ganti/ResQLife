import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../models/medicine.dart';
import '../../widgets/form_helpers.dart';

/// Add or edit a medicine and its reminder times.
class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({super.key, required this.state, this.medicine});

  final AppState state;
  final Medicine? medicine; // null = new

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Medicine _m = widget.medicine ?? Medicine(userId: widget.state.userId, name: '');
  late final _name = TextEditingController(text: _m.name);
  late final _composition = TextEditingController(text: _m.composition);
  late final _dosage = TextEditingController(text: _m.dosage);
  late final _instructions = TextEditingController(text: _m.instructions);
  late final _stock = TextEditingController(text: _m.stockCount?.toString());
  late final _refill = TextEditingController(text: _m.refillThreshold?.toString());
  late final _doctor = TextEditingController(text: _m.prescribedBy);
  late List<TimeOfDay> _times = [..._m.times];
  late List<int> _days = [..._m.daysOfWeek];
  bool _saving = false;

  /// Also true for a prefilled medicine (from a prescription or a scan) that is not saved yet.
  bool get _isNew => _m.id == null;

  @override
  void dispose() {
    for (final c in [_name, _composition, _dosage, _instructions, _stock, _refill, _doctor]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _times.isEmpty ? const TimeOfDay(hour: 8, minute: 0) : _times.last,
      helpText: 'Reminder time',
    );
    if (picked == null) return;
    if (_times.any((t) => compareTimes(t, picked) == 0)) return;
    setState(() => _times = [..._times, picked]..sort(compareTimes));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_times.isEmpty) return showSnack(context, 'Add at least one reminder time');
    if (_days.isEmpty) return showSnack(context, 'Pick at least one day');
    if (_m.endDate != null && _m.endDate!.isBefore(_m.startDate)) {
      return showSnack(context, 'End date is before the start date');
    }
    _m
      ..name = _name.text
      ..composition = _composition.text
      ..dosage = _dosage.text
      ..instructions = _instructions.text
      ..prescribedBy = _doctor.text
      ..stockCount = parseIntOrNull(_stock.text)
      ..refillThreshold = parseIntOrNull(_refill.text)
      ..times = _times
      ..daysOfWeek = (_days..sort());
    setState(() => _saving = true);
    try {
      await widget.state.medicines!.save(_m);
      await widget.state.syncReminders();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete ${_m.name}?', 'Its reminders and dose history will be removed.')) return;
    try {
      await widget.state.medicines!.delete(_m.id!);
      await widget.state.syncReminders();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bold = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add medicine' : 'Edit medicine'),
        actions: [
          if (!_isNew) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Medicine name', hintText: 'e.g. Dolo 650'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _composition,
              decoration: const InputDecoration(labelText: 'Composition (optional)', hintText: 'Paracetamol 650mg'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _dosage,
                  decoration: const InputDecoration(labelText: 'Dose', hintText: '1 tablet'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _m.form,
                  decoration: const InputDecoration(labelText: 'Form'),
                  items: [for (final e in medicineForms.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) => setState(() => _m.form = v ?? 'tablet'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _instructions,
              decoration: const InputDecoration(labelText: 'Instructions (optional)', hintText: 'After food'),
            ),
            const SizedBox(height: 20),
            Text('Reminder times', style: bold),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final t in _times)
                InputChip(
                  label: Text(formatTime(t)),
                  onDeleted: () => setState(() => _times = _times.where((x) => x != t).toList()),
                ),
              ActionChip(avatar: const Icon(Icons.add_alarm, size: 18), label: const Text('Add time'), onPressed: _addTime),
            ]),
            const SizedBox(height: 16),
            Text('Days', style: bold),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final e in weekdayShort.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: _days.contains(e.key),
                  onSelected: (on) =>
                      setState(() => _days = on ? [..._days, e.key] : _days.where((d) => d != e.key).toList()),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: DateField(
                  label: 'Start date',
                  value: _m.startDate,
                  onChanged: (d) => setState(() => _m.startDate = d ?? _m.startDate),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DateField(
                  label: 'End date',
                  value: _m.endDate,
                  clearable: true,
                  onChanged: (d) => setState(() => _m.endDate = d),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            Text('Stock and expiry (optional)', style: bold),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _intField(_stock, 'Tablets left')),
              const SizedBox(width: 12),
              Expanded(child: _intField(_refill, 'Warn me at')),
            ]),
            const SizedBox(height: 12),
            DateField(
              label: 'Expiry date',
              value: _m.expiryDate,
              clearable: true,
              onChanged: (d) => setState(() => _m.expiryDate = d),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _doctor, decoration: const InputDecoration(labelText: 'Prescribed by (optional)')),
            if (!_isNew)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: const Text('Turn off to pause reminders without deleting'),
                value: _m.active,
                onChanged: (v) => setState(() => _m.active = v),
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

  Widget _intField(TextEditingController c, String label) => TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label),
        keyboardType: TextInputType.number,
        validator: (v) {
          if (v == null || v.trim().isEmpty) return null;
          final n = int.tryParse(v.trim());
          return (n == null || n < 0) ? 'Whole number' : null;
        },
      );
}

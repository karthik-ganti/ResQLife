import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../models/blood.dart';
import '../../models/profile.dart';
import '../../services/location.dart';
import '../../widgets/form_helpers.dart';

class BloodRequestFormScreen extends StatefulWidget {
  const BloodRequestFormScreen({super.key, required this.state});

  final AppState state;

  @override
  State<BloodRequestFormScreen> createState() => _BloodRequestFormScreenState();
}

class _BloodRequestFormScreenState extends State<BloodRequestFormScreen> {
  final _form = GlobalKey<FormState>();
  final _patient = TextEditingController();
  final _hospital = TextEditingController();
  String? _group;
  int _units = 1;
  String _urgency = 'urgent';
  DateTime? _neededBy;
  LatLngPoint? _where;
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _patient.dispose();
    _hospital.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      _where = await currentLocation();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_where == null) return showSnack(context, 'Your location is needed to find donors nearby.');
    setState(() => _saving = true);
    try {
      final created = await widget.state.blood!.createRequest(BloodRequest(
        requesterId: widget.state.userId,
        patientName: _patient.text,
        bloodGroup: _group!,
        units: _units,
        hospitalName: _hospital.text,
        lat: _where!.lat,
        lng: _where!.lng,
        urgency: _urgency,
        neededBy: _neededBy,
      ));
      if (mounted) context.pop(created);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not create the request: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Request blood')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _patient,
                decoration: const InputDecoration(labelText: 'Patient name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _group,
                    decoration: const InputDecoration(labelText: 'Blood group needed'),
                    items: [for (final b in bloodGroups) DropdownMenuItem(value: b, child: Text(b))],
                    onChanged: (v) => setState(() => _group = v),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _units,
                    decoration: const InputDecoration(labelText: 'Units'),
                    items: [for (var i = 1; i <= 10; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                    onChanged: (v) => setState(() => _units = v ?? 1),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: _hospital,
                decoration: const InputDecoration(labelText: 'Hospital (where to donate)'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: [
                  for (final e in urgencyLabels.entries) ButtonSegment(value: e.key, label: Text(e.value)),
                ],
                selected: {_urgency},
                onSelectionChanged: (v) => setState(() => _urgency = v.first),
              ),
              const SizedBox(height: 12),
              DateField(
                label: 'Needed by (optional)',
                value: _neededBy,
                first: DateTime.now(),
                last: DateTime.now().add(const Duration(days: 60)),
                clearable: true,
                onChanged: (d) => setState(() => _neededBy = d),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place),
                title: Text(_where == null ? 'Location not found yet' : 'Donors will be searched near you'),
                subtitle: const Text('Use this where the patient is, e.g. at the hospital.'),
                trailing: _locating
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(icon: const Icon(Icons.my_location), onPressed: _locate),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: _saving
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Create request'),
              ),
            ],
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app_state.dart';
import '../../models/profile.dart';

/// First-run onboarding and later "Edit profile": health details plus emergency contacts.
class ProfileFormScreen extends StatefulWidget {
  const ProfileFormScreen({super.key, required this.state, this.onboarding = false});

  final AppState state;
  final bool onboarding;

  @override
  State<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ContactFields {
  _ContactFields([EmergencyContact? c])
      : name = TextEditingController(text: c?.name),
        phone = TextEditingController(text: c?.phone),
        relation = TextEditingController(text: c?.relation);

  final TextEditingController name, phone, relation;

  void dispose() {
    name.dispose();
    phone.dispose();
    relation.dispose();
  }
}

class _ProfileFormScreenState extends State<ProfileFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Profile _p = widget.state.profile!;
  late final _name = TextEditingController(text: _p.fullName);
  late final _phone = TextEditingController(text: _p.phone);
  late final _height = TextEditingController(text: _p.heightCm?.toStringAsFixed(0));
  late final _weight = TextEditingController(text: _p.weightKg?.toStringAsFixed(0));
  late final _allergies = TextEditingController(text: _p.allergies.join(', '));
  final List<_ContactFields> _contacts = [];
  bool _loadingContacts = true;
  bool _saving = false;

  static final _phoneRe = RegExp(r'^\+?[0-9 ]{10,15}$');

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    try {
      final list = await widget.state.repo!.contacts(_p.id);
      _contacts.addAll(list.map(_ContactFields.new));
    } catch (_) {
      // Leave the list empty; saving will still work.
    }
    if (_contacts.isEmpty) _contacts.add(_ContactFields());
    if (mounted) setState(() => _loadingContacts = false);
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _height, _weight, _allergies]) {
      c.dispose();
    }
    for (final c in _contacts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _p.dateOfBirth ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 110),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked != null) setState(() => _p.dateOfBirth = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_p.dateOfBirth == null) {
      _show('Please pick your date of birth');
      return;
    }
    final contacts = _contacts
        .where((c) => c.name.text.trim().isNotEmpty || c.phone.text.trim().isNotEmpty)
        .map((c) => EmergencyContact(name: c.name.text, phone: c.phone.text, relation: c.relation.text))
        .toList();
    if (contacts.isEmpty) {
      _show('Add at least one emergency contact');
      return;
    }

    _p
      ..fullName = _name.text
      ..phone = _phone.text.trim().isEmpty ? null : _phone.text
      ..heightCm = double.tryParse(_height.text)
      ..weightKg = double.tryParse(_weight.text)
      ..allergies = _allergies.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
      ..onboarded = true;

    setState(() => _saving = true);
    try {
      await widget.state.repo!.save(_p);
      await widget.state.repo!.replaceContacts(_p.id, contacts);
      await widget.state.reloadProfile();
      if (mounted && !widget.onboarding) {
        _show('Profile saved');
        context.pop();
      }
    } catch (e) {
      _show('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _show(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.onboarding ? 'Set up your profile' : 'Edit profile'),
        actions: [
          if (widget.onboarding) TextButton(onPressed: widget.state.signOut, child: const Text('Sign out')),
        ],
      ),
      body: _loadingContacts
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (widget.onboarding)
                    const Text('These details power your emergency card, donor matching and diet advice. '
                        'Only you (and admins) can see them.'),
                  _section('About you'),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    decoration: const InputDecoration(labelText: 'Mobile number', hintText: '+91 98765 43210'),
                    keyboardType: TextInputType.phone,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty || _phoneRe.hasMatch(v.trim())) ? null : 'Invalid number',
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickDob,
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Date of birth', suffixIcon: Icon(Icons.calendar_today)),
                      child: Text(_p.dateOfBirth == null
                          ? 'Tap to pick'
                          : '${DateFormat('d MMM yyyy').format(_p.dateOfBirth!)}  (age ${_p.age})'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _p.sex,
                        decoration: const InputDecoration(labelText: 'Sex'),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('Male')),
                          DropdownMenuItem(value: 'female', child: Text('Female')),
                          DropdownMenuItem(value: 'other', child: Text('Other')),
                        ],
                        onChanged: (v) => setState(() => _p.sex = v),
                        validator: (v) => v == null ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _p.bloodGroup,
                        decoration: const InputDecoration(labelText: 'Blood group'),
                        items: [for (final b in bloodGroups) DropdownMenuItem(value: b, child: Text(b))],
                        onChanged: (v) => setState(() => _p.bloodGroup = v),
                        validator: (v) => v == null ? 'Required' : null,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _numberField(_height, 'Height (cm)', 100, 250)),
                    const SizedBox(width: 12),
                    Expanded(child: _numberField(_weight, 'Weight (kg)', 25, 300)),
                  ]),
                  _section('I use ResQLife as'),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'user', label: Text('Patient / donor'), icon: Icon(Icons.person)),
                      ButtonSegment(value: 'driver', label: Text('Ambulance driver'), icon: Icon(Icons.local_shipping)),
                    ],
                    selected: {_p.role == 'driver' ? 'driver' : 'user'},
                    onSelectionChanged: _p.role == 'admin' ? null : (s) => setState(() => _p.role = s.first),
                  ),
                  _section('Health'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final e in knownConditions.entries)
                        FilterChip(
                          label: Text(e.value),
                          selected: _p.conditions.contains(e.key),
                          onSelected: (on) => setState(() {
                            _p.conditions = on
                                ? [..._p.conditions, e.key]
                                : _p.conditions.where((c) => c != e.key).toList();
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _allergies,
                    decoration: const InputDecoration(
                        labelText: 'Allergies (comma separated)', hintText: 'penicillin, peanuts'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _p.activityLevel,
                    decoration: const InputDecoration(labelText: 'Activity level'),
                    items: [
                      for (final e in activityLevels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))
                    ],
                    onChanged: (v) => setState(() => _p.activityLevel = v),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _p.dietType,
                        decoration: const InputDecoration(labelText: 'Diet'),
                        items: [for (final e in dietTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                        onChanged: (v) => setState(() => _p.dietType = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _p.preferredLanguage,
                        decoration: const InputDecoration(labelText: 'Call language'),
                        items: [for (final e in languages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                        onChanged: (v) => setState(() => _p.preferredLanguage = v ?? 'en'),
                      ),
                    ),
                  ]),
                  _section('Emergency contacts'),
                  const Text('They receive your SOS alerts and location.'),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _contacts.length; i++) _contactCard(i),
                  if (_contacts.length < 3)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _contacts.add(_ContactFields())),
                        icon: const Icon(Icons.add),
                        label: const Text('Add contact'),
                      ),
                    ),
                  _section('AI features'),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _p.aiConsent,
                    onChanged: (v) => setState(() => _p.aiConsent = v ?? false),
                    title: const Text('Use AI for diet plans and report summaries'),
                    subtitle: const Text(
                        'For diet plans, only your age, sex, height, weight, conditions and test values are sent '
                        'to a free AI service (Google Gemini). When you ask AI to read a report, the file itself '
                        'is sent, including anything printed on it. Google may use this to improve its products. '
                        'You can turn this off any time.'),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: _saving
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(widget.onboarding ? 'Finish setup' : 'Save'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _numberField(TextEditingController c, String label, double min, double max) => TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (v) {
          final n = double.tryParse(v ?? '');
          if (n == null) return 'Required';
          if (n < min || n > max) return '$min-$max';
          return null;
        },
      );

  Widget _contactCard(int i) {
    final c = _contacts[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            Text('Contact ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            if (_contacts.length > 1)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Remove',
                onPressed: () => setState(() => _contacts.removeAt(i).dispose()),
              ),
          ]),
          TextFormField(
            controller: c.name,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (v) => (c.phone.text.trim().isNotEmpty && (v == null || v.trim().isEmpty)) ? 'Required' : null,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: c.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                keyboardType: TextInputType.phone,
                validator: (v) {
                  if (c.name.text.trim().isEmpty && (v == null || v.trim().isEmpty)) return null;
                  return (v != null && _phoneRe.hasMatch(v.trim())) ? null : 'Invalid number';
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextFormField(controller: c.relation, decoration: const InputDecoration(labelText: 'Relation')),
            ),
          ]),
        ]),
      ),
    );
  }
}

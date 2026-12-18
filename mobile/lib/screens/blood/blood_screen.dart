import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../logic/blood_rules.dart';
import '../../models/blood.dart';
import '../../services/location.dart';
import '../../services/phone_actions.dart';
import '../../widgets/form_helpers.dart';

/// Two sides of blood donation: asking for blood, and volunteering as a donor.
class BloodScreen extends StatefulWidget {
  const BloodScreen({super.key, required this.state});

  final AppState state;

  @override
  State<BloodScreen> createState() => _BloodScreenState();
}

class _BloodScreenState extends State<BloodScreen> {
  List<BloodRequest> _mine = [];
  Donor? _donor;
  List<DonorResponse> _incoming = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  AppState get s => widget.state;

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
      final repo = s.blood!;
      _mine = await repo.myRequests(s.userId);
      _donor = await repo.donor(s.userId);
      _incoming = await repo.incoming(s.userId);
    } catch (e) {
      _error = 'Could not load: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveDonor(Donor d, {bool refreshLocation = false}) async {
    setState(() => _busy = true);
    try {
      if (refreshLocation) {
        final here = await currentLocation();
        d
          ..lat = here.lat
          ..lng = here.lng;
      }
      await s.blood!.saveDonor(d);
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(DonorResponse r, String status) async {
    try {
      await s.blood!.respond(r.id, status);
      if (status == 'accepted' && mounted) {
        showSnack(context, 'Thank you! The requester can now see your name and number and will contact you.');
      }
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingAsks = _incoming.where((r) => r.status == 'notified' && r.request?.status == 'open').length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Blood donation'),
          bottom: TabBar(tabs: [
            const Tab(text: 'Need blood'),
            Tab(text: pendingAsks == 0 ? 'Donate' : 'Donate ($pendingAsks)'),
          ]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                : TabBarView(children: [_needTab(), _donateTab()]),
      ),
    );
  }

  Widget _needTab() => RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: () async {
                final created = await context.push<BloodRequest>('/blood/new');
                if (created != null && mounted) {
                  await context.push('/blood/request', extra: created);
                  _load();
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Request blood'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
            const SizedBox(height: 16),
            if (_mine.isEmpty) const Text('You have not requested blood.', textAlign: TextAlign.center),
            for (final r in _mine)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(child: Text(r.bloodGroup)),
                  title: Text('${r.units} unit(s) for ${r.patientName}'),
                  subtitle: Text([
                    if (r.hospitalName != null) r.hospitalName!,
                    urgencyLabels[r.urgency]!,
                    if (r.createdAt != null) dateLabel.format(r.createdAt!),
                  ].join(' · ')),
                  trailing: Chip(label: Text(r.status), visualDensity: VisualDensity.compact),
                  onTap: () => context.push('/blood/request', extra: r).then((_) => _load()),
                ),
              ),
          ],
        ),
      );

  Widget _donateTab() {
    final p = s.profile!;
    final elig = donorEligibility(
      age: p.age,
      weightKg: p.weightKg,
      sex: p.sex,
      lastDonation: _donor?.lastDonationDate,
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(child: Text(p.bloodGroup ?? '?')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.bloodGroup == null
                          ? 'Add your blood group to your profile'
                          : 'You can give to: ${canGiveTo(p.bloodGroup!).join(', ')}',
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                if (_donor == null) ...[
                  const Text('Join the donor list so people nearby who need your blood group can ask you. '
                      'Your name and number are shared only if you accept a request.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy || p.bloodGroup == null
                        ? null
                        : () => _saveDonor(Donor(userId: s.userId), refreshLocation: true),
                    icon: const Icon(Icons.volunteer_activism),
                    label: const Text('Become a donor'),
                  ),
                ] else ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available to donate'),
                    value: _donor!.available,
                    onChanged: _busy ? null : (v) => _saveDonor(_donor!..available = v),
                  ),
                  DateField(
                    label: 'Last donation',
                    value: _donor!.lastDonationDate,
                    last: DateTime.now(),
                    clearable: true,
                    onChanged: (d) => _saveDonor(_donor!..lastDonationDate = d),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: Text(_donor!.lat == null ? 'Location not set' : 'Location saved',
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _saveDonor(_donor!, refreshLocation: true),
                      icon: const Icon(Icons.my_location),
                      label: const Text('Update location'),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    elig.eligible ? 'You are eligible to donate.' : elig.reasons.join('\n'),
                    style: TextStyle(color: elig.eligible ? Colors.green.shade700 : Colors.orange.shade800),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (await confirm(context, 'Leave the donor list?', 'People will no longer be able to ask you.',
                          action: 'Leave')) {
                        await s.blood!.leaveDonorList(s.userId);
                        _load();
                      }
                    },
                    child: const Text('Leave donor list'),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Text('Requests for you', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_incoming.isEmpty) const Text('No requests yet.'),
          for (final r in _incoming) _incomingCard(r),
        ],
      ),
    );
  }

  Widget _incomingCard(DonorResponse r) {
    final req = r.request;
    if (req == null) return const SizedBox.shrink();
    final open = req.status == 'open';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
            leading: CircleAvatar(child: Text(req.bloodGroup)),
            title: Text('${req.units} unit(s) needed · ${urgencyLabels[req.urgency]}'),
            subtitle: Text([
              if (req.hospitalName != null) req.hospitalName!,
              if (req.neededBy != null) 'By ${dateTimeLabel.format(req.neededBy!)}',
              if (!open) 'Request ${req.status}',
            ].join('\n')),
            trailing: Chip(label: Text(r.status), visualDensity: VisualDensity.compact),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 8, children: [
                if (r.status != 'accepted')
                  FilledButton(onPressed: () => _respond(r, 'accepted'), child: const Text('I can donate')),
                if (r.status != 'declined')
                  OutlinedButton(onPressed: () => _respond(r, 'declined'), child: const Text('Not now')),
                TextButton.icon(
                  onPressed: () => openDirections(req.lat, req.lng),
                  icon: const Icon(Icons.directions),
                  label: const Text('Directions'),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../models/blood.dart';
import '../../services/phone_actions.dart';
import '../../widgets/form_helpers.dart';

/// A blood request the user made: find matching donors, ask them, and call those who accept.
class BloodRequestDetailScreen extends StatefulWidget {
  const BloodRequestDetailScreen({super.key, required this.state, required this.request});

  final AppState state;
  final BloodRequest request;

  @override
  State<BloodRequestDetailScreen> createState() => _BloodRequestDetailScreenState();
}

class _BloodRequestDetailScreenState extends State<BloodRequestDetailScreen> {
  List<DonorMatch>? _matches;
  List<DonorResponse> _responses = [];
  List<DonorContact> _accepted = [];
  double _radius = 25;
  bool _busy = false;

  BloodRequest get r => widget.request;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final repo = widget.state.blood!;
      final responses = await repo.responses(r.id!);
      final accepted = await repo.acceptedContacts(r.id!);
      if (mounted) {
        setState(() {
          _responses = responses;
          _accepted = accepted;
        });
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Could not load responses: $e');
    }
  }

  Future<void> _findDonors() async {
    setState(() => _busy = true);
    try {
      final found = await widget.state.blood!.matches(r.id!, radiusKm: _radius);
      setState(() => _matches = found);
    } catch (e) {
      if (mounted) showSnack(context, 'Search failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _notifyAll() async {
    final ids = _matches!.map((m) => m.donorId).where((id) => !_responses.any((x) => x.donorId == id)).toList();
    if (ids.isEmpty) return showSnack(context, 'All of these donors have already been asked.');
    try {
      await widget.state.blood!.notify(r.id!, ids);
      if (mounted) showSnack(context, 'Asked ${ids.length} donor(s). They will see your request in the app.');
      await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not notify donors: $e');
    }
  }

  Future<void> _setStatus(String status) async {
    try {
      await widget.state.blood!.setStatus(r.id!, status);
      setState(() => r.status = status);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final asked = _responses.length;
    final declined = _responses.where((x) => x.status == 'declined').length;
    final open = r.status == 'open';
    final title = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: Text('${r.bloodGroup} for ${r.patientName}')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(r.bloodGroup)),
                title: Text('${r.units} unit(s) · ${urgencyLabels[r.urgency]}'),
                subtitle: Text([
                  if (r.hospitalName != null) r.hospitalName!,
                  if (r.neededBy != null) 'Needed by ${dateLabel.format(r.neededBy!)}',
                  'Status: ${r.status}',
                ].join('\n')),
              ),
            ),
            const SizedBox(height: 16),
            Text('Donors who said yes (${_accepted.length})', style: title),
            if (_accepted.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(asked == 0
                    ? 'No one has been asked yet. Find donors below.'
                    : 'Asked $asked donor(s), $declined said no. Waiting for replies. Pull down to refresh.'),
              ),
            for (final c in _accepted)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(c.bloodGroup ?? '?')),
                title: Text(c.name),
                subtitle: Text(c.phone ?? 'No phone number in profile'),
                trailing: c.phone == null
                    ? null
                    : IconButton(icon: const Icon(Icons.call, color: Colors.green), onPressed: () => dial(c.phone!)),
              ),
            if (open) ...[
              const SizedBox(height: 16),
              Text('Find donors', style: title),
              Row(children: [
                const Text('Within'),
                Expanded(
                  child: Slider(
                    value: _radius,
                    min: 5,
                    max: 100,
                    divisions: 19,
                    label: '${_radius.round()} km',
                    onChanged: (v) => setState(() => _radius = v),
                  ),
                ),
                Text('${_radius.round()} km'),
              ]),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _findDonors,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.search),
                label: const Text('Search eligible donors'),
              ),
              if (_matches != null) ...[
                const SizedBox(height: 8),
                Text(_matches!.isEmpty
                    ? 'No eligible donors within ${_radius.round()} km. Try a larger distance.'
                    : '${_matches!.length} eligible donor(s) found. Their details stay private until they accept.'),
                for (final m in _matches!)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 16, child: Text(m.bloodGroup, style: const TextStyle(fontSize: 11))),
                    title: Text('Donor · ${m.distanceKm.toStringAsFixed(1)} km away'),
                    trailing: _responses.any((x) => x.donorId == m.donorId) ? const Text('Asked') : null,
                  ),
                if (_matches!.isNotEmpty)
                  FilledButton.icon(
                    onPressed: _notifyAll,
                    icon: const Icon(Icons.campaign),
                    label: const Text('Ask all of them'),
                  ),
              ],
              const SizedBox(height: 24),
              Wrap(spacing: 8, children: [
                OutlinedButton(onPressed: () => _setStatus('fulfilled'), child: const Text('Got the blood')),
                TextButton(onPressed: () => _setStatus('cancelled'), child: const Text('Cancel request')),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../models/ambulance.dart';
import '../../services/location.dart';
import '../../services/phone_actions.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/osm_map.dart';

/// Ambulance driver side: register the vehicle, go online (shares live GPS), take and run jobs.
class DriverScreen extends StatefulWidget {
  const DriverScreen({super.key, required this.state});

  final AppState state;

  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> {
  static const _gpsInterval = Duration(seconds: 15);

  Ambulance? _ambulance;
  AmbulanceRequest? _job;
  PersonContact? _patient;
  LatLngPoint? _here;
  List<AmbulanceRequest> _open = [];
  StreamSubscription<List<AmbulanceRequest>>? _openSub;
  Timer? _gpsTimer;
  bool _loading = true;
  final _vehicle = TextEditingController();
  String _type = 'basic';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _openSub?.cancel();
    _gpsTimer?.cancel();
    _vehicle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = widget.state.ambulance!;
      _ambulance = await repo.myAmbulance(widget.state.userId);
      if (_ambulance != null) {
        _job = await repo.myCurrentJob(_ambulance!.id!);
        if (_job != null) _patient = await repo.patientContact(_job!.id);
        if (_ambulance!.status != 'offline') _goLive();
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Could not load: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  /// While online: send GPS every 15 s and listen for open requests.
  void _goLive() {
    _gpsTimer?.cancel();
    _sendLocation();
    _gpsTimer = Timer.periodic(_gpsInterval, (_) => _sendLocation());
    _openSub?.cancel();
    _openSub = widget.state.ambulance!.watchOpenRequests().listen((list) {
      if (mounted) setState(() => _open = list);
    });
  }

  void _stopLive() {
    _gpsTimer?.cancel();
    _openSub?.cancel();
    _open = [];
  }

  Future<void> _sendLocation() async {
    try {
      final here = await currentLocation(timeout: const Duration(seconds: 10));
      await widget.state.ambulance!.updateLocation(_ambulance!.id!, here.lat, here.lng);
      if (mounted) setState(() => _here = here);
    } catch (_) {
      // Keep trying on the next tick.
    }
  }

  Future<void> _register() async {
    if (_vehicle.text.trim().length < 4) return showSnack(context, 'Enter the vehicle number');
    try {
      _ambulance = await widget.state.ambulance!.register(widget.state.userId, _vehicle.text, _type);
      setState(() {});
    } catch (e) {
      if (mounted) showSnack(context, 'Could not register: $e');
    }
  }

  Future<void> _setOnline(bool online) async {
    final a = _ambulance!;
    try {
      await widget.state.ambulance!.setStatus(a.id!, online ? 'available' : 'offline');
      setState(() => a.status = online ? 'available' : 'offline');
      online ? _goLive() : _stopLive();
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  Future<void> _accept(AmbulanceRequest r) async {
    final repo = widget.state.ambulance!;
    try {
      if (!await repo.accept(r.id, _ambulance!.id!)) {
        if (mounted) showSnack(context, 'Another ambulance already took this request.');
        return;
      }
      _ambulance!.status = 'busy';
      _job = await repo.myCurrentJob(_ambulance!.id!);
      _patient = _job == null ? null : await repo.patientContact(_job!.id);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showSnack(context, 'Could not accept: $e');
    }
  }

  Future<void> _advance() async {
    final next = nextDriverStatus[_job!.status];
    if (next == null) return;
    final repo = widget.state.ambulance!;
    try {
      await repo.advance(_job!.id, next);
      if (next == 'completed') {
        await repo.setStatus(_ambulance!.id!, 'available');
        _ambulance!.status = 'available';
        _job = null;
        _patient = null;
      } else {
        _job = await repo.myCurrentJob(_ambulance!.id!);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ambulance driver')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: _ambulance == null ? _registerView() : _dutyView()),
      );

  List<Widget> _registerView() => [
        const Text('Register your ambulance. An admin verifies it before patients can see you.'),
        const SizedBox(height: 16),
        TextField(
          controller: _vehicle,
          decoration: const InputDecoration(labelText: 'Vehicle number', hintText: 'AP 05 AB 1234'),
          textCapitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'basic', label: Text('Basic')),
            ButtonSegment(value: 'advanced', label: Text('Advanced life support')),
          ],
          selected: {_type},
          onSelectionChanged: (v) => setState(() => _type = v.first),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _register, child: const Text('Register ambulance')),
      ];

  List<Widget> _dutyView() {
    final a = _ambulance!;
    return [
      Card(
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.local_hospital),
            title: Text(a.vehicleNumber),
            subtitle: Text(a.verified ? 'Verified' : 'Waiting for admin verification: patients cannot see you yet'),
          ),
          SwitchListTile(
            title: Text(a.status == 'offline' ? 'Offline' : (a.status == 'busy' ? 'On a job' : 'Online: available')),
            subtitle: const Text('Online shares your location every 15 seconds'),
            value: a.status != 'offline',
            onChanged: (!a.verified || _job != null) ? null : _setOnline,
          ),
        ]),
      ),
      const SizedBox(height: 16),
      if (_job != null) ..._jobView() else ..._openView(),
    ];
  }

  List<Widget> _jobView() {
    final j = _job!;
    final next = nextDriverStatus[j.status];
    const nextLabel = {'en_route': 'Start trip', 'arrived': "I've arrived", 'completed': 'Complete job'};
    return [
      Text('Current job: ${ambulanceStatusLabels[j.status]}', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      OsmMap(
        center: MapPin(j.lat, j.lng, Icons.person_pin_circle, Colors.blue, label: 'Patient'),
        pins: [if (_here != null) MapPin(_here!.lat, _here!.lng, Icons.local_hospital, Colors.red, label: 'You')],
      ),
      if (j.notes != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Note: ${j.notes}')),
      if (_patient != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(_patient!.name),
          subtitle: Text(_patient!.phone ?? 'No phone number'),
          trailing: _patient!.phone == null
              ? null
              : IconButton(icon: const Icon(Icons.call, color: Colors.green), onPressed: () => dial(_patient!.phone!)),
        ),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () => openDirections(j.lat, j.lng),
          icon: const Icon(Icons.directions),
          label: const Text('Navigate'),
        ),
        if (next != null) FilledButton(onPressed: _advance, child: Text(nextLabel[next]!)),
      ]),
    ];
  }

  List<Widget> _openView() {
    if (_ambulance!.status == 'offline') return [const Text('Go online to receive requests.')];
    final sorted = [..._open];
    if (_here != null) {
      sorted.sort((x, y) => distanceKm(_here!, LatLngPoint(x.lat, x.lng))
          .compareTo(distanceKm(_here!, LatLngPoint(y.lat, y.lng))));
    }
    return [
      Text('Open requests (${sorted.length})', style: Theme.of(context).textTheme.titleMedium),
      if (sorted.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No requests right now.')),
      for (final r in sorted)
        Card(
          child: ListTile(
            leading: const Icon(Icons.emergency, color: Colors.red),
            title: Text(_here == null
                ? 'Patient waiting'
                : '${distanceKm(_here!, LatLngPoint(r.lat, r.lng)).toStringAsFixed(1)} km away'),
            subtitle: Text([dateTimeLabel.format(r.createdAt), if (r.notes != null) r.notes!].join('\n')),
            trailing: FilledButton(onPressed: () => _accept(r), child: const Text('Accept')),
          ),
        ),
    ];
  }
}

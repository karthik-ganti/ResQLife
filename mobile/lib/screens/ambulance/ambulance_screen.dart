import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../models/ambulance.dart';
import '../../services/location.dart';
import '../../services/phone_actions.dart';
import '../../theme.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/osm_map.dart';

/// Patient side: see verified ambulances nearby, request one, and track it live.
class AmbulanceScreen extends StatefulWidget {
  const AmbulanceScreen({super.key, required this.state});

  final AppState state;

  @override
  State<AmbulanceScreen> createState() => _AmbulanceScreenState();
}

class _AmbulanceScreenState extends State<AmbulanceScreen> {
  LatLngPoint? _here;
  List<NearbyAmbulance> _nearby = [];
  AmbulanceRequest? _request;
  Ambulance? _assigned;
  PersonContact? _driver;
  StreamSubscription<AmbulanceRequest?>? _requestSub;
  StreamSubscription<Ambulance?>? _ambulanceSub;
  final _notes = TextEditingController();
  bool _loading = true;
  bool _requesting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _requestSub?.cancel();
    _ambulanceSub?.cancel();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final active = await widget.state.ambulance!.myActiveRequest(widget.state.userId);
      if (active != null) _track(active);
      _here = await currentLocation();
      if (active == null) _nearby = await widget.state.ambulance!.nearest(_here!.lat, _here!.lng);
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _track(AmbulanceRequest r) {
    _request = r;
    _requestSub?.cancel();
    _requestSub = widget.state.ambulance!.watchRequest(r.id).listen((updated) async {
      if (updated == null || !mounted) return;
      final newlyAssigned = updated.ambulanceId != null && updated.ambulanceId != _request?.ambulanceId;
      setState(() => _request = updated);
      if (updated.ambulanceId != null && (newlyAssigned || _driver == null)) {
        _watchAmbulance(updated.ambulanceId!);
        final contact = await widget.state.ambulance!.driverContact(updated.id);
        if (mounted) setState(() => _driver = contact);
      }
    });
  }

  void _watchAmbulance(String id) {
    _ambulanceSub?.cancel();
    _ambulanceSub = widget.state.ambulance!.watchAmbulance(id).listen((a) {
      if (mounted) setState(() => _assigned = a);
    });
  }

  Future<void> _requestAmbulance() async {
    if (_here == null) return showSnack(context, 'Your location is needed to send an ambulance.');
    setState(() => _requesting = true);
    try {
      final r = await widget.state.ambulance!.request(
        userId: widget.state.userId,
        lat: _here!.lat,
        lng: _here!.lng,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      );
      setState(() => _track(r));
    } catch (e) {
      if (mounted) showSnack(context, 'Could not send the request: $e');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _cancel() async {
    if (!await confirm(context, 'Cancel the ambulance request?', 'The driver will be told.', action: 'Cancel request')) {
      return;
    }
    await widget.state.ambulance!.cancel(_request!.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ambulance')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _start,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  FilledButton.icon(
                    onPressed: () => dial(emergencyNumber),
                    icon: const Icon(Icons.call),
                    label: const Text('Life-threatening? Call 108 now'),
                    style: FilledButton.styleFrom(backgroundColor: resqRed, minimumSize: const Size.fromHeight(48)),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!)),
                  if (_request != null && _request!.active) ..._trackingView() else ..._requestView(),
                ],
              ),
            ),
    );
  }

  List<Widget> _requestView() => [
        if (_here != null)
          OsmMap(
            center: MapPin(_here!.lat, _here!.lng, Icons.person_pin_circle, Colors.blue, label: 'You'),
            pins: [
              for (final a in _nearby)
                MapPin(a.lat, a.lng, Icons.local_hospital, resqRed, label: '${a.vehicleNumber} · ${a.distanceKm} km'),
            ],
          ),
        const SizedBox(height: 12),
        Text(
          _nearby.isEmpty
              ? 'No ResQLife ambulances available within 30 km right now. You can still send a request, '
                  'or call 108.'
              : '${_nearby.length} ambulance(s) available nearby. The nearest is ${_nearby.first.distanceKm} km away.',
        ),
        for (final a in _nearby.take(5))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.local_hospital, color: resqRed),
            title: Text(a.vehicleNumber),
            subtitle: Text('${a.type == 'advanced' ? 'Advanced life support' : 'Basic'} · ${a.distanceKm} km'),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(
            labelText: 'What happened? (optional)',
            hintText: 'e.g. road accident, chest pain, landmark near you',
          ),
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _requesting || _here == null ? null : _requestAmbulance,
          icon: _requesting
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.local_hospital),
          label: const Text('Request an ambulance to my location'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ];

  List<Widget> _trackingView() {
    final r = _request!;
    final steps = ['requested', 'accepted', 'en_route', 'arrived'];
    final current = steps.indexOf(r.status);
    final km = (_assigned?.lat != null)
        ? distanceKm(LatLngPoint(_assigned!.lat!, _assigned!.lng!), LatLngPoint(r.lat, r.lng))
        : null;
    return [
      OsmMap(
        center: MapPin(r.lat, r.lng, Icons.person_pin_circle, Colors.blue, label: 'Pickup'),
        pins: [
          if (_assigned?.lat != null)
            MapPin(_assigned!.lat!, _assigned!.lng!, Icons.local_hospital, resqRed, label: _assigned!.vehicleNumber),
        ],
      ),
      const SizedBox(height: 12),
      Text(ambulanceStatusLabels[r.status] ?? r.status,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
      if (km != null) Text('Ambulance is ${km.toStringAsFixed(1)} km away'),
      const SizedBox(height: 8),
      Row(children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Container(
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: i <= current ? resqRed : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 16),
      if (_driver != null)
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(_driver!.name),
            subtitle: Text(_driver!.vehicleNumber ?? ''),
            trailing: _driver!.phone == null
                ? null
                : IconButton(icon: const Icon(Icons.call, color: Colors.green), onPressed: () => dial(_driver!.phone!)),
          ),
        )
      else
        const Text('Waiting for a nearby driver to accept. If no one accepts within a few minutes, call 108.'),
      const SizedBox(height: 16),
      if (r.status == 'requested' || r.status == 'accepted')
        OutlinedButton(onPressed: _cancel, child: const Text('Cancel request')),
    ];
  }
}

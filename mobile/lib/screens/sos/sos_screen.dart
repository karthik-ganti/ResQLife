import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../data/sos_repository.dart';
import '../../models/profile.dart';
import '../../services/location.dart';
import '../../services/phone_actions.dart';
import '../../theme.dart';
import '../../widgets/form_helpers.dart';

/// Emergency SOS: a 5-second countdown (so a mis-tap can be cancelled), then the user's
/// location goes to their emergency contacts by SMS from their own SIM, and is logged.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key, required this.state});

  final AppState state;

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  static const _countdownFrom = 5;

  Timer? _timer;
  int? _countdown;
  bool _sending = false;
  SosEvent? _active;
  LatLngPoint? _location;
  List<EmergencyContact> _contacts = [];
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final contacts = await widget.state.repo!.contacts(widget.state.userId);
      final active = await widget.state.sos!.active(widget.state.userId);
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _active = active;
        if (active?.lat != null) _location = LatLngPoint(active!.lat!, active.lng!);
      });
    } catch (_) {}
  }

  void _startCountdown() {
    setState(() => _countdown = _countdownFrom);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown! <= 1) {
        t.cancel();
        setState(() => _countdown = null);
        _send();
      } else {
        setState(() => _countdown = _countdown! - 1);
      }
    });
  }

  void _cancelCountdown() {
    _timer?.cancel();
    setState(() => _countdown = null);
  }

  String _message() {
    final p = widget.state.profile!;
    final parts = [
      'EMERGENCY: ${p.fullName} needs help.',
      if (_location != null) 'Location: ${_location!.mapsLink}' else 'Location unavailable.',
      if (p.bloodGroup != null) 'Blood group: ${p.bloodGroup}.',
      if (p.allergies.isNotEmpty) 'Allergies: ${p.allergies.join(', ')}.',
      'Sent from ResQLife.',
    ];
    return parts.join(' ');
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _status = 'Getting your location…';
    });
    try {
      _location = await currentLocation(timeout: const Duration(seconds: 10));
    } catch (e) {
      _location = null;
      if (mounted) showSnack(context, '$e Sending without location.');
    }
    try {
      setState(() => _status = 'Logging the alert…');
      _active = await widget.state.sos!.create(
        userId: widget.state.userId,
        lat: _location?.lat,
        lng: _location?.lng,
        message: _message(),
      );
    } catch (_) {
      // No internet: the SMS below still works over the mobile network.
    }
    setState(() => _status = 'Opening your SMS app: press send.');
    if (_contacts.isNotEmpty) {
      await composeSms(_contacts.map((c) => c.phone).toList(), _message());
    } else if (mounted) {
      showSnack(context, 'No emergency contacts saved. Add them in your profile.');
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _resolve() async {
    if (_active == null) return;
    try {
      await widget.state.sos!.resolve(_active!.id);
      setState(() {
        _active = null;
        _status = null;
      });
      if (_contacts.isNotEmpty) {
        await composeSms(_contacts.map((c) => c.phone).toList(),
            '${widget.state.profile!.fullName} is safe now. Sent from ResQLife.');
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Could not update: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final counting = _countdown != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SOS')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_active != null) _activeCard(),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 220,
              height: 220,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: counting ? Colors.orange.shade800 : resqRed,
                  foregroundColor: Colors.white,
                  elevation: 8,
                ),
                onPressed: _sending ? null : (counting ? _cancelCountdown : _startCountdown),
                child: _sending
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(counting ? '$_countdown' : 'SOS',
                            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold)),
                        Text(counting ? 'Tap to cancel' : 'Tap to alert'),
                      ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _status ??
                (counting
                    ? 'Sending in $_countdown seconds…'
                    : 'Sends your location to ${_contacts.length} emergency contact(s) by SMS.'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => dial(emergencyNumber),
            icon: const Icon(Icons.call),
            label: const Text('Call 108 ambulance'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: resqRed),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push('/ambulance'),
            icon: const Icon(Icons.local_hospital),
            label: const Text('Find a nearby ambulance'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          const SizedBox(height: 24),
          Text('Your emergency contacts', style: Theme.of(context).textTheme.titleMedium),
          if (_contacts.isEmpty)
            TextButton(onPressed: () => context.push('/profile'), child: const Text('Add emergency contacts')),
          for (final c in _contacts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(c.name),
              subtitle: Text([c.phone, if ((c.relation ?? '').isNotEmpty) c.relation!].join(' · ')),
              trailing: IconButton(icon: const Icon(Icons.call), onPressed: () => dial(c.phone)),
            ),
        ],
      ),
    );
  }

  Widget _activeCard() => Card(
        color: Colors.red.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('SOS alert active', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text('Sent ${dateTimeLabel.format(_active!.createdAt)}'),
            if (_location != null) Text(_location!.mapsLink, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.tonal(
                onPressed: () => composeSms(_contacts.map((c) => c.phone).toList(), _message()),
                child: const Text('Send again'),
              ),
              FilledButton(onPressed: _resolve, child: const Text("I'm safe now")),
            ]),
          ]),
        ),
      );
}

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../models/profile.dart';
import '../../theme.dart';

/// The details a first responder needs, on one screen.
class EmergencyCardScreen extends StatefulWidget {
  const EmergencyCardScreen({super.key, required this.state});

  final AppState state;

  @override
  State<EmergencyCardScreen> createState() => _EmergencyCardScreenState();
}

class _EmergencyCardScreenState extends State<EmergencyCardScreen> {
  late final Future<List<EmergencyContact>> _contacts = widget.state.repo!.contacts(widget.state.profile!.id);

  @override
  Widget build(BuildContext context) {
    final p = widget.state.profile!;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency card')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: resqRed,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.fullName, style: text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      [if (p.age != null) 'Age ${p.age}', if (p.sex != null) p.sex!].join(' · '),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ]),
                ),
                Column(children: [
                  const Text('BLOOD', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(p.bloodGroup ?? '?',
                      style: text.displaySmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          _info('Allergies', p.allergies.isEmpty ? 'None recorded' : p.allergies.join(', '), Icons.warning_amber),
          _info(
            'Conditions',
            p.conditions.isEmpty ? 'None recorded' : p.conditions.map((c) => knownConditions[c] ?? c).join(', '),
            Icons.monitor_heart,
          ),
          _info('Current medicines', 'Added from the Medicines module (coming in week 3)', Icons.medication),
          const SizedBox(height: 8),
          Text('Emergency contacts', style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          FutureBuilder(
            future: _contacts,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
              }
              return Column(children: [
                for (final c in snap.data!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(c.name),
                    subtitle: Text([c.phone, if ((c.relation ?? '').isNotEmpty) c.relation!].join(' · ')),
                  ),
              ]);
            },
          ),
        ],
      ),
    );
  }

  Widget _info(String label, String value, IconData icon) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: resqRed),
        title: Text(label),
        subtitle: Text(value),
      );
}

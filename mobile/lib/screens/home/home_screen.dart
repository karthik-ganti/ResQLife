import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_state.dart';
import '../../modules.dart';
import '../../services/reminders.dart';
import '../../theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Reminders need the notification permission (Android 13+) and exact alarms (Android 12+).
    Reminders.instance.requestPermissions().then((_) => widget.state.syncReminders());
  }

  AppState get state => widget.state;

  @override
  Widget build(BuildContext context) {
    final p = state.profile!;
    final firstName = p.fullName.split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ResQLife', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(tooltip: 'Profile', icon: const Icon(Icons.account_circle), onPressed: () => context.push('/profile')),
          IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: state.signOut),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hello, $firstName', style: Theme.of(context).textTheme.headlineSmall),
          if (p.role == 'driver')
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Driver mode: open Ambulance to go online and take requests.'),
            ),
          const SizedBox(height: 16),
          _SosButton(onPressed: () => context.push(sosModule.path)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            final columns = box.maxWidth > 700 ? 4 : (box.maxWidth > 420 ? 3 : 2);
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.1,
              children: [for (final m in appModules) _ModuleTile(module: m)],
            );
          }),
        ],
      ),
    );
  }
}

class _SosButton extends StatelessWidget {
  const _SosButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
        color: resqRed,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onPressed,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Row(children: [
              Icon(Icons.sos, color: Colors.white, size: 44),
              SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Emergency SOS',
                      style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('Send your live location to your contacts', style: TextStyle(color: Colors.white70)),
                ]),
              ),
              Icon(Icons.chevron_right, color: Colors.white),
            ]),
          ),
        ),
      );
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module});

  final AppModule module;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(module.path),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(module.icon, color: scheme.onPrimaryContainer),
              ),
              const Spacer(),
              Text(module.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(module.subtitle, style: Theme.of(context).textTheme.bodySmall, maxLines: 2),
            ],
          ),
        ),
      ),
    );
  }
}

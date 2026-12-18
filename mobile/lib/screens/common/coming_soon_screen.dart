import 'package:flutter/material.dart';

import '../../modules.dart';

class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.module});

  final AppModule module;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(module.icon, size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(module.subtitle, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('Planned: ${module.plannedWeek}'),
            ],
          ),
        ),
      );
}

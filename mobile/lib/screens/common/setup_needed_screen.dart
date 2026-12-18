import 'package:flutter/material.dart';

/// Shown when the app was built without Supabase keys.
class SetupNeededScreen extends StatelessWidget {
  const SetupNeededScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.settings_suggest, size: 64),
                  SizedBox(height: 16),
                  Text('ResQLife is not configured yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  SizedBox(height: 12),
                  Text(
                    'Copy mobile/env.example.json to mobile/env.json, add your Supabase URL and '
                    'publishable key, then run:\n\nflutter run --dart-define-from-file=env.json',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

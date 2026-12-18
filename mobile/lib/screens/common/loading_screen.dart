import 'package:flutter/material.dart';

import '../../app_state.dart';

/// Shown after sign-in while the profile loads (or if loading failed).
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ListenableBuilder(
            listenable: state,
            builder: (context, _) {
              if (state.profileError == null) return const CircularProgressIndicator();
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.profileError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: state.reloadProfile, child: const Text('Retry')),
                    TextButton(onPressed: state.signOut, child: const Text('Sign out')),
                  ],
                ),
              );
            },
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // white status bar icons over the dark header
      child: Scaffold(
        body: Column(
          children: [
            _Header(
              onProfile: () => context.push('/profile'),
              onSignOut: state.signOut,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 22, 14, 24),
                children: [
                  Text('Hello, $firstName',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: resqInk)),
                  if (p.role == 'driver')
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('Driver mode: open Ambulance to go online and take requests.'),
                    ),
                  const SizedBox(height: 20),
                  _SosCard(onPressed: () => context.push(sosModule.path)),
                  const SizedBox(height: 20),
                  LayoutBuilder(builder: (context, box) {
                    final columns = box.maxWidth > 900 ? 4 : (box.maxWidth > 620 ? 3 : 2);
                    return _ModuleGrid(modules: appModules, columns: columns);
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navy-to-teal header with the logo, title, profile and sign-out buttons.
class _Header extends StatelessWidget {
  const _Header({required this.onProfile, required this.onSignOut});

  final VoidCallback onProfile;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: resqHeaderGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 14, 8, 18),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white70, width: 2),
            ),
            child: Image.asset('assets/logo/logo.png', excludeFromSemantics: true),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('ResQLife',
                style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis),
          ),
          IconButton(
            tooltip: 'Profile',
            onPressed: onProfile,
            icon: const Icon(Icons.account_circle_outlined, color: Colors.white, size: 30),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout, color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}

class _SosCard extends StatelessWidget {
  const _SosCard({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      label: 'Emergency SOS. Send your live location to your contacts',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [BoxShadow(color: resqRed.withValues(alpha: .28), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Material(
          color: resqRed,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 8, 20),
              child: Row(children: [
                const Text('SOS',
                    style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 1)),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Emergency SOS',
                        style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
                    SizedBox(height: 2),
                    Text('Send your live location to your contacts',
                        style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 13.5)),
                  ]),
                ),
                CustomPaint(size: const Size(36, 26), painter: _HeartbeatPainter()),
                const Icon(Icons.chevron_right, color: Colors.white, size: 30),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The faint heartbeat line on the SOS card.
class _HeartbeatPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, mid = h / 2;
    final path = Path()
      ..moveTo(0, mid)
      ..lineTo(w * .30, mid)
      ..lineTo(w * .40, h * .15)
      ..lineTo(w * .52, h * .95)
      ..lineTo(w * .62, h * .30)
      ..lineTo(w * .70, mid)
      ..lineTo(w, mid);
    final paint = Paint()
      ..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0xB3FFFFFF)])
          .createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Rows of cards; each row is as tall as its tallest card, so long titles wrap instead of being cut off.
class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.modules, required this.columns});

  final List<AppModule> modules;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < modules.length; i += columns) {
      final cells = <Widget>[];
      for (var c = 0; c < columns; c++) {
        if (c > 0) cells.add(const SizedBox(width: 10));
        final index = i + c;
        cells.add(Expanded(child: index < modules.length ? _ModuleCard(module: modules[index]) : const SizedBox()));
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells)));
    }
    return Column(children: rows);
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module});

  final AppModule module;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: const Color(0xFFE1E8EC)),
        boxShadow: const [BoxShadow(color: Color(0x140B3B5C), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.push(module.path),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 8, 16),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: resqTile, borderRadius: BorderRadius.circular(12)),
                child: Center(child: ModuleIcon(module: module)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(module.title,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: resqInk, height: 1.2)),
                    const SizedBox(height: 3),
                    Text(module.subtitle,
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF4F5D69), height: 1.25)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A module's icon in its colour. Material Icons has no ambulance, so that one is a van with a red cross.
class ModuleIcon extends StatelessWidget {
  const ModuleIcon({super.key, required this.module, this.size = 26});

  final AppModule module;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(module.icon, color: module.color, size: size);
    if (module.key != 'ambulance') return icon;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        icon,
        Positioned(
          left: size * .19,
          top: size * .37,
          child: Container(
            color: Colors.white,
            child: Icon(Icons.add, color: resqRed, size: size * .24),
          ),
        ),
      ]),
    );
  }
}

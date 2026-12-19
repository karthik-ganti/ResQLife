import 'package:flutter/material.dart';

import 'theme.dart';

/// The ten ResQLife modules, as shown on the home screen.
/// `route` is set once a module is built; until then it opens the "coming soon" page.
class AppModule {
  const AppModule(this.key, this.title, this.subtitle, this.icon, this.plannedWeek,
      {this.route, this.color = resqNavy});

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final String plannedWeek;
  final String? route;

  /// Colour of the icon on the home screen.
  final Color color;

  String get path => route ?? '/module/$key';
}

const appModules = [
  AppModule('ambulance', 'Ambulance', 'Find & track nearby', Icons.airport_shuttle, 'Ready',
      route: '/ambulance'),
  AppModule('blood', 'Blood donation', 'Find donors, donate', Icons.bloodtype, 'Ready',
      route: '/blood', color: resqRed),
  AppModule('medicines', 'Medicines', 'Reminders & stock', Icons.medication_outlined, 'Ready',
      route: '/medicines', color: resqTeal),
  AppModule('checkups', 'Checkups', 'Appointments & monthly', Icons.event_available_outlined, 'Ready',
      route: '/checkups', color: resqTeal),
  AppModule('calls', 'AI reminder calls', 'Call history', Icons.wifi_calling_3, 'Ready',
      route: '/calls'),
  AppModule('records', 'Health records', 'Reports & prescriptions', Icons.assignment_outlined, 'Ready',
      route: '/records'),
  AppModule('nutrition', 'Nutrition', 'AI diet assistant', Icons.ramen_dining_outlined, 'Ready',
      route: '/nutrition', color: resqTeal),
  AppModule('identify', 'Identify medicine', 'Scan a strip or box', Icons.document_scanner_outlined, 'Ready',
      route: '/identify', color: resqTeal),
  AppModule('card', 'Emergency card', 'Blood group, allergies', Icons.contact_emergency_outlined, 'Ready',
      route: '/emergency-card', color: resqRed),
];

const sosModule = AppModule('sos', 'SOS', 'Alert your contacts', Icons.sos, 'Ready', route: '/sos');

AppModule moduleByKey(String key) =>
    [...appModules, sosModule].firstWhere((m) => m.key == key, orElse: () => sosModule);

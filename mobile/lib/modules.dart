import 'package:flutter/material.dart';

/// The ten ResQLife modules, as shown on the home screen.
/// `route` is set once a module is built; until then it opens the "coming soon" page.
class AppModule {
  const AppModule(this.key, this.title, this.subtitle, this.icon, this.plannedWeek, {this.route});

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final String plannedWeek;
  final String? route;

  String get path => route ?? '/module/$key';
}

const appModules = [
  AppModule('ambulance', 'Ambulance', 'Find & track nearby', Icons.local_hospital, 'Ready',
      route: '/ambulance'),
  AppModule('blood', 'Blood donation', 'Find donors, donate', Icons.bloodtype, 'Ready',
      route: '/blood'),
  AppModule('medicines', 'Medicines', 'Reminders & stock', Icons.medication, 'Ready',
      route: '/medicines'),
  AppModule('checkups', 'Checkups', 'Appointments & monthly', Icons.event_available, 'Ready',
      route: '/checkups'),
  AppModule('calls', 'AI reminder calls', 'Call history', Icons.phone_in_talk, 'Ready',
      route: '/calls'),
  AppModule('records', 'Health records', 'Reports & prescriptions', Icons.folder_shared, 'Ready',
      route: '/records'),
  AppModule('nutrition', 'Nutrition', 'AI diet assistant', Icons.restaurant, 'Ready',
      route: '/nutrition'),
  AppModule('identify', 'Identify medicine', 'Scan a strip or box', Icons.document_scanner, 'Ready',
      route: '/identify'),
  AppModule('card', 'Emergency card', 'Blood group, allergies', Icons.badge, 'Ready',
      route: '/emergency-card'),
];

const sosModule = AppModule('sos', 'SOS', 'Alert your contacts', Icons.sos, 'Ready', route: '/sos');

AppModule moduleByKey(String key) =>
    [...appModules, sosModule].firstWhere((m) => m.key == key, orElse: () => sosModule);

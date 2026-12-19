import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Brand colours, taken from the logo. Red is kept for SOS and emergencies.
const resqRed = Color(0xFFD71E28);
const resqNavy = Color(0xFF0B3B5C);
const resqTeal = Color(0xFF0A9DB0);
const resqInk = Color(0xFF0F2233);
const resqPage = Color(0xFFF3F7F9);
const resqTile = Color(0xFFE6F1F4); // background behind module icons

/// The header gradient on the home screen: navy on the left to teal on the right.
const resqHeaderGradient = LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [Color(0xFF0A2A47), Color(0xFF0B5F7C), Color(0xFF0E9AA7)],
  stops: [0, .55, 1],
);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: resqTeal,
    primary: const Color(0xFF087F90), // a little darker than the logo teal, so white text on buttons is readable
    secondary: resqNavy,
    error: resqRed,
    surface: Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: resqPage,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: resqNavy,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white70,
      indicatorColor: Color(0xFF6FE3EE),
      dividerColor: Colors.transparent,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE1E8EC)),
      ),
    ),
  );
}

import 'package:flutter/material.dart';

const resqRed = Color(0xFFC62828);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: resqRed, primary: resqRed);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    appBarTheme: const AppBarTheme(centerTitle: false),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero),
  );
}

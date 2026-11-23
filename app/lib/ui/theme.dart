import 'package:flutter/material.dart';

/// Fixed design canvas: the GPi panel.
const screenSize = Size(640, 480);

abstract final class Palette {
  static const background = Color(0xff1b1f3b);
  static const surface = Color(0xff2a2f55);
  static const text = Color(0xfffdf6e3);
  static const dim = Color(0xffa9abc6);
  static const accent = Color(0xffffc857);
}

ThemeData buildTheme() => ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: Palette.background,
  colorScheme: const ColorScheme.dark(
    primary: Palette.accent,
    surface: Palette.surface,
    onSurface: Palette.text,
  ),
  textTheme: const TextTheme(
    headlineMedium: TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w700,
      color: Palette.text,
    ),
    titleLarge: TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      color: Palette.text,
    ),
    titleMedium: TextStyle(fontSize: 20, color: Palette.text),
    bodyMedium: TextStyle(fontSize: 16, color: Palette.dim),
  ),
  // No ink ripples: the D-pad drives everything.
  splashFactory: NoSplash.splashFactory,
);

import 'package:flutter/material.dart';

/// Spacing, radius, elevation, and layout constants.
abstract final class AppTokens {
  // Spacing scale
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  // Border radii
  static const double radiusXs = 8;
  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusPill = 999;

  // Shadows (soft, editorial, never harsh)
  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x0B252525),
      blurRadius: 14,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: Color(0x05252525),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  static const List<BoxShadow> composerShadow = [
    BoxShadow(
      color: Color(0x12252525),
      blurRadius: 20,
      offset: Offset(0, -2),
    ),
  ];

  static const Duration animFast = Duration(milliseconds: 180);
  static const Duration animMedium = Duration(milliseconds: 280);
  static const Curve animCurve = Curves.easeOutCubic;
}

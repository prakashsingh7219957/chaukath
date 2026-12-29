import 'package:flutter/material.dart';

/// Centralized color tokens for Chaukath.
/// Combines the warm ivory/sand surfaces from the spec with the
/// deep forest green CTA accent from the approved visual direction
/// and warm terracotta secondary highlights.
abstract final class AppColors {
  // Surfaces
  static const Color primaryBg = Color(0xFFFAF7F2);
  static const Color secondaryBg = Color(0xFFF1EAE1);
  static const Color cardBg = Color(0xFFFFFFFF);
  static const Color mutedSurface = Color(0xFFF4EFE8);
  static const Color sageTint = Color(0xFFEDF2EC);
  static const Color warmTint = Color(0xFFF6EDE4);

  // Typography
  static const Color textPrimary = Color(0xFF252525);
  static const Color textSecondary = Color(0xFF77736D);
  static const Color textTertiary = Color(0xFF9C968F);

  // Brand Accents
  /// Primary CTA accent — deep forest green matching the reference UI.
  static const Color primaryAccent = Color(0xFF2E4D36);
  static const Color primaryAccentPressed = Color(0xFF233B2A);

  /// Secondary brand accent — warm terracotta / wood brown.
  static const Color secondaryAccent = Color(0xFF85532F);

  /// Tertiary accent — soft botanical sage.
  static const Color sageAccent = Color(0xFF6D8063);

  // Semantic
  static const Color success = Color(0xFF527A50);
  static const Color successBg = Color(0xFFE7F0E6);
  static const Color warning = Color(0xFFB7791F);
  static const Color warningBg = Color(0xFFFBF3E4);
  static const Color error = Color(0xFFB33A3A);
  static const Color errorBg = Color(0xFFFAEAEA);
  static const Color info = Color(0xFF3E6478);

  // Borders & Dividers (kept minimal per design principles)
  static const Color divider = Color(0xFFE8E1D7);
  static const Color borderSubtle = Color(0xFFE5DDD2);

  // Shadow base
  static const Color shadow = Color(0x14252525);
  static const Color shadowSoft = Color(0x0A252525);
}

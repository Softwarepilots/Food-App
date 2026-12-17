import 'package:flutter/material.dart';

/// Garuda brand palette — maroon & gold.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF800020); // Garuda maroon
  static const Color primaryDark = Color(0xFF5C0016);
  static const Color secondary = Color(0xFFD4AF37); // Garuda gold
  static const Color secondaryDark = Color(0xFFB6912B);
  static const Color background = Color(0xFFFFF8F0); // warm ivory
  static const Color surface = Color(0xFFFFFFFF);
  static const Color error = Color(0xFFD32F2F);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFED8F03);

  static const Color textPrimary = Color(0xFF241012);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color textDisabled = Color(0xFFA6A6A6);
  static const Color divider = Color(0xFFEFE6DC);
  static const Color border = Color(0xFFE9DFD2);

  static const Color chipBackground = Color(0xFFF6EEE1);
  static const Color ratingGold = Color(0xFFD4AF37);

  /// Tinted shadow for cards/tiles — softer and more "on-brand" than flat black.
  static Color shadow = primary.withValues(alpha: 0.08);

  static const Color vegGreen = Color(0xFF2E7D32);
  static const Color nonVegRed = Color(0xFFB3261E);

  /// Dark admin sidebar — a deep maroon-black, not literal navy/black, so the
  /// nav rail still reads as Garuda rather than a generic dashboard template.
  static const Color sidebarBackground = Color(0xFF1C0D10);
  static const Color sidebarActive = primary;
  static const Color sidebarText = Color(0xFFF5EDE9);
  static const Color sidebarTextMuted = Color(0xFF9C8B8E);
  static const Color sidebarSectionLabel = Color(0xFF6F5A5E);
  static const Color sidebarDivider = Color(0xFF34181E);
}

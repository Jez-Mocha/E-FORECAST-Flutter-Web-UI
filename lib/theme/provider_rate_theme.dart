import 'package:flutter/material.dart';

import 'landing_colors.dart';

/// Visual palette for an electricity rate card and its pagination indicator.
class ProviderRateTheme {
  const ProviderRateTheme({
    required this.gradient,
    required this.foreground,
    required this.secondary,
    required this.highlight,
    required this.border,
    required this.lightTint,
    required this.darkTint,
    required this.lightAccent,
  });

  final List<Color> gradient;
  final Color foreground;
  final Color secondary;
  final Color highlight;
  final Color border;
  final Color lightTint;
  final Color darkTint;
  final Color lightAccent;

  Color inactiveTint(Brightness brightness) =>
      brightness == Brightness.dark ? darkTint : lightTint;

  Color indicator(Brightness brightness) =>
      brightness == Brightness.dark ? highlight : lightAccent;

  static ProviderRateTheme forProvider(String code) => switch (code) {
    'ANECO' => _aneco,
    'DLPC' => _davaoLight,
    'DORECO' => _doreco,
    _ => _fallback,
  };

  // Inspired by the supplied bronze, copper and champagne reference.
  static const _aneco = ProviderRateTheme(
    gradient: [Color(0xFF422619), Color(0xFF704322), Color(0xFF8B552F)],
    foreground: Color(0xFFFFF8EF),
    secondary: Color(0xFFF6E4D3),
    highlight: Color(0xFFE7C29A),
    border: Color(0xFFB77C47),
    lightTint: Color(0xFFF1E1D2),
    darkTint: Color(0xFF392B26),
    lightAccent: Color(0xFF8B552F),
  );

  // Indigo and sky blue accents on https://www.davaolight.com/.
  static const _davaoLight = ProviderRateTheme(
    gradient: [Color(0xFF181D4D), Color(0xFF2F338D), Color(0xFF364A92)],
    foreground: Color(0xFFF6F8FF),
    secondary: Color(0xFFDFEAFE),
    highlight: Color(0xFF79CCF1),
    border: Color(0xFF7C9EDB),
    lightTint: Color(0xFFE1E8FA),
    darkTint: Color(0xFF252F56),
    lightAccent: Color(0xFF2F338D),
  );

  // Charcoal and gold accents on https://doreco.net/.
  static const _doreco = ProviderRateTheme(
    gradient: [Color(0xFF23242D), Color(0xFF333645), Color(0xFF574A31)],
    foreground: Color(0xFFFFFBEE),
    secondary: Color(0xFFF1E8D4),
    highlight: Color(0xFFF3DB80),
    border: Color(0xFFD89B33),
    lightTint: Color(0xFFF0E8D4),
    darkTint: Color(0xFF363228),
    lightAccent: Color(0xFF7D5C1E),
  );

  static final _fallback = ProviderRateTheme(
    gradient: [Color(0xFF0F1F3D), Color(0xFF153C87), AppPalette.light.primary],
    foreground: Color(0xFFF8FBFF),
    secondary: Color(0xFFF0F5FF),
    highlight: Color(0xFFB8D5FF),
    border: AppPalette.dark.primary,
    lightTint: AppPalette.light.blueTint,
    darkTint: AppPalette.dark.blueTint,
    lightAccent: AppPalette.light.primary,
  );
}

import 'package:material_ui/material_ui.dart';

/// DeskPulse colour palette, exposed as a [ThemeExtension] so widgets read it
/// with `context.dp` and the AMOLED / accent variants switch without rebuilding
/// each screen by hand.
@immutable
class DpPalette extends ThemeExtension<DpPalette> {
  const DpPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.cardBorder,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.warning,
    required this.error,
    required this.track,
  });

  final Color background;
  final Color surface;
  final Color card;
  final Color cardBorder;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;
  final Color success;
  final Color warning;
  final Color error;

  /// Unfilled part of gauges and progress bars.
  final Color track;

  static const neon = DpPalette(
    background: Color(0xFF090812),
    surface: Color(0xFF141020),
    card: Color(0xFF1B1529),
    cardBorder: Color(0xFF2A2140),
    primary: Color(0xFFA855F7),
    secondary: Color(0xFF7C3AED),
    accent: Color(0xFFC084FC),
    textPrimary: Color(0xFFF5F3FF),
    textSecondary: Color(0xFFA49AB8),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    error: Color(0xFFF87171),
    track: Color(0xFF2A2140),
  );

  /// Builds the palette for the user's appearance choices.
  factory DpPalette.from({required AccentChoice accent, required bool amoled}) {
    var p = neon;
    switch (accent) {
      case AccentChoice.neonPurple:
        break;
      case AccentChoice.magenta:
        p = p.copyWith(
          primary: const Color(0xFFD946EF),
          secondary: const Color(0xFFA21CAF),
          accent: const Color(0xFFF0ABFC),
        );
      case AccentChoice.indigo:
        p = p.copyWith(
          primary: const Color(0xFF818CF8),
          secondary: const Color(0xFF4F46E5),
          accent: const Color(0xFFA5B4FC),
        );
    }
    if (amoled) {
      p = p.copyWith(
        background: const Color(0xFF000000),
        surface: const Color(0xFF0B0911),
        card: const Color(0xFF110D1A),
      );
    }
    return p;
  }

  @override
  DpPalette copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? cardBorder,
    Color? primary,
    Color? secondary,
    Color? accent,
    Color? textPrimary,
    Color? textSecondary,
    Color? success,
    Color? warning,
    Color? error,
    Color? track,
  }) {
    return DpPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      cardBorder: cardBorder ?? this.cardBorder,
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      accent: accent ?? this.accent,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      track: track ?? this.track,
    );
  }

  @override
  DpPalette lerp(DpPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return DpPalette(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      card: l(card, other.card),
      cardBorder: l(cardBorder, other.cardBorder),
      primary: l(primary, other.primary),
      secondary: l(secondary, other.secondary),
      accent: l(accent, other.accent),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      error: l(error, other.error),
      track: l(track, other.track),
    );
  }

  /// Colour for a 0..100 utilisation: accent until it gets high.
  Color forLoad(double percent) {
    if (percent >= 90) return error;
    if (percent >= 75) return warning;
    return primary;
  }

  /// Colour for a temperature in °C.
  Color forTemp(double celsius) {
    if (celsius >= 85) return error;
    if (celsius >= 72) return warning;
    return success;
  }
}

enum AccentChoice {
  neonPurple('Neon purple'),
  magenta('Magenta'),
  indigo('Indigo');

  const AccentChoice(this.label);
  final String label;
}

extension DpPaletteContext on BuildContext {
  DpPalette get dp => Theme.of(this).extension<DpPalette>() ?? DpPalette.neon;
}

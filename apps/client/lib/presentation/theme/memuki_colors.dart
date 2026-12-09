import 'package:flutter/material.dart';

import 'contrast.dart';

/// Colour modes. Each has its own palette; none is derived from another.
enum ColorMode {
  light(Brightness.light),
  dark(Brightness.dark),
  sepia(Brightness.light),
  contrastLight(Brightness.light),
  contrastDark(Brightness.dark);

  const ColorMode(this.brightness);

  final Brightness brightness;
}

/// Accent colours the user can choose from. The accent colours primary
/// actions, selection, and focus.
enum MemukiAccent { coral, orange, mustard, green, blue, purple, grey }

/// A colour with the colours drawn on it and its tinted background.
@immutable
class ToneColors {
  const ToneColors({
    required this.base,
    required this.onBase,
    required this.soft,
    required this.onSoft,
  });

  /// Derives the other colours from [base] for a palette with [background]
  /// and [text]: [soft] is [base] mixed into the background, and the colours
  /// drawn on each are the nearest that read at WCAG AA contrast. On paper,
  /// text on [soft] is a darker shade of [base] rather than a mix with
  /// [text], so it keeps its hue.
  factory ToneColors.of(
    Color base, {
    required Color background,
    required Color text,
    required double softness,
    double ratio = 4.5,
  }) {
    final soft = Color.lerp(background, base, softness)!;
    const white = Color(0xFFFFFFFF);
    const ink = Color(0xFF1C1A17);
    final onBase = contrastRatio(white, base) >= contrastRatio(ink, base)
        ? white
        : ink;
    return ToneColors(
      base: base,
      onBase: onBase,
      soft: soft,
      onSoft: readableOn(
        soft,
        base,
        text.computeLuminance() < 0.5
            ? HSLColor.fromColor(base)
                  .withLightness(ratio > 4.5 ? 0.1 : 0.2)
                  .toColor()
            : text,
        ratio: ratio,
      ),
    );
  }

  /// The solid colour, used for filled controls.
  final Color base;

  /// Text and icons on [base].
  final Color onBase;

  /// A tinted background, used for chips, highlights, and selected rows.
  final Color soft;

  /// Text and icons on [soft].
  final Color onSoft;

  static ToneColors lerp(ToneColors a, ToneColors b, double t) => ToneColors(
    base: Color.lerp(a.base, b.base, t)!,
    onBase: Color.lerp(a.onBase, b.onBase, t)!,
    soft: Color.lerp(a.soft, b.soft, t)!,
    onSoft: Color.lerp(a.onSoft, b.onSoft, t)!,
  );
}

/// Memuki's colour tokens: warm cream paper in light mode, neutral charcoal in
/// dark mode, and aged paper in sepia, with muted accents.
@immutable
class MemukiColors extends ThemeExtension<MemukiColors> {
  const MemukiColors({
    required this.mode,
    this.increasedContrast = false,
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.danger,
    required this.warning,
    required this.again,
    required this.hard,
    required this.good,
    required this.easy,
    required this.burned,
    required this.swatches,
  });

  /// The palette for [mode] and [accent]. With [contrast], faint text,
  /// muted text, and borders are strengthened to [contrastFaint],
  /// [contrastMuted], and [contrastBorder] against every surface, and accents
  /// read as text on them. High-contrast modes always have it.
  factory MemukiColors.of(
    ColorMode mode,
    MemukiAccent accent, {
    bool contrast = false,
  }) {
    final n = _neutrals[mode]!;
    final hues = _hues[mode]!;
    final dark = mode.brightness == Brightness.dark;
    final strong =
        contrast ||
        mode == ColorMode.contrastLight ||
        mode == ColorMode.contrastDark;
    final surfaces = [n.background, n.surface, n.raised, n.sunken];
    Color raise(Color c, double ratio) =>
        strong ? _reaching(c, n.text, surfaces, ratio) : c;
    Color accentOf(Color c) => strong ? _reaching(c, n.text, surfaces, 4.5) : c;
    ToneColors tone(Color base, {double? softness}) => ToneColors.of(
      base,
      background: n.surface,
      text: n.text,
      softness: softness ?? (dark ? 0.24 : 0.16),
      // Text on tints at AAA where contrast is increased.
      ratio: strong ? contrastMuted : 4.5,
    );
    // Grade buttons are large tinted areas on paper, so they take a stronger
    // tint than chips to read as their colour.
    ToneColors grade(Color base) => tone(base, softness: dark ? 0.24 : 0.34);
    return MemukiColors(
      mode: mode,
      increasedContrast: strong,
      background: n.background,
      surface: n.surface,
      surfaceRaised: n.raised,
      surfaceSunken: n.sunken,
      border: raise(n.border, contrastBorder),
      text: n.text,
      textMuted: raise(n.muted, contrastMuted),
      textFaint: raise(n.faint, contrastFaint),
      accent: tone(accentOf(hues.accents[accent]!)),
      danger: hues.accents[MemukiAccent.coral]!,
      warning: hues.accents[MemukiAccent.mustard]!,
      again: grade(hues.again),
      hard: grade(hues.hard),
      good: grade(hues.good),
      easy: grade(hues.easy),
      burned: grade(hues.burned),
      swatches: {
        for (final MapEntry(:key, :value) in hues.accents.entries)
          key: tone(accentOf(value)),
      },
    );
  }

  /// The contrast ratios faint text, muted text, and borders reach against
  /// every surface with increased contrast: WCAG AA for text, AAA for muted
  /// text, and the non-text minimum for borders.
  static const contrastFaint = 4.5;
  static const contrastMuted = 7.0;
  static const contrastBorder = 3.0;

  final ColorMode mode;

  /// Whether faint text, borders, and text on tints are strengthened: in
  /// the high-contrast modes, or with the contrast setting.
  final bool increasedContrast;

  Brightness get brightness => mode.brightness;

  /// Behind everything; the desk.
  final Color background;

  /// Cards, sheets, and panels on [background].
  final Color surface;

  /// Surfaces above [surface], such as menus and dialogs.
  final Color surfaceRaised;

  /// Wells set into a surface, such as text fields and tracks.
  final Color surfaceSunken;

  final Color border;
  final Color text;

  /// Secondary text.
  final Color textMuted;

  /// Placeholders and disabled text. Not for text that must be read.
  final Color textFaint;

  /// The chosen accent, for primary actions, selection, and focus.
  final ToneColors accent;

  final Color danger;

  /// For a problem that doesn't stop anything, but needs attention.
  final Color warning;

  /// Grade colours.
  final ToneColors again;
  final ToneColors hard;
  final ToneColors good;
  final ToneColors easy;

  /// Burned cards.
  final ToneColors burned;

  /// Every accent colour, for decks and tags, which carry a colour of their
  /// own.
  final Map<MemukiAccent, ToneColors> swatches;

  /// Focus rings.
  Color get focus => accent.base;

  @override
  MemukiColors copyWith() => this;

  @override
  MemukiColors lerp(MemukiColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return MemukiColors(
      mode: t < 0.5 ? mode : other.mode,
      increasedContrast: t < 0.5 ? increasedContrast : other.increasedContrast,
      background: c(background, other.background),
      surface: c(surface, other.surface),
      surfaceRaised: c(surfaceRaised, other.surfaceRaised),
      surfaceSunken: c(surfaceSunken, other.surfaceSunken),
      border: c(border, other.border),
      text: c(text, other.text),
      textMuted: c(textMuted, other.textMuted),
      textFaint: c(textFaint, other.textFaint),
      accent: ToneColors.lerp(accent, other.accent, t),
      danger: c(danger, other.danger),
      warning: c(warning, other.warning),
      again: ToneColors.lerp(again, other.again, t),
      hard: ToneColors.lerp(hard, other.hard, t),
      good: ToneColors.lerp(good, other.good, t),
      easy: ToneColors.lerp(easy, other.easy, t),
      burned: ToneColors.lerp(burned, other.burned, t),
      swatches: {
        for (final key in swatches.keys)
          key: ToneColors.lerp(swatches[key]!, other.swatches[key]!, t),
      },
    );
  }
}

/// The colour on the way from [from] to [towards] closest to [from] that
/// reaches [ratio] against every one of [backgrounds], or [towards].
Color _reaching(
  Color from,
  Color towards,
  List<Color> backgrounds,
  double ratio,
) {
  for (var t = 0.0; t <= 1; t += 0.05) {
    final color = Color.lerp(from, towards, t)!;
    if (backgrounds.every((b) => contrastRatio(color, b) >= ratio)) {
      return color;
    }
  }
  return towards;
}

typedef _Neutrals = ({
  Color background,
  Color surface,
  Color raised,
  Color sunken,
  Color border,
  Color text,
  Color muted,
  Color faint,
});

const _neutrals = <ColorMode, _Neutrals>{
  ColorMode.light: (
    background: Color(0xFFF3EEE6),
    surface: Color(0xFFFBF9F5),
    raised: Color(0xFFFFFFFF),
    sunken: Color(0xFFEBE5DB),
    border: Color(0xFFE2DACD),
    text: Color(0xFF2A2724),
    muted: Color(0xFF635D55),
    faint: Color(0xFFA29B91),
  ),
  ColorMode.dark: (
    background: Color(0xFF1A1B1E),
    surface: Color(0xFF232428),
    raised: Color(0xFF2B2D32),
    sunken: Color(0xFF141517),
    border: Color(0xFF35373D),
    text: Color(0xFFECE9E4),
    muted: Color(0xFFA9A6A0),
    faint: Color(0xFF75736E),
  ),
  ColorMode.sepia: (
    background: Color(0xFFE9DEC8),
    surface: Color(0xFFF4ECDB),
    raised: Color(0xFFF9F2E4),
    sunken: Color(0xFFDFD2B8),
    border: Color(0xFFD5C6A8),
    text: Color(0xFF3A2E21),
    muted: Color(0xFF63523F),
    faint: Color(0xFF9C8A72),
  ),
  // Pure black and white, panels told apart by their borders.
  ColorMode.contrastLight: (
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    sunken: Color(0xFFEFEFEF),
    border: Color(0xFF6B6B6B),
    text: Color(0xFF000000),
    muted: Color(0xFF2E2E2E),
    faint: Color(0xFF4F4F4F),
  ),
  ColorMode.contrastDark: (
    background: Color(0xFF000000),
    surface: Color(0xFF000000),
    raised: Color(0xFF121212),
    sunken: Color(0xFF1C1C1C),
    border: Color(0xFF9E9E9E),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFFDEDEDE),
    faint: Color(0xFFBDBDBD),
  ),
};

typedef _Hues = ({
  Map<MemukiAccent, Color> accents,
  Color again,
  Color hard,
  Color good,
  Color easy,
  Color burned,
});

const _paperAccents = {
  MemukiAccent.coral: Color(0xFFB84A38),
  MemukiAccent.orange: Color(0xFFA9561A),
  MemukiAccent.mustard: Color(0xFF856310),
  MemukiAccent.green: Color(0xFF2E7650),
  MemukiAccent.blue: Color(0xFF26467A),
  MemukiAccent.purple: Color(0xFF654A96),
  MemukiAccent.grey: Color(0xFF55524D),
};

const _darkAccents = {
  MemukiAccent.coral: Color(0xFFEF8C79),
  MemukiAccent.orange: Color(0xFFF0A461),
  MemukiAccent.mustard: Color(0xFFE2BE5E),
  MemukiAccent.green: Color(0xFF80C79C),
  MemukiAccent.blue: Color(0xFF86ABE2),
  MemukiAccent.purple: Color(0xFFB99FE6),
  MemukiAccent.grey: Color(0xFFB6B2AB),
};

const _Hues _paperHues = (
  accents: _paperAccents,
  again: Color(0xFFD9725F),
  hard: Color(0xFFDDAA48),
  good: Color(0xFF79AE86),
  easy: Color(0xFF6E9AD6),
  burned: Color(0xFFE08A3C),
);

const _Hues _darkHues = (
  accents: _darkAccents,
  again: Color(0xFFD8735F),
  hard: Color(0xFFD9A84B),
  good: Color(0xFF6FAA80),
  easy: Color(0xFF7A9FCF),
  burned: Color(0xFFE08A3C),
);

/// High-contrast modes start from the same hues; accents are strengthened
/// when the palette is built.
const _hues = <ColorMode, _Hues>{
  ColorMode.light: _paperHues,
  ColorMode.sepia: _paperHues,
  ColorMode.contrastLight: _paperHues,
  ColorMode.dark: _darkHues,
  ColorMode.contrastDark: _darkHues,
};

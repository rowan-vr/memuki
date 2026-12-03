import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../storage/device_preferences.dart';
import '../../storage/providers.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/memuki_layout.dart';

/// The colour mode the user chose. [system] follows the platform between
/// light and dark; sepia and the high-contrast modes are only ever chosen
/// explicitly.
enum ModeChoice { system, light, dark, sepia, highContrast }

/// The appearance the user chose for this device.
@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.mode = ModeChoice.system,
    this.accent = MemukiAccent.blue,
    this.cardStyle = CardStyle.notecard,
    this.density = Density.comfortable,
    this.contrast = false,
    this.highContrast = Brightness.light,
  });

  /// Reads the settings from [prefs]. Missing or unknown values fall back to
  /// the defaults.
  factory AppearanceSettings.read(DevicePreferences prefs) {
    T read<T extends Enum>(String key, List<T> values, T fallback) {
      final name = prefs.getString(key);
      return values.where((v) => v.name == name).firstOrNull ?? fallback;
    }

    const defaults = AppearanceSettings();
    return AppearanceSettings(
      mode: read(_modeKey, ModeChoice.values, defaults.mode),
      accent: read(_accentKey, MemukiAccent.values, defaults.accent),
      cardStyle: read(_cardStyleKey, CardStyle.values, defaults.cardStyle),
      density: read(_densityKey, Density.values, defaults.density),
      contrast: prefs.getString(_contrastKey) == 'true',
      highContrast: read(
        _highContrastKey,
        Brightness.values,
        defaults.highContrast,
      ),
    );
  }

  static const _modeKey = 'appearance.mode';
  static const _accentKey = 'appearance.accent';
  static const _cardStyleKey = 'appearance.cardStyle';
  static const _densityKey = 'appearance.density';
  static const _contrastKey = 'appearance.contrast';
  static const _highContrastKey = 'appearance.highContrast';

  final ModeChoice mode;
  final MemukiAccent accent;
  final CardStyle cardStyle;
  final Density density;

  /// Whether faint and muted text and borders are strengthened in every
  /// mode.
  final bool contrast;

  /// Light or dark, for the high-contrast mode.
  final Brightness highContrast;

  AppearanceSettings copyWith({
    ModeChoice? mode,
    MemukiAccent? accent,
    CardStyle? cardStyle,
    Density? density,
    bool? contrast,
    Brightness? highContrast,
  }) => AppearanceSettings(
    mode: mode ?? this.mode,
    accent: accent ?? this.accent,
    cardStyle: cardStyle ?? this.cardStyle,
    density: density ?? this.density,
    contrast: contrast ?? this.contrast,
    highContrast: highContrast ?? this.highContrast,
  );

  Future<void> write(DevicePreferences prefs) async {
    await prefs.setString(_modeKey, mode.name);
    await prefs.setString(_accentKey, accent.name);
    await prefs.setString(_cardStyleKey, cardStyle.name);
    await prefs.setString(_densityKey, density.name);
    await prefs.setString(_contrastKey, '$contrast');
    await prefs.setString(_highContrastKey, highContrast.name);
  }

  ColorMode get _lightMode => switch (mode) {
    ModeChoice.sepia => ColorMode.sepia,
    ModeChoice.highContrast => ColorMode.contrastLight,
    _ => ColorMode.light,
  };

  ColorMode get _darkMode =>
      mode == ModeChoice.highContrast ? ColorMode.contrastDark : ColorMode.dark;

  /// The theme used while the platform is light: light, or the light mode
  /// chosen.
  ThemeData get theme => _build(_lightMode);

  /// The theme used while the platform is dark.
  ThemeData get darkTheme => _build(_darkMode);

  /// [theme] and [darkTheme] with increased contrast, for when the platform
  /// asks for it.
  ThemeData get highContrastTheme => _build(_lightMode, contrast: true);
  ThemeData get highContrastDarkTheme => _build(_darkMode, contrast: true);

  /// Which of [theme] and [darkTheme] applies.
  ThemeMode get themeMode => switch (mode) {
    ModeChoice.system => ThemeMode.system,
    ModeChoice.light || ModeChoice.sepia => ThemeMode.light,
    ModeChoice.dark => ThemeMode.dark,
    ModeChoice.highContrast =>
      highContrast == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  };

  ThemeData _build(ColorMode colorMode, {bool contrast = false}) =>
      AppTheme.build(
        Appearance(
          mode: colorMode,
          accent: accent,
          cardStyle: cardStyle,
          density: density,
          contrast: contrast || this.contrast,
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is AppearanceSettings &&
      other.mode == mode &&
      other.accent == accent &&
      other.cardStyle == cardStyle &&
      other.density == density &&
      other.contrast == contrast &&
      other.highContrast == highContrast;

  @override
  int get hashCode =>
      Object.hash(mode, accent, cardStyle, density, contrast, highContrast);
}

/// The appearance for this device, saved in its preferences.
final appearanceProvider =
    NotifierProvider<AppearanceNotifier, AppearanceSettings>(
      AppearanceNotifier.new,
    );

class AppearanceNotifier extends Notifier<AppearanceSettings> {
  @override
  AppearanceSettings build() =>
      AppearanceSettings.read(ref.watch(devicePreferencesProvider));

  /// Applies [change] to the current settings at once and saves the result.
  Future<void> change(
    AppearanceSettings Function(AppearanceSettings current) change,
  ) {
    state = change(state);
    return state.write(ref.read(devicePreferencesProvider));
  }
}

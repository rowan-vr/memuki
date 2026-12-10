import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../storage/device_preferences.dart';
import '../../storage/providers.dart';

/// What a key does on the review screen.
enum ReviewAction {
  primary,
  again,
  hard,
  good,
  easy,
  undo,
  replay,
  edit,
  suspend,
  bury,
  burn,
}

/// A key with the modifiers held while pressing it.
typedef KeyChord = ({
  LogicalKeyboardKey key,
  bool control,
  bool shift,
  bool alt,
  bool meta,
});

/// [key] with no modifiers.
KeyChord plainKey(LogicalKeyboardKey key) =>
    (key: key, control: false, shift: false, alt: false, meta: false);

/// [chord] as shown to the user, such as "Ctrl+Shift+Z" or "Space".
String chordLabel(KeyChord chord) => [
  if (chord.control) 'Ctrl',
  if (chord.meta) 'Meta',
  if (chord.alt) 'Alt',
  if (chord.shift) 'Shift',
  switch (chord.key) {
    LogicalKeyboardKey.space => 'Space',
    final key when key.keyLabel.trim().isNotEmpty => key.keyLabel,
    final key => key.debugName ?? '#${key.keyId}',
  },
].join('+');

/// The keys of the review screen chosen for this device.
@immutable
class ReviewShortcuts {
  const ReviewShortcuts(this.keys);

  /// Reads the keys from [prefs]. An action never saved has its default
  /// keys; entries that cannot be read are left out.
  factory ReviewShortcuts.read(DevicePreferences prefs) => ReviewShortcuts({
    for (final action in ReviewAction.values)
      action: switch (prefs.getString(_key(action))) {
        null => defaults.keys[action]!,
        final saved => [for (final entry in saved.split(',')) ?_decode(entry)],
      },
  });

  static final defaults = ReviewShortcuts({
    ReviewAction.primary: [
      plainKey(LogicalKeyboardKey.space),
      plainKey(LogicalKeyboardKey.enter),
    ],
    ReviewAction.again: [plainKey(LogicalKeyboardKey.digit1)],
    ReviewAction.hard: [plainKey(LogicalKeyboardKey.digit2)],
    ReviewAction.good: [plainKey(LogicalKeyboardKey.digit3)],
    ReviewAction.easy: [plainKey(LogicalKeyboardKey.digit4)],
    ReviewAction.undo: [plainKey(LogicalKeyboardKey.keyZ)],
    ReviewAction.replay: [plainKey(LogicalKeyboardKey.keyR)],
    // As in Anki where it has one: E, @ and -.
    ReviewAction.edit: [plainKey(LogicalKeyboardKey.keyE)],
    ReviewAction.suspend: [
      (
        key: LogicalKeyboardKey.digit2,
        control: false,
        shift: true,
        alt: false,
        meta: false,
      ),
    ],
    ReviewAction.bury: [plainKey(LogicalKeyboardKey.minus)],
    ReviewAction.burn: [plainKey(LogicalKeyboardKey.keyB)],
  });

  final Map<ReviewAction, List<KeyChord>> keys;

  /// The action [chord] is bound to, if any.
  ReviewAction? actionOf(KeyChord chord) =>
      keys.entries.where((e) => e.value.contains(chord)).firstOrNull?.key;

  /// Binds [chord] to [action], taking it off any other action.
  ReviewShortcuts add(ReviewAction action, KeyChord chord) => ReviewShortcuts({
    for (final MapEntry(key: a, value: chords) in keys.entries)
      a: [
        ...chords.where((c) => a == action || c != chord),
        if (a == action && !chords.contains(chord)) chord,
      ],
  });

  ReviewShortcuts remove(ReviewAction action, KeyChord chord) =>
      ReviewShortcuts({
        ...keys,
        action: [...keys[action]!.where((c) => c != chord)],
      });

  /// The bindings for a [CallbackShortcuts], calling [run] with the action.
  Map<ShortcutActivator, VoidCallback> bindings(
    void Function(ReviewAction action) run,
  ) => {
    for (final MapEntry(key: action, value: chords) in keys.entries)
      for (final c in chords)
        SingleActivator(
          c.key,
          control: c.control,
          shift: c.shift,
          alt: c.alt,
          meta: c.meta,
        ): () =>
            run(action),
  };

  Future<void> write(DevicePreferences prefs) async {
    for (final MapEntry(key: action, value: chords) in keys.entries) {
      await prefs.setString(_key(action), chords.map(_encode).join(','));
    }
  }

  static String _key(ReviewAction action) => 'shortcuts.review.${action.name}';

  /// "csam:`keyId`", with a letter for each modifier held.
  static String _encode(KeyChord c) =>
      '${c.control ? 'c' : ''}${c.shift ? 's' : ''}${c.alt ? 'a' : ''}'
      '${c.meta ? 'm' : ''}:${c.key.keyId}';

  static KeyChord? _decode(String entry) {
    final [mods, id] = switch (entry.split(':')) {
      final parts when parts.length == 2 => parts,
      _ => const ['', ''],
    };
    final keyId = int.tryParse(id);
    if (keyId == null) return null;
    return (
      key:
          LogicalKeyboardKey.findKeyByKeyId(keyId) ?? LogicalKeyboardKey(keyId),
      control: mods.contains('c'),
      shift: mods.contains('s'),
      alt: mods.contains('a'),
      meta: mods.contains('m'),
    );
  }
}

/// The review keys for this device, saved in its preferences.
/// Whether to show keys next to actions. Phones have no keyboard to press
/// them on, so they don't.
// shortcut: a phone with a keyboard attached sees no hints either; check
// for one if anyone asks.
// Not final, so tests can be on a phone.
bool showShortcutKeys = kIsWeb || !(Platform.isAndroid || Platform.isIOS);

final reviewShortcutsProvider =
    NotifierProvider<ReviewShortcutsNotifier, ReviewShortcuts>(
      ReviewShortcutsNotifier.new,
    );

class ReviewShortcutsNotifier extends Notifier<ReviewShortcuts> {
  @override
  ReviewShortcuts build() =>
      ReviewShortcuts.read(ref.watch(devicePreferencesProvider));

  /// Applies [change] at once and saves the result.
  Future<void> change(
    ReviewShortcuts Function(ReviewShortcuts current) change,
  ) {
    state = change(state);
    return state.write(ref.read(devicePreferencesProvider));
  }
}

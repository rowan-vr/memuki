import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/settings/review_shortcuts.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../../helpers/pump_app.dart';

const _ctrlG = (
  key: LogicalKeyboardKey.keyG,
  control: true,
  shift: false,
  alt: false,
  meta: false,
);

void main() {
  group('ReviewShortcuts', () {
    test('reads what it wrote, modifiers and empty actions included', () async {
      final prefs = MemoryDevicePreferences();
      final shortcuts = ReviewShortcuts.defaults
          .add(ReviewAction.good, _ctrlG)
          .remove(ReviewAction.undo, plainKey(LogicalKeyboardKey.keyZ));
      await shortcuts.write(prefs);
      expect(ReviewShortcuts.read(prefs).keys, shortcuts.keys);
      expect(ReviewShortcuts.read(prefs).keys[ReviewAction.undo], isEmpty);
    });

    test(
      'actions never saved have their defaults; bad entries are left out',
      () {
        final read = ReviewShortcuts.read(
          MemoryDevicePreferences({
            'shortcuts.review.good':
                'c:${LogicalKeyboardKey.keyG.keyId},x,1:2:3',
          }),
        );
        expect(read.keys[ReviewAction.good], [_ctrlG]);
        expect(
          read.keys[ReviewAction.primary],
          ReviewShortcuts.defaults.keys[ReviewAction.primary],
        );
      },
    );

    test('adding a key takes it off other actions, once', () {
      final three = plainKey(LogicalKeyboardKey.digit3);
      final moved = ReviewShortcuts.defaults
          .add(ReviewAction.easy, three)
          .add(ReviewAction.easy, three);
      expect(moved.keys[ReviewAction.good], isEmpty);
      expect(moved.keys[ReviewAction.easy], [
        plainKey(LogicalKeyboardKey.digit4),
        three,
      ]);
      expect(moved.actionOf(three), ReviewAction.easy);
      expect(moved.actionOf(_ctrlG), isNull);
    });

    test('labels name the modifiers, then the key', () {
      expect(chordLabel(plainKey(LogicalKeyboardKey.space)), 'Space');
      expect(chordLabel(plainKey(LogicalKeyboardKey.enter)), 'Enter');
      expect(chordLabel(_ctrlG), 'Ctrl+G');
      expect(
        chordLabel((
          key: LogicalKeyboardKey.digit1,
          control: false,
          shift: true,
          alt: true,
          meta: true,
        )),
        'Meta+Alt+Shift+1',
      );
    });

    test('bindings run the action of each key', () {
      final run = <ReviewAction>[];
      final bindings = ReviewShortcuts.defaults
          .add(ReviewAction.good, _ctrlG)
          .bindings(run.add);
      final ctrlG = bindings.entries.singleWhere(
        (e) => (e.key as SingleActivator).control,
      );
      expect((ctrlG.key as SingleActivator).trigger, LogicalKeyboardKey.keyG);
      ctrlG.value();
      expect(run, [ReviewAction.good]);
      expect(bindings, hasLength(13));
    });
  });

  testWidgets('keys are added, moved, removed, and reset', (tester) async {
    final prefs = MemoryDevicePreferences();
    Map<ReviewAction, List<KeyChord>> saved() =>
        ReviewShortcuts.read(prefs).keys;
    // The Add key buttons follow the actions' order.
    Finder addTo(ReviewAction action) =>
        find.text('Add key').at(ReviewAction.values.indexOf(action));

    await tester.pumpApp(size: const Size(1280, 1400), preferences: prefs);
    try {
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keyboard shortcuts'));
      await tester.pumpAndSettle();
      expect(find.text('Space'), findsOneWidget);
      expect(find.text('Enter'), findsOneWidget);

      await tester.tap(addTo(ReviewAction.good));
      await tester.pumpAndSettle();
      expect(find.text('Press a key for Good'), findsOneWidget);
      // A modifier alone waits for the key it is held with.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('Press a key for Good'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Ctrl+G'), findsOneWidget);
      expect(saved()[ReviewAction.good], contains(_ctrlG));

      await tester.tap(addTo(ReviewAction.easy));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.pumpAndSettle();
      expect(find.text('3 moved from Good'), findsOneWidget);
      expect(
        saved()[ReviewAction.easy],
        contains(plainKey(LogicalKeyboardKey.digit3)),
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        saved()[ReviewAction.good],
        contains(plainKey(LogicalKeyboardKey.digit3)),
      );
      expect(saved()[ReviewAction.easy], [plainKey(LogicalKeyboardKey.digit4)]);

      await tester.tap(addTo(ReviewAction.hard));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Press a key for Hard'), findsNothing);
      expect(saved()[ReviewAction.hard], [plainKey(LogicalKeyboardKey.digit2)]);

      await tester.tap(find.bySemanticsLabel('Remove Z'));
      await tester.pumpAndSettle();
      expect(saved()[ReviewAction.undo], isEmpty);
      expect(find.text('No key'), findsOneWidget);

      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(saved(), ReviewShortcuts.defaults.keys);
      expect(find.text('Ctrl+G'), findsNothing);
    } finally {
      // Settings watches the collections; unmounting fires drift's close
      // timer before the test ends.
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 1));
      }
    }
  });
}

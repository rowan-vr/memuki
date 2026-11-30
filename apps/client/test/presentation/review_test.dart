import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/l10n/generated/app_localizations_en.dart';
import 'package:memuki/presentation/decks/decks_screen.dart';
import 'package:memuki/presentation/shell/app_shell.dart';
import 'package:memuki/presentation/study/review_screen.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Repositories repos;

  setUp(() {
    db = openTestDatabase();
    repos = Repositories(db);
  });

  /// Seeds a deck with a card for each of [fronts], showing Front on the
  /// front and [back] on the back.
  Future<void> seed(
    WidgetTester tester,
    List<String> fronts, {
    String back = '{back | answer}',
    String extraFront = '',
  }) => tester.runAsync(() async {
    final japanese = await repos.seedCollection();
    final type = japanese.noteType;
    await repos.noteTypes.updateNoteType(
      type.copyWith(
        templates: [
          type.templates.single.copyWith(
            source: '{front | {field Front}$extraFront}\n$back',
          ),
        ],
      ),
    );
    for (final front in fronts) {
      await japanese.addNote(front);
    }
  });

  /// Settles, letting the database answer in between.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// A test that ends by taking the app down, so the database's streams
  /// close before the test does.
  void reviewTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      });

  Future<void> study(WidgetTester tester) async {
    await tester.pumpApp(
      size: const Size(1280, 1000),
      database: db,
      preferences: MemoryDevicePreferences(),
    );
    await settle(tester);
    await tester.tap(find.text('Decks'));
    await settle(tester);
    await tester.tap(find.text('Vocab'));
    await settle(tester);
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await settle(tester);
  }

  Future<int> reviews(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.reviewEvents).get()))!.length;

  reviewTest('a deck is studied with the mouse, then done', (tester) async {
    await seed(tester, ['猫']);
    await study(tester);
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing, reason: 'no sidebar');
    expect(find.text('猫'), findsOneWidget);
    expect(find.text('answer'), findsNothing);

    await tester.tap(find.text('Show answer'));
    await settle(tester);
    expect(find.text('answer'), findsOneWidget);
    expect(find.text('Again'), findsOneWidget);
    expect(find.text('1 min'), findsWidgets);

    await tester.tap(find.text('Easy'));
    await settle(tester);
    expect(await reviews(tester), 1);
    expect(find.text('Done for now'), findsOneWidget);

    await tester.tap(find.text('Back to decks'));
    await settle(tester);
    expect(find.byType(DecksScreen), findsOneWidget);
  });

  reviewTest('keys reveal, grade, and undo', (tester) async {
    await seed(tester, ['猫', '犬']);
    await study(tester);
    expect(find.text('猫'), findsOneWidget);

    await key(tester, LogicalKeyboardKey.space);
    expect(find.text('answer'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.digit4);
    expect(find.text('犬'), findsOneWidget);
    expect(await reviews(tester), 1);

    await key(tester, LogicalKeyboardKey.keyZ);
    expect(find.text('猫'), findsOneWidget, reason: 'undone, shown again');
    expect(find.text('answer'), findsNothing);
    expect(await reviews(tester), 2, reason: 'an undo is an event');

    await key(tester, LogicalKeyboardKey.enter);
    await key(tester, LogicalKeyboardKey.enter);
    expect(find.text('犬'), findsOneWidget, reason: 'Enter grades Good');
  });

  reviewTest('a typed answer is typed, then compared', (tester) async {
    // The answer typed is the card's own front, so it can be right.
    await seed(
      tester,
      ['cat'],
      extraFront: '\n{type Front}',
      back: '{back | {type Front}}',
    );
    await study(tester);
    final box = find.byType(TextField);
    expect(box, findsOneWidget);
    expect(tester.binding.focusManager.primaryFocus, isNotNull);

    await tester.enterText(box, 'cta');
    await key(tester, LogicalKeyboardKey.digit3);
    expect(await reviews(tester), 0, reason: 'keys type while in the box');
    expect(find.text('Again'), findsNothing);

    await key(tester, LogicalKeyboardKey.enter);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.byType(TextField), findsNothing, reason: 'compared instead');
    expect(await reviews(tester), 0, reason: 'Enter only reveals');
    expect(find.text('cta', findRichText: true), findsOneWidget);
    expect(find.text('cat', findRichText: true), findsWidgets);

    await key(tester, LogicalKeyboardKey.digit1);
    expect(await reviews(tester), 1, reason: 'keys grade again once revealed');
  });

  group('intervals', () {
    final l10n = AppLocalizationsEn();
    String format(Duration d) => formatInterval(l10n, d);

    test('take the largest unit that fits', () {
      expect(format(const Duration(seconds: 20)), '1 min');
      expect(format(const Duration(minutes: 10)), '10 min');
      expect(format(const Duration(hours: 4)), '4 hr');
      expect(format(const Duration(days: 3)), '3 days');
      expect(format(const Duration(days: 75)), '3 months');
      expect(format(const Duration(days: 548)), '1.5 yr');
    });
  });
}

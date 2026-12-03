import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/preset.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Repositories repos;
  late MemoryDevicePreferences prefs;
  late Collection collection;
  late Deck parent;
  late Deck child;

  setUp(() {
    db = openTestDatabase();
    repos = Repositories(db);
    prefs = MemoryDevicePreferences();
    collection = Collection(id: CollectionId.generate(), name: 'Japanese');
    parent = Deck(
      id: DeckId.generate(),
      collectionId: collection.id,
      name: 'Japanese',
    );
    child = Deck(
      id: DeckId.generate(),
      collectionId: collection.id,
      parentId: parent.id,
      name: 'Kanji',
    );
  });

  /// Settles, letting the database answer in between.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// A test that ends by taking the app down, so the database's streams
  /// close before the test does.
  void presetTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 1200),
  }) async {
    await tester.runAsync(() async {
      await repos.collections.createCollection(collection);
      await repos.collections.createDeck(parent);
      await repos.collections.createDeck(child);
    });
    await tester.pumpApp(size: size, database: db, preferences: prefs);
    await settle(tester);
  }

  /// Opens the study options of [deck] from its menu on the Decks tab.
  Future<void> openOptions(WidgetTester tester, Deck deck) async {
    await tap(tester, find.text('Decks').first);
    await tap(tester, find.bySemanticsLabel('Actions for ${deck.name}'));
    await tap(
      tester,
      find
          .descendant(
            of: find.byType(Menu),
            matching: find.text('Study options'),
          )
          .last,
    );
  }

  /// The number field of the setting labelled [label].
  Finder field(String label) => find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
    matching: find.byType(TextField),
  );

  Future<void> enter(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<Preset> effective(WidgetTester tester, Deck deck) async =>
      (await tester.runAsync(() => repos.presets.effectivePreset(deck.id)))!;

  Future<Deck> reload(WidgetTester tester, Deck deck) async =>
      (await tester.runAsync(() => repos.collections.deck(deck.id)))!;

  presetTest('basic settings save a new version of the shared preset', (
    tester,
  ) async {
    await pump(tester);
    await openOptions(tester, child);

    expect(find.text('Study options: Kanji'), findsOneWidget);
    expect(find.text('Same as parent (Default)'), findsOneWidget);
    expect(find.textContaining('2 decks use this preset'), findsOneWidget);
    // Advanced settings are hidden at first.
    expect(find.text('Daily limits'), findsWidgets);
    expect(find.text('Ease'), findsNothing);
    expect(find.text('Order'), findsNothing);

    await enter(tester, 'New cards per day', '5');
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.ensureVisible(find.text('Play audio automatically'));
    await tap(tester, find.text('Play audio automatically'));
    await tap(tester, find.text('Save'));

    expect(find.text('Unsaved changes'), findsNothing);
    final saved = (await effective(tester, parent)).version;
    expect(saved.newCardsPerDay, 5);
    expect(saved.autoplayAudio, isFalse);
  });

  presetTest('advanced settings show and hide without losing the draft', (
    tester,
  ) async {
    await pump(tester);
    await openOptions(tester, parent);

    await enter(tester, 'Reviews per day', '42');
    await tap(tester, find.text('Show advanced'));
    expect(prefs.getString('presets.advanced'), 'true');
    expect(find.text('Ease'), findsWidgets);
    expect(find.text('Order'), findsOneWidget);

    // An error in a setting that gets hidden stays discoverable.
    await enter(tester, 'Graduating interval (days)', '0');
    await tap(tester, find.text('Show advanced'));
    expect(prefs.getString('presets.advanced'), 'false');
    expect(find.text('Ease'), findsNothing);
    expect(
      find.text('Some advanced settings need fixing before you can save.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Show'));
    expect(find.text('1–36500'), findsOneWidget);

    // Steps that cannot be read say how to write them.
    await tester.enterText(find.widgetWithText(TextField, 'Steps').first, '5x');
    await tester.pump();
    expect(find.text('Use steps like 10m, 1h, 2d'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Steps').first, '');
    await tester.pump();
    expect(find.text('Add at least one step'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Steps').first,
      '1m 2h 3d',
    );
    await enter(tester, 'Graduating interval (days)', '4');

    // The section list scrolls to a section.
    await tap(
      tester,
      find.descendant(
        of: find.bySemanticsLabel('Sections'),
        matching: find.text('Ease'),
      ),
    );

    // Draft kept across the switch, and every setting saved.
    expect(
      tester.widget<TextField>(field('Reviews per day')).controller!.text,
      '42',
    );
    await tap(tester, find.text('Save'));
    final saved = (await effective(tester, parent)).version;
    expect(saved.reviewsPerDay, 42);
    expect(saved.schedulerConfig['graduatingInterval'], 4);
    expect(saved.schedulerConfig['learningSteps'], [1, 120, 3 * 24 * 60]);
  });

  presetTest('a deck gets a new preset of its own, and inherits again', (
    tester,
  ) async {
    await pump(tester);
    await openOptions(tester, child);

    await tap(tester, find.text('New preset'));
    await tester.enterText(find.byType(TextField).last, 'Kanji drill');
    await tester.pump();
    await tap(tester, find.text('Create').last);

    final own = await reload(tester, child);
    expect(own.presetId, isNotNull);
    expect((await effective(tester, child)).name, 'Kanji drill');
    expect(find.textContaining('1 deck uses this preset'), findsOneWidget);

    await tap(tester, find.bySemanticsLabel(RegExp('^Preset: Kanji drill')));
    await tap(tester, find.text('Same as parent').last);
    expect((await reload(tester, child)).presetId, isNull);
    expect(find.text('Same as parent (Default)'), findsOneWidget);
  });

  presetTest('leaving with unsaved changes asks first', (tester) async {
    await pump(tester);
    await openOptions(tester, parent);
    await enter(tester, 'New cards per day', '7');
    await tap(tester, find.bySemanticsLabel('Back'));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tap(tester, find.text('Discard'));
    expect(find.text('Study options: Japanese'), findsNothing);
    expect((await effective(tester, parent)).version.newCardsPerDay, 50);
  });

  presetTest('settings list presets, and make, rename and delete them', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.text('Settings').first);
    await tap(tester, find.text('Study presets'));
    expect(find.text('Default'), findsWidgets);

    await tap(tester, find.text('New preset'));
    await tester.enterText(find.byType(TextField).last, 'Sprint');
    await tester.pump();
    await tap(tester, find.text('Create').last);
    expect(find.text('Sprint'), findsWidgets);
    expect(find.text('No decks use this preset.'), findsOneWidget);

    await tap(tester, find.bySemanticsLabel('Actions for “Sprint”'));
    await tap(tester, find.text('Rename preset').last);
    await tester.enterText(find.byType(TextField).last, 'Marathon');
    await tester.pump();
    await tap(tester, find.text('Save').last);
    expect(find.text('Marathon'), findsWidgets);

    await tap(tester, find.bySemanticsLabel('Actions for “Marathon”'));
    await tap(tester, find.text('Delete preset').last);
    await tap(tester, find.text('Delete').last);
    expect(find.text('Study presets'), findsWidgets);
    final names = await tester.runAsync(
      () async => [
        for (final p in await repos.presets.presets(collection.id)) p.name,
      ],
    );
    expect(names, ['Default']);
  });

  presetTest('the day start is picked in settings', (tester) async {
    await pump(tester);
    await tap(tester, find.text('Settings').first);
    expect(find.text('Collection · Japanese'), findsOneWidget);
    expect(find.text('3:00 AM'), findsOneWidget);
    await tap(tester, find.text('Next day starts at'));
    await tap(tester, find.text('5:00 AM').last);
    final saved = await tester.runAsync(
      () => repos.collections.collection(collection.id),
    );
    expect(saved!.dayStart, const Duration(hours: 5));
  });

  presetTest('narrow windows leave out the section list', (tester) async {
    await pump(tester, size: const Size(400, 900));
    await openOptions(tester, parent);
    expect(find.bySemanticsLabel('Sections'), findsNothing);
    expect(find.text('New cards per day'), findsOneWidget);
  });
}

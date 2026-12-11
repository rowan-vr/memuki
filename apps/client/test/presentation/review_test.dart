import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/domain/study_card.dart';
import 'package:memuki/l10n/generated/app_localizations_en.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/indicators.dart';
import 'package:memuki/presentation/content/media.dart';
import 'package:memuki/presentation/decks/decks_screen.dart';
import 'package:memuki/presentation/shell/app_shell.dart';
import 'package:memuki/presentation/study/review_screen.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/scheduler/study_day.dart';
import 'package:memuki/services/review_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../helpers/phone.dart';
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
        // Even when the test fails, or the open database watches keep the
        // run from finishing.
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      });

  Future<void> study(
    WidgetTester tester, {
    List<Override> overrides = const [],
    DevicePreferences? preferences,
  }) async {
    await tester.pumpApp(
      size: const Size(1280, 1000),
      database: db,
      preferences: preferences ?? MemoryDevicePreferences(),
      overrides: overrides,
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

  group('burned cards', () {
    /// Burns the cards of the notes with [fronts], in that order.
    Future<void> burn(WidgetTester tester, List<String> fronts) =>
        tester.runAsync(() async {
          final service = ReviewService(
            db: repos.db,
            collections: repos.collections,
            presets: repos.presets,
            cards: repos.cards,
            notes: repos.notes,
            tags: repos.tags,
            reviews: repos.reviews,
            schedulers: allSchedulers,
          );
          final collection = (await repos.collections.collections()).single;
          final notes = await repos.notes.notes(collection.id);
          for (final front in fronts) {
            final note = notes.firstWhere(
              (n) => n.fields.values.first == front,
            );
            final card = (await repos.cards.cardsOfNote(note.id)).single;
            await service.burn(card.id);
          }
        });

    Future<StudyCardState> stateOf(WidgetTester tester, String front) async =>
        (await tester.runAsync(() async {
          final collection = (await repos.collections.collections()).single;
          final note = (await repos.notes.notes(collection.id))
              .firstWhere((n) => n.fields.values.first == front);
          final card = (await repos.cards.cardsOfNote(note.id)).single;
          return (await repos.cards.schedulingState(card.id))!.state;
        }))!;

    Future<void> openDecks(WidgetTester tester) async {
      await tester.pumpApp(
        size: const Size(1280, 1000),
        database: db,
        preferences: MemoryDevicePreferences(),
      );
      await settle(tester);
      await tester.tap(find.text('Decks'));
      await settle(tester);
    }

    reviewTest('are reviewed from the deck menu, each once, oldest first', (
      tester,
    ) async {
      await seed(tester, ['猫', '犬', '鳥']);
      await burn(tester, ['猫', '犬']);
      await openDecks(tester);
      await tester.tap(find.bySemanticsLabel('Actions for Vocab'));
      await settle(tester);
      await tester.tap(find.text('Review 2 burned cards'));
      await settle(tester);

      expect(find.text('Burned · Vocab'), findsOneWidget);
      expect(find.text('2 burned cards left'), findsOneWidget);
      expect(find.text('猫'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.space);
      expect(find.text('Stays burned'), findsNWidgets(3));

      await key(tester, LogicalKeyboardKey.digit3);
      expect(await stateOf(tester, '猫'), StudyCardState.burned);
      expect(find.text('犬'), findsOneWidget, reason: 'each card once');
      expect(find.text('1 burned card left'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.keyZ);
      expect(find.text('猫'), findsOneWidget, reason: 'undone, shown again');
      await key(tester, LogicalKeyboardKey.space);
      await key(tester, LogicalKeyboardKey.digit3);

      await key(tester, LogicalKeyboardKey.space);
      await key(tester, LogicalKeyboardKey.digit1);
      expect(await stateOf(tester, '犬'), StudyCardState.relearning);
      expect(find.text('Burned cards reviewed'), findsOneWidget);
      expect(find.textContaining('left'), findsNothing);
    });

    reviewTest('are offered once the normal queue is done', (tester) async {
      await seed(tester, ['猫', '犬']);
      await burn(tester, ['犬']);
      await study(tester);
      await key(tester, LogicalKeyboardKey.space);
      await key(tester, LogicalKeyboardKey.digit4);
      expect(find.text('Done for now'), findsOneWidget);

      await tester.tap(find.text('Review 1 burned card'));
      await settle(tester);
      expect(find.text('Burned · Vocab'), findsOneWidget);
      expect(find.text('犬'), findsOneWidget);
    });

    reviewTest('are not offered by a deck without any', (tester) async {
      await seed(tester, ['猫']);
      await openDecks(tester);
      await tester.tap(find.bySemanticsLabel('Actions for Vocab'));
      await settle(tester);
      expect(find.textContaining('burned'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await tester.tap(find.text('Vocab'));
      await settle(tester);
      await key(tester, LogicalKeyboardKey.space);
      await key(tester, LogicalKeyboardKey.digit4);
      expect(find.textContaining('burned'), findsNothing);
    });
  });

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

  reviewTest('a pulsing card stands in while the first card loads, and '
      'each next card is ready in turn', (tester) async {
    await seed(tester, ['猫', '犬', '鳥']);
    await tester.pumpApp(
      size: const Size(1280, 1000),
      database: db,
      preferences: MemoryDevicePreferences(),
    );
    await settle(tester);
    await tester.tap(find.text('Decks'));
    await settle(tester);
    await tester.tap(find.text('Vocab'));
    // One frame in: the screen is up, its first card still being read.
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(ReviewScreen),
        matching: find.byType(Skeleton),
      ),
      findsOneWidget,
    );
    expect(find.text('猫'), findsNothing);

    await settle(tester);
    for (final front in ['猫', '犬', '鳥']) {
      expect(find.text(front), findsOneWidget);
      await tester.tap(find.text('Show answer'));
      await settle(tester);
      await tester.tap(find.text('Easy'));
      await settle(tester);
    }
    expect(await reviews(tester), 3);
    expect(find.text('Done for now'), findsOneWidget);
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

  reviewTest('the card menu suspends with undo, and B burns', (tester) async {
    await seed(tester, ['猫', '犬']);
    await study(tester);
    Future<StudyCard> card(String front) async =>
        (await tester.runAsync(() async {
          final collection = (await repos.collections.collections()).single;
          final note = (await repos.notes.notes(collection.id))
              .firstWhere((n) => n.fields.values.first == front);
          return (await repos.cards.cardsOfNote(note.id)).single;
        }))!;
    expect(find.text('猫'), findsOneWidget);

    await tester.tap(find.byIcon(MemukiIcons.more));
    await settle(tester);
    expect(find.text('-'), findsOneWidget, reason: 'its key is shown');
    await tester.tap(find.text('Suspend card'));
    await settle(tester);
    expect(find.text('犬'), findsOneWidget);
    expect((await card('猫')).suspended, isTrue);
    expect(find.text('Suspended 1 card'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.text('猫'), findsOneWidget, reason: 'put back, shown again');
    expect((await card('猫')).suspended, isFalse);

    await key(tester, LogicalKeyboardKey.keyB);
    expect(find.text('犬'), findsOneWidget);
    final cat = (await card('猫')).id;
    final burned = await tester.runAsync(
      () => repos.cards.schedulingState(cat),
    );
    expect(burned!.state, StudyCardState.burned);
  });

  reviewTest('phones show no keys', (tester) async {
    onPhone();
    await seed(tester, ['猫']);
    await study(tester);
    expect(find.text('Show answer'), findsOneWidget);
    expect(find.textContaining('to grade'), findsNothing);
    expect(find.text('Space to reveal'), findsNothing);
  });

  reviewTest('keys chosen in the settings replace the defaults', (
    tester,
  ) async {
    await seed(tester, ['猫', '犬']);
    await study(
      tester,
      preferences: MemoryDevicePreferences({
        'shortcuts.review.primary': ':${LogicalKeyboardKey.keyJ.keyId}',
        'shortcuts.review.good': 'c:${LogicalKeyboardKey.keyG.keyId}',
        'shortcuts.review.undo': '',
      }),
    );
    expect(find.text('J to reveal · 1/2/Ctrl+G/4 to grade'), findsOneWidget);

    await key(tester, LogicalKeyboardKey.space);
    expect(find.text('answer'), findsNothing, reason: 'Space is unbound');
    await key(tester, LogicalKeyboardKey.keyJ);
    expect(find.text('answer'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(find.text('犬'), findsOneWidget);
    expect(await reviews(tester), 1);

    await key(tester, LogicalKeyboardKey.keyZ);
    expect(await reviews(tester), 1, reason: 'undo has no key');
  });

  group('audio', () {
    /// Seeds a card with [front] and [back] fields, under a preset that
    /// plays audio when [autoplay].
    Future<void> seedAudio(
      WidgetTester tester, {
      required String front,
      required String back,
      bool autoplay = true,
    }) => tester.runAsync(() async {
      final japanese = await repos.seedCollection();
      final type = japanese.noteType;
      await repos.noteTypes.updateNoteType(
        type.copyWith(
          templates: [
            type.templates.single.copyWith(
              source: '{front | {field Front}}\n{back | {field Back}}',
            ),
          ],
        ),
      );
      final (note, _) = await japanese.addNote(front);
      await repos.notes.updateNote(
        note.copyWith(
          fields: {type.fields.first.id: front, type.fields.last.id: back},
        ),
      );
      await repos.presets.updateSettings(
        japanese.preset.id,
        japanese.preset.version.copyWith(
          id: PresetVersionId.generate(),
          autoplayAudio: autoplay,
        ),
      );
    });

    reviewTest('plays the front, then the back, and again with R', (
      tester,
    ) async {
      final playback = _RecordedPlayback();
      await seedAudio(
        tester,
        front: '猫{audio neko.mp3}{audio neko2.mp3}',
        back: 'cat{audio cat.mp3}',
      );
      await study(
        tester,
        overrides: [audioPlaybackProvider.overrideWith(() => playback)],
      );
      expect(playback.played, [
        ['neko.mp3', 'neko2.mp3'],
      ]);

      await key(tester, LogicalKeyboardKey.space);
      expect(playback.played.last, ['cat.mp3']);
      await key(tester, LogicalKeyboardKey.keyR);
      expect(playback.played.last, ['cat.mp3']);

      await key(tester, LogicalKeyboardKey.digit3);
      expect(playback.stops, greaterThan(0), reason: 'none left to play');
    });

    reviewTest('plays nothing on its own when the preset says not to', (
      tester,
    ) async {
      final playback = _RecordedPlayback();
      await seedAudio(
        tester,
        front: '猫{audio neko.mp3}',
        back: 'cat',
        autoplay: false,
      );
      await study(
        tester,
        overrides: [audioPlaybackProvider.overrideWith(() => playback)],
      );
      await key(tester, LogicalKeyboardKey.space);
      expect(playback.played, isEmpty);

      await key(tester, LogicalKeyboardKey.keyR);
      expect(playback.played.single, [
        'neko.mp3',
      ], reason: 'the back has none, so R plays the front');
    });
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

    test('count study days when due at the start of one', () {
      final day = StudyDay(utcOffset: const Duration(hours: 9));
      // 20:00 local time, so 03:00 two study days on is only 31 hours away.
      final now = DateTime.utc(2026, 12, 10, 11);
      expect(formatDue(l10n, day.startAfter(now, 2), now, day), '2 days');
      // A step under a day keeps the time left, even past the day's start.
      expect(
        formatDue(l10n, now.add(const Duration(hours: 12)), now, day),
        '12 hr',
      );
      // Without study days, as in a session of burned cards.
      expect(formatDue(l10n, day.startAfter(now, 2), now, null), '1 day');
    });
  });
}

/// Records what it is asked to play instead of playing it.
class _RecordedPlayback extends AudioPlayback {
  final played = <List<String>>[];
  var stops = 0;

  @override
  Future<void> play(CollectionId collection, List<String> names) async =>
      played.add(names);

  @override
  Future<void> stop() async => stops++;
}

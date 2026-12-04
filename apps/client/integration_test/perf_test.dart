import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:memuki/app.dart';
import 'package:memuki/presentation/components/indicators.dart';
import 'package:memuki/presentation/components/text_input.dart';
import 'package:memuki/presentation/content/card_view.dart';
import 'package:memuki/presentation/home/home_screen.dart';
import 'package:memuki/presentation/routing/router.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/services/rebuild_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/providers.dart';
import 'package:path/path.dart' as p;

/// Measures the app against a reference collection made by
/// `tool/memuki.dart generate --tier heavy`. See docs/PERFORMANCE.md.
const _dbPath = String.fromEnvironment('MEMUKI_DB');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('performance baseline', (tester) async {
    if (_dbPath.isEmpty) fail('Pass --dart-define=MEMUKI_DB=<file>.');
    final results = <String, Object>{};

    // Cold start: open storage as main() does, until Home is usable. The
    // Flutter engine's own start is not included.
    final start = Stopwatch()..start();
    final file = File(_dbPath);
    final db = MemukiDatabase(
      // A background isolate, as driftDatabase opens the app's database.
      NativeDatabase.createInBackground(file),
      replayHistory: historyReplay(allSchedulers),
    );
    await db.ensureOpen();
    final media = await IoMediaStore.open(
      Directory(p.join(file.parent.path, 'media')),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          mediaStoreProvider.overrideWithValue(media),
          devicePreferencesProvider.overrideWithValue(
            MemoryDevicePreferences(),
          ),
        ],
        child: const MemukiApp(),
      ),
    );
    await _untilLoaded(tester, find.byType(HomeScreen));
    results['coldStartMs'] = start.elapsedMilliseconds;

    // Card to card: from grading a card until the next one is drawn.
    await tester.tap(find.text('Decks').first);
    await _untilLoaded(tester, find.text('Deck 0'));
    await tester.tap(find.text('Deck 0'));
    await _untilLoaded(tester, find.byType(CardView));
    // The next card is drawn when its question side shows; it may be the
    // same card again, as a learning card can come straight back.
    final showAnswer = find.text('Show answer');
    final transitions = <int>[];
    for (var i = 0; i < 50; i++) {
      await tester.tap(showAnswer);
      await _untilLoaded(
        tester,
        find.byType(CardView),
        until: () => showAnswer.evaluate().isEmpty,
      );
      final watch = Stopwatch()..start();
      await tester.tap(find.text('Good'));
      final next = await _untilLoaded(
        tester,
        find.byType(CardView),
        until: () =>
            find.byType(CardView).evaluate().isEmpty ||
            showAnswer.evaluate().isNotEmpty,
      );
      transitions.add(watch.elapsedMilliseconds);
      if (!next) break; // The session ran out of cards.
    }
    results['cardToCardMs'] = _stats(transitions);

    // Browse search: from the last keystroke until the results are drawn,
    // less the search box's typing delay.
    const BrowseRoute().go(tester.element(find.byType(Scaffold).last));
    await _untilLoaded(tester, find.byType(TextInput));
    // Integration tests type through the real text input unless the test
    // one is registered, and enterText needs the test one.
    tester.binding.testTextInput.register();
    final count = find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.liveRegion ?? false),
      ),
      matching: find.byType(Text),
    );
    String countText() => tester.widget<Text>(count.first).data ?? '';
    await _untilLoaded(tester, count, until: () => countText().isNotEmpty);
    final searches = <String, int>{};
    final counts = <String, String>{};
    // Each query's result count differs from the one before, which the wait
    // below relies on.
    for (final query in ['あ', 'かき', 'meaning 12', 'example', 'zzz']) {
      final watch = Stopwatch()..start();
      await tester.enterText(find.byType(TextInput).first, query);
      // The count clears while the new search loads, then shows its result;
      // a fast search may change it within one frame.
      final before = countText();
      var cleared = false;
      final drawn = await _untilLoaded(
        tester,
        count,
        timeout: const Duration(seconds: 15),
        failOnTimeout: false,
        until: () {
          final text = countText();
          if (text.isEmpty) cleared = true;
          return text.isNotEmpty && (cleared || text != before);
        },
      );
      searches[query] = drawn
          ? watch.elapsedMilliseconds - _typingDelay.inMilliseconds
          : -1;
      counts[query] =
          '${count.evaluate().length} counts: "$before" -> "${countText()}"';
    }
    results['browseSearchMs'] = searches;
    results['browseCounts'] = counts;

    // Stats: from opening the page until its numbers are drawn.
    final stats = Stopwatch()..start();
    const StatsRoute().go(tester.element(find.byType(Scaffold).last));
    // Shown only once the statistics have loaded.
    await _untilLoaded(tester, find.text('Reviewed today'));
    results['statsOpenMs'] = stats.elapsedMilliseconds;

    results['maxRssMb'] = ProcessInfo.maxRss ~/ (1 << 20);
    results['currentRssMb'] = ProcessInfo.currentRss ~/ (1 << 20);
    binding.reportData = results;
    // ignore: avoid_print
    print('PERF $results');

    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}

const _typingDelay = Duration(milliseconds: 300);

/// Pumps frames until [finder] finds something, [until] holds (if given),
/// and nothing is loading. Returns false if [finder] then finds nothing.
Future<bool> _untilLoaded(
  WidgetTester tester,
  Finder finder, {
  bool Function()? until,
  Duration timeout = const Duration(seconds: 60),
  bool failOnTimeout = true,
}) async {
  final watch = Stopwatch()..start();
  while (watch.elapsed < timeout) {
    await tester.pump(const Duration(milliseconds: 1));
    final loading =
        find
            .byWidgetPredicate((w) => w is Skeleton && w.pulsing)
            .evaluate()
            .isNotEmpty ||
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (until != null) {
      if (until() && !loading) return finder.evaluate().isNotEmpty;
    } else if (finder.evaluate().isNotEmpty && !loading) {
      return true;
    }
  }
  if (!failOnTimeout) return false;
  fail('Timed out waiting for $finder');
}

Map<String, int> _stats(List<int> ms) {
  final sorted = [...ms]..sort();
  int at(double q) => sorted[((sorted.length - 1) * q).round()];
  return {
    'count': sorted.length,
    'median': at(0.5),
    'p95': at(0.95),
    'max': sorted.last,
  };
}

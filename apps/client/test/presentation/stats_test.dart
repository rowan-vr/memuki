import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/services/review_service.dart';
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> seed(WidgetTester tester) => tester.runAsync(() async {
    final seeded = await repos.seedCollection();
    final reviews = ReviewService(
      db: repos.db,
      collections: repos.collections,
      presets: repos.presets,
      cards: repos.cards,
      notes: repos.notes,
      tags: repos.tags,
      reviews: repos.reviews,
      schedulers: allSchedulers,
    );
    for (final (i, front) in ['猫', '犬', '鳥'].indexed) {
      final (_, card) = await seeded.addNote(front);
      if (i < 2) await reviews.review(card.id, Grade.values[i + 1]);
    }
  });

  for (final size in [const Size(1280, 1400), const Size(400, 1600)]) {
    testWidgets('the Stats tab shows today, cards, and activity at $size', (
      tester,
    ) async {
      await seed(tester);
      try {
        await tester.pumpApp(
          size: size,
          database: db,
          preferences: MemoryDevicePreferences(),
        );
        await settle(tester);
        await tester.tap(find.text('Stats').first);
        await settle(tester);
        expect(find.text('Statistics'), findsWidgets);
        expect(find.text('Reviewed today'), findsOneWidget);
        expect(find.text('2'), findsWidgets);
        expect(find.text('Daily activity'), findsOneWidget);
        await tester.tap(find.text('All time'));
        await settle(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      }
    });
  }
}

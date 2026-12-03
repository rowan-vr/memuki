import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/storage/database.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

/// The main screens at twice the text size, on a desktop window: a layout
/// that overflows fails the test.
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

  const routes = [
    '/',
    '/decks',
    '/browse',
    '/browse/advanced',
    '/stats',
    '/settings',
    '/settings/appearance',
    '/settings/presets',
    '/notes/new',
  ];

  for (final route in routes) {
    testWidgets('$route fits at twice the text size', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      try {
        await tester.runAsync(() async {
          final japanese = await repos.seedCollection();
          final grammar = await japanese.addDeck('Grammar');
          await japanese.addNote('猫');
          await japanese.addNote('文法', deckId: grammar.id);
        });
        await tester.pumpApp(database: db);
        GoRouter.of(tester.element(find.byType(Screen).first)).go(route);
        await settle(tester);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      }
    });
  }
}

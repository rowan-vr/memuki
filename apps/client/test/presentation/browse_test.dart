import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:memuki/presentation/browse/browse_screen.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/presentation/components/text_input.dart';
import 'package:memuki/presentation/content/field_editor.dart';
import 'package:memuki/presentation/notes/note_editor_screen.dart';
import 'package:memuki/storage/database.dart';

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

  /// Seeds notes 猫 and 犬 and opens the browser in a window of [size].
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    await tester.runAsync(() async {
      final japanese = await repos.seedCollection();
      await japanese.addNote('猫');
      await japanese.addNote('犬');
    });
    await tester.pumpApp(size: size, database: db);
    GoRouter.of(tester.element(find.byType(Screen).first)).go('/browse');
    await settle(tester);
  }

  void browseTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      });

  Finder inList(String text) =>
      find.descendant(of: find.byType(ListView), matching: find.text(text));

  browseTest('lists notes and narrows them by search', (tester) async {
    await pump(tester);
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsOneWidget);
    expect(find.text('2 results'), findsOneWidget);

    await tester.enterText(find.byType(TextInput), '猫');
    await settle(tester);
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsNothing);

    await tester.enterText(find.byType(TextInput), 'nothing like it');
    await settle(tester);
    expect(
      find.text('Nothing matches. Try other words or filters.'),
      findsOneWidget,
    );
  });

  browseTest('shows cards with their template, deck, and state', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Cards'));
    await settle(tester);
    expect(find.text('Card 1 · Vocab · New'), findsNWidgets(2));
  });

  browseTest('edits the selected note beside the list on wide windows', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Select a note to edit it.'), findsOneWidget);
    await tester.tap(inList('猫'));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byType(BrowseScreen), findsOneWidget);
  });

  browseTest('asks before switching away from unsaved edits', (tester) async {
    await pump(tester);
    await tester.tap(inList('猫'));
    await settle(tester);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(FieldEditor).first,
            matching: find.byType(EditableText),
          )
          .first,
      '猫です',
    );
    await settle(tester);

    await tester.tap(inList('犬'));
    await settle(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('猫です'), findsOneWidget);
  });

  browseTest('opens the note as its own page on narrow windows', (
    tester,
  ) async {
    await pump(tester, size: const Size(500, 900));
    await tester.tap(inList('猫'));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(NoteEditorScreen)))
          .state
          .matchedLocation,
      startsWith('/browse/notes/'),
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/presentation/content/card_view.dart';
import 'package:memuki/presentation/content/field_editor.dart';
import 'package:memuki/presentation/home/home_screen.dart';
import 'package:memuki/presentation/note_types/note_types_screen.dart';
import 'package:memuki/presentation/notes/note_editor_screen.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Repositories repos;
  late MemoryDevicePreferences prefs;
  late Collection collection;
  late FieldDefinition word;
  late FieldDefinition meaning;
  late NoteType words;

  setUp(() {
    db = openTestDatabase();
    repos = Repositories(db);
    prefs = MemoryDevicePreferences();
    collection = Collection(id: CollectionId.generate(), name: 'My collection');
    word = FieldDefinition(
      id: FieldDefinitionId.generate(),
      name: 'Word',
      isRequired: true,
      language: 'ja',
    );
    meaning = FieldDefinition(
      id: FieldDefinitionId.generate(),
      name: 'Meaning',
      allowedMarks: const {'sub'},
    );
    words = NoteType(
      id: NoteTypeId.generate(),
      collectionId: collection.id,
      name: 'Words',
      fields: [word, meaning],
      templates: [
        StudyCardTemplate(
          id: StudyCardTemplateId.generate(),
          name: 'Recognition',
          source: '{front | {field Word}}\n{back | {field Meaning}}',
        ),
        StudyCardTemplate(
          id: StudyCardTemplateId.generate(),
          name: 'Recall',
          source: '{front | {field Meaning}}\n{back | {field Word}}',
        ),
      ],
      duplicateCheck: word.id,
    );
  });

  Future<void> seed(WidgetTester tester, {bool withType = true}) =>
      tester.runAsync(() async {
        await repos.collections.createCollection(collection);
        if (withType) await repos.noteTypes.createNoteType(words);
      });

  Future<void> pump(
    WidgetTester tester, {
    String? at,
    Size size = const Size(1280, 2400),
  }) async {
    await tester.pumpApp(size: size, database: db, preferences: prefs);
    if (at != null) {
      GoRouter.of(tester.element(find.byType(Screen).first)).go(at);
      await tester.pumpAndSettle();
    }
  }

  /// Settles, letting the database answer in between: a write started
  /// from the app goes on in real time, then its continuation in the test's.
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
  void editorTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      });

  Finder editorOf(int index) => find.descendant(
    of: find.byType(FieldEditor).at(index),
    matching: find.byType(EditableText),
  );

  Future<void> type(WidgetTester tester, int field, String text) async {
    await tester.enterText(editorOf(field).first, text);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<List<Note>> notes(WidgetTester tester) async =>
      (await tester.runAsync(() => repos.notes.notes(collection.id)))!;

  editorTest('without note types it points to them', (tester) async {
    await seed(tester, withType: false);
    await pump(tester, at: '/notes/new');
    expect(find.textContaining('Make one first'), findsOneWidget);
    await tap(tester, find.text('Note types'));
    expect(find.byType(NoteTypesScreen), findsOneWidget);
  });

  editorTest('home adds a note, then lists it to edit', (tester) async {
    await seed(tester);
    await pump(tester);
    await tap(tester, find.text('Add note'));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.text('Words'), findsWidgets);
    expect(find.text('Default'), findsOneWidget, reason: 'a deck is made');
    expect(find.textContaining('makes no cards'), findsOneWidget);

    await type(tester, 0, '猫');
    await type(tester, 1, 'cat');
    expect(find.byType(CardView), findsOneWidget);
    await tap(tester, find.text('Recall'));
    await tap(tester, find.text('Back').last);

    await tap(tester, find.text('Add'));
    expect(find.text('Added.'), findsOneWidget);
    final [added] = await notes(tester);
    expect(added.fields, {word.id: '猫', meaning.id: 'cat'});
    expect(added.source?.kind, SourceKind.manual);
    final cards = await tester.runAsync(
      () => repos.cards.cardsOfNote(added.id),
    );
    expect(cards, hasLength(2));
    final decks = await tester.runAsync(
      () => repos.collections.decks(collection.id),
    );
    expect(cards!.first.deckId, decks!.single.id);
    expect(prefs.getString(lastNoteTypeKey), words.id.value);
    expect(prefs.getString(lastDeckKey), decks.single.id.value);

    await tap(tester, find.byIcon(MemukiIcons.back));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Recent notes'), findsOneWidget);
    await tap(tester, find.text('猫'));
    expect(find.text('Edit note'), findsOneWidget);
    expect(find.text('Default'), findsNothing, reason: 'no deck to pick');

    await type(tester, 1, 'kitty');
    await tap(tester, find.text('Save'));
    expect((await notes(tester)).single.fields[meaning.id], 'kitty');
  });

  editorTest('a required field must be filled, and duplicates warn', (
    tester,
  ) async {
    await seed(tester);
    await tester.runAsync(
      () => repos.notes.createNote(
        Note(
          id: NoteId.generate(),
          collectionId: collection.id,
          noteTypeId: words.id,
          fields: {word.id: '猫'},
        ),
      ),
    );
    await pump(tester, at: '/notes/new');

    await type(tester, 1, 'cat');
    expect(find.text('Word must be filled.'), findsOneWidget);
    await tap(tester, find.text('Add'));
    expect(await notes(tester), hasLength(1), reason: 'Add waits');

    await type(tester, 0, '猫');
    await settle(tester);
    expect(find.text('Another note has this Word.'), findsOneWidget);
    await tap(tester, find.text('Add'));
    expect(await notes(tester), hasLength(2), reason: 'a duplicate only warns');
  });

  editorTest('marks a field does not allow are flagged', (tester) async {
    await seed(tester);
    final note = Note(
      id: NoteId.generate(),
      collectionId: collection.id,
      noteTypeId: words.id,
      fields: {word.id: '猫', meaning.id: '{em | cat}'},
    );
    await tester.runAsync(() => repos.notes.createNote(note));
    await pump(tester, at: '/notes/${note.id.value}');
    expect(
      find.text('Meaning has marks it does not allow: em'),
      findsOneWidget,
    );
  });

  editorTest('picking another note type keeps fields of the same name', (
    tester,
  ) async {
    final other = NoteType(
      id: NoteTypeId.generate(),
      collectionId: collection.id,
      name: 'Basic',
      fields: [
        FieldDefinition(id: FieldDefinitionId.generate(), name: 'Word'),
        FieldDefinition(id: FieldDefinitionId.generate(), name: 'Notes'),
      ],
      templates: [
        StudyCardTemplate(
          id: StudyCardTemplateId.generate(),
          name: 'Card 1',
          source: '{front | {field Word}}\n{back | {field Notes}}',
        ),
      ],
    );
    await seed(tester);
    await tester.runAsync(() => repos.noteTypes.createNoteType(other));
    await prefs.setString(lastNoteTypeKey, words.id.value);
    await pump(tester, at: '/notes/new');
    await type(tester, 0, '猫');
    await type(tester, 1, 'cat');

    await tap(tester, find.text('Words').first);
    await tap(tester, find.text('Basic').last);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('猫'), findsWidgets);
    expect(find.text('cat'), findsNothing);
  });

  editorTest('a note is deleted, back home', (tester) async {
    await seed(tester);
    final note = Note(
      id: NoteId.generate(),
      collectionId: collection.id,
      noteTypeId: words.id,
      fields: {word.id: '猫'},
    );
    await tester.runAsync(() => repos.notes.createNote(note));
    await pump(tester, at: '/notes/${note.id.value}');
    await tap(tester, find.bySemanticsLabel('Delete note'));
    await tap(tester, find.text('Delete'));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(await notes(tester), isEmpty);
  });

  editorTest('leaving with changes asks to discard them', (tester) async {
    await seed(tester);
    await pump(tester);
    await tap(tester, find.text('Add note'));
    await type(tester, 0, '猫');
    await tap(tester, find.byIcon(MemukiIcons.back));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    await tap(tester, find.byIcon(MemukiIcons.back));
    await tap(tester, find.text('Discard'));
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  editorTest('only the field being edited shows its tools', (tester) async {
    await seed(tester);
    await pump(tester, at: '/notes/new');
    expect(find.byTooltip('Undo'), findsNothing);
    await tester.tap(editorOf(1).first);
    await settle(tester);
    expect(find.byTooltip('Undo'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FieldEditor).at(1),
        matching: find.byTooltip('Undo'),
      ),
      findsOneWidget,
    );
  });

  editorTest('a narrow screen shows the cards below the fields', (
    tester,
  ) async {
    await seed(tester);
    await pump(tester, at: '/notes/new', size: const Size(600, 2400));
    expect(
      tester.getTopLeft(find.text('Cards')).dy,
      greaterThan(tester.getBottomLeft(find.byType(FieldEditor).last).dy),
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/study_card.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/presentation/components/navigation.dart';
import 'package:memuki/services/providers.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';

import '../helpers/phone.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Repositories repos;
  late MemoryDevicePreferences prefs;
  late Collection collection;

  setUp(() {
    db = openTestDatabase();
    repos = Repositories(db);
    prefs = MemoryDevicePreferences();
    collection = Collection(id: CollectionId.generate(), name: 'Japanese');
  });

  Deck deck(String name, {DeckId? parent}) => Deck(
    id: DeckId.generate(),
    collectionId: collection.id,
    parentId: parent,
    name: name,
  );

  Future<void> seed(WidgetTester tester, List<Deck> decks) =>
      tester.runAsync(() async {
        await repos.collections.createCollection(collection);
        for (final d in decks) {
          await repos.collections.createDeck(d);
        }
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

  /// A test on the Decks tab that ends by taking the app down, so the
  /// database's streams close before the test does.
  void decksTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpApp(
      size: const Size(1280, 1200),
      database: db,
      preferences: prefs,
    );
    await settle(tester);
    await tester.tap(find.text('Decks'));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> name(WidgetTester tester, String text, String confirm) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pump();
    await tap(tester, find.text(confirm).last);
  }

  Future<void> deckAction(
    WidgetTester tester,
    String deck,
    String action,
  ) async {
    await tap(tester, find.bySemanticsLabel('Actions for $deck'));
    await tap(
      tester,
      find.descendant(of: find.byType(Menu), matching: find.text(action)).last,
    );
  }

  Future<List<Deck>> decks(WidgetTester tester) async =>
      (await tester.runAsync(() => repos.collections.decks(collection.id)))!;

  decksTest('an empty collection adds a deck', (tester) async {
    await seed(tester, []);
    await pump(tester);
    expect(find.textContaining('No decks yet'), findsOneWidget);
    await tap(tester, find.text('Add deck'));
    await name(tester, 'Vocab', 'Create');
    expect(find.text('Vocab'), findsOneWidget);
    expect((await decks(tester)).single.name, 'Vocab');
  });

  decksTest('decks show as a tree with today\'s counts, and collapse', (
    tester,
  ) async {
    final parent = deck('Japanese');
    final child = deck('Kanji', parent: parent.id);
    await seed(tester, [parent, child]);
    await tester.runAsync(() async {
      final field = FieldDefinition(
        id: FieldDefinitionId.generate(),
        name: 'Front',
      );
      final type = NoteType(
        id: NoteTypeId.generate(),
        collectionId: collection.id,
        name: 'Basic',
        fields: [field],
        templates: [
          StudyCardTemplate(
            id: StudyCardTemplateId.generate(),
            name: 'Card 1',
            source: '{front | {field Front}}',
          ),
        ],
      );
      await repos.noteTypes.createNoteType(type);
      final note = Note(
        id: NoteId.generate(),
        collectionId: collection.id,
        noteTypeId: type.id,
        fields: {field.id: '猫'},
      );
      await repos.notes.createNote(note);
      await repos.cards.createCard(
        StudyCard(
          noteId: note.id,
          templateId: type.templates.single.id,
          deckId: child.id,
        ),
      );
    });
    await pump(tester);
    expect(
      find.text('1'),
      findsNWidgets(2),
      reason: 'a parent counts its subdecks',
    );
    expect(
      find.bySemanticsLabel(RegExp('1 new, 0 learning, 0 to review')),
      findsWidgets,
    );
    expect(
      tester.getTopLeft(find.text('Kanji')).dx,
      greaterThan(tester.getTopLeft(find.text('Japanese').last).dx),
    );

    await tap(tester, find.bySemanticsLabel('Hide subdecks of Japanese'));
    expect(find.text('Kanji'), findsNothing);
    await tap(tester, find.bySemanticsLabel('Show subdecks of Japanese'));
    expect(find.text('Kanji'), findsOneWidget);

    await deckAction(tester, 'Japanese', 'Delete');
    expect(find.text('Delete “Japanese”?'), findsOneWidget);
    expect(find.textContaining('Its 1 card is removed.'), findsOneWidget);
    expect(find.textContaining('So is its subdeck.'), findsOneWidget);
    await tap(tester, find.text('Delete').last);
    expect(await decks(tester), isEmpty);
  });

  decksTest('a deck gets a subdeck, a new name, and a new place', (
    tester,
  ) async {
    final vocab = deck('Vocab');
    final grammar = deck('Grammar');
    await seed(tester, [vocab, grammar]);
    await pump(tester);

    await deckAction(tester, 'Vocab', 'Add subdeck');
    await name(tester, 'Verbs', 'Create');
    final verbs = (await decks(tester)).firstWhere((d) => d.name == 'Verbs');
    expect(verbs.parentId, vocab.id);

    await deckAction(tester, 'Verbs', 'Rename');
    await name(tester, 'Doing words', 'Save');
    expect(find.text('Doing words'), findsOneWidget);

    await deckAction(tester, 'Doing words', 'Move');
    expect(find.text('Move “Doing words” to'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('Vocab')),
      findsNothing,
      reason: 'already there',
    );
    await tap(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('Grammar')),
    );
    expect(
      (await decks(tester)).firstWhere((d) => d.id == verbs.id).parentId,
      grammar.id,
    );

    await deckAction(tester, 'Doing words', 'Move');
    await tap(tester, find.text('Top level'));
    expect(
      (await decks(tester)).firstWhere((d) => d.id == verbs.id).parentId,
      isNull,
    );
  });

  decksTest('collections are made, picked, renamed, and deleted', (
    tester,
  ) async {
    await seed(tester, [deck('Vocab')]);
    await pump(tester);
    final actions = find.bySemanticsLabel('Collection actions');

    await tap(tester, actions);
    await tap(tester, find.text('Delete collection'));
    expect(find.textContaining('Delete “'), findsNothing, reason: 'the last');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    await tap(tester, actions);
    await tap(tester, find.text('New collection'));
    await name(tester, 'Korean', 'Create');
    expect(find.text('Korean'), findsOneWidget);
    expect(find.text('Vocab'), findsNothing);
    final korean = (await tester.runAsync(
      () => repos.collections.collections(),
    ))!.firstWhere((c) => c.name == 'Korean');
    expect(prefs.getString(activeCollectionKey), korean.id.value);

    await tap(tester, actions);
    await tap(tester, find.text('Rename collection'));
    await name(tester, 'Hangul', 'Save');
    expect(find.text('Hangul'), findsOneWidget);

    await tap(tester, find.text('Hangul'));
    await tap(tester, find.text('Japanese').last);
    expect(find.text('Vocab'), findsOneWidget);

    await tap(tester, actions);
    await tap(tester, find.text('Delete collection'));
    await tap(tester, find.text('Delete').last);
    expect(find.text('Hangul'), findsOneWidget);
    expect(prefs.getString(activeCollectionKey), korean.id.value);
  });

  decksTest('a deck opens the browser filtered to it, and again after '
      'clearing the filter', (tester) async {
    await seed(tester, [deck('Vocab'), deck('Grammar')]);
    await pump(tester);

    await deckAction(tester, 'Vocab', 'Browse');
    expect(find.bySemanticsLabel(RegExp('^Deck: Vocab')), findsOneWidget);
    expect(find.text('All decks'), findsNothing);

    await tap(tester, find.bySemanticsLabel(RegExp('^Deck: Vocab')));
    await tap(
      tester,
      find.descendant(of: find.byType(Menu), matching: find.text('All decks')),
    );
    expect(find.bySemanticsLabel(RegExp('^Deck: All decks')), findsOneWidget);
    await tap(
      tester,
      find.descendant(of: find.byType(NavRail), matching: find.text('Decks')),
    );
    await deckAction(tester, 'Vocab', 'Browse');
    expect(find.bySemanticsLabel(RegExp('^Deck: Vocab')), findsOneWidget);
  });

  decksTest(
    'on a phone, the menu button and a long press open native actions',
    (tester) async {
      onPhone();
      // The platform's menu and alert: this one renames to "Words".
      final native = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('memuki/dialogs'),
        (call) async {
          native.add(call);
          return call.method == 'alert' ? {'action': 1, 'text': 'Words'} : null;
        },
      );
      await seed(tester, [deck('Vocab')]);
      await tester.pumpApp(
        size: const Size(400, 800),
        database: db,
        preferences: prefs,
      );
      await settle(tester);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'memuki/tabs',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('select', 1),
        ),
        (_) {},
      );
      await settle(tester);

      await tester.longPress(find.text('Vocab'));
      await settle(tester);
      await tap(tester, find.bySemanticsLabel('Actions for Vocab'));
      final menus = native.where((c) => c.method == 'menu').toList();
      expect(menus, hasLength(2));
      // No Flutter menu.
      expect(find.text('Rename'), findsNothing);

      final menu = (menus.last.arguments as Map).cast<String, Object?>();
      final rename = (menu['items']! as List)
          .cast<Map<Object?, Object?>>()
          .firstWhere((e) => e['label'] == 'Rename');
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'memuki/dialogs',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('picked', [menu['token'], rename['id']]),
        ),
        (_) {},
      );
      await settle(tester);
      expect(native.last.method, 'alert');
      expect((await decks(tester)).single.name, 'Words');
    },
  );
}

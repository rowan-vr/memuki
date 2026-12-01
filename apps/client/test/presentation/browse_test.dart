import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/study_card.dart';
import 'package:memuki/presentation/browse/browse_note_list.dart';
import 'package:memuki/presentation/browse/browse_screen.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/presentation/components/pressable.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/presentation/components/segmented_choice.dart';
import 'package:memuki/presentation/components/text_input.dart';
import 'package:memuki/presentation/content/field_editor.dart';
import 'package:memuki/presentation/notes/note_editor_screen.dart';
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

  /// Seeds notes 猫 and 犬, and 文法 in deck Grammar tagged verbs › godan, and opens the browser in a window of [size].
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    DevicePreferences? preferences,
  }) async {
    await tester.runAsync(() async {
      final japanese = await repos.seedCollection();
      await japanese.addNote('猫');
      await japanese.addNote('犬');
      final grammar = await japanese.addDeck('Grammar');
      final (grammarNote, _) = await japanese.addNote('文法', deckId: grammar.id);
      final verbs = await japanese.addTag('verbs');
      final godan = await japanese.addTag('godan', parentId: verbs.id);
      await repos.notes.addTag(grammarNote.id, godan.id);
    });
    await tester.pumpApp(
      size: size,
      database: db,
      // Most tests are of the Advanced view; Basic ones pass their own.
      preferences:
          preferences ?? MemoryDevicePreferences({browseModeKey: 'advanced'}),
    );
    GoRouter.of(tester.element(find.byType(Screen).first)).go('/browse');
    await settle(tester);
  }

  void browseTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      });

  /// Types [text] into the search box and waits out the typing delay.
  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextInput), text);
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
  }

  /// Picks the Basic or Advanced view, from the switch or, where the
  /// toolbar is narrow, its menu.
  Future<void> view(WidgetTester tester, String label) async {
    final menu = find.bySemanticsLabel(RegExp('^View: '));
    if (menu.evaluate().isNotEmpty) {
      await tester.tap(menu);
      await settle(tester);
      // The open menu's entry; the editor may show a note type of that name.
      await tester.tap(
        find.descendant(of: find.byType(Menu), matching: find.text(label)).last,
      );
    } else {
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedChoice<bool>).last,
          matching: find.text(label),
        ),
      );
    }
    await settle(tester);
  }

  Finder inList(String text) =>
      find.descendant(of: find.byType(ListView), matching: find.text(text));

  browseTest('lists notes and narrows them by search', (tester) async {
    await pump(tester);
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsOneWidget);
    expect(find.text('3 notes'), findsOneWidget);

    await search(tester, '猫');
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsNothing);

    await search(tester, 'nothing like it');
    expect(
      find.text('Nothing matches. Try other words or filters.'),
      findsOneWidget,
    );
  });

  browseTest('shows cards with their template, deck, and state', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Cards').first);
    await settle(tester);
    expect(find.text('Card 1'), findsNWidgets(3));
    expect(inList('Grammar'), findsNWidgets(2));
  });

  browseTest('edits the selected note beside the list on wide windows', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(NoteEditorScreen), findsNothing);
    await tester.tap(inList('猫'));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byType(BrowseScreen), findsOneWidget);
  });

  browseTest('filters from the sidebar through the chips', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Grammar'));
    await settle(tester);
    expect(inList('文法'), findsOneWidget);
    expect(inList('猫'), findsNothing);
    // The deck chip shows the filter the sidebar set.
    expect(find.text('All decks'), findsNothing);
    expect(find.text('Grammar'), findsNWidgets(2));

    await tester.tap(find.text('Whole collection'));
    await settle(tester);
    expect(inList('猫'), findsOneWidget);
    expect(find.text('All decks'), findsOneWidget);
  });

  browseTest('opens over the whole window from the navigation', (tester) async {
    await tester.pumpApp(database: db);
    await tester.tap(find.text('Browse'));
    await settle(tester);
    expect(find.byType(BrowseScreen), findsOneWidget);
    await tester.tap(find.byIcon(MemukiIcons.back));
    await settle(tester);
    expect(find.byType(BrowseScreen), findsNothing);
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

  browseTest('closing the editor beside the table deselects the note', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(inList('猫'));
    await settle(tester);
    await tester.tap(find.byIcon(MemukiIcons.close));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsNothing);
    expect(find.byType(BrowseScreen), findsOneWidget);
  });

  browseTest('a sub-level tag shows just its name in the chip', (tester) async {
    await pump(tester);
    await tester.tap(find.text('godan'));
    await settle(tester);
    // The sidebar and the chip.
    expect(find.text('godan'), findsNWidgets(2));
    expect(inList('文法'), findsOneWidget);
    expect(inList('猫'), findsNothing);
  });

  browseTest('moves through rows with the arrow keys and closes with '
      'Escape', (tester) async {
    await pump(tester);
    NoteEditorScreen editor() =>
        tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    final first = editor().id;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(editor().id, isNot(first));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settle(tester);
    expect(editor().id, first);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsNothing);
  });

  browseTest('clears the search, and offers to clear filters when nothing '
      'matches', (tester) async {
    await pump(tester);
    await search(tester, 'nothing like it');
    await tester.tap(find.text('Clear search and filters'));
    await settle(tester);
    expect(inList('猫'), findsOneWidget);

    await search(tester, '猫');
    expect(inList('犬'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Clear search'));
    await settle(tester);
    expect(inList('犬'), findsOneWidget);
  });

  browseTest('selects one card in card rows, not all cards of its note', (
    tester,
  ) async {
    await pump(tester);
    await tester.runAsync(() async {
      final collection = (await repos.collections.collections()).single;
      final noteType = (await repos.noteTypes.noteTypes(collection.id)).single;
      final deck = (await repos.collections.decks(collection.id)).first;
      final second = StudyCardTemplate(
        id: StudyCardTemplateId.generate(),
        name: 'Card 2',
      );
      await repos.noteTypes.updateNoteType(
        noteType.copyWith(templates: [...noteType.templates, second]),
      );
      final note = (await repos.notes.notes(collection.id)).first;
      await repos.cards.createCard(
        StudyCard(noteId: note.id, templateId: second.id, deckId: deck.id),
      );
    });
    await tester.tap(find.text('Cards').first);
    await settle(tester);
    expect(find.text('Card 2'), findsOneWidget);

    await tester.tap(find.text('Card 2'));
    await settle(tester);
    final selectedRows = find.descendant(
      of: find.ancestor(
        of: find.text('Card 2'),
        matching: find.byType(ListView),
      ),
      matching: find.byWidgetPredicate(
        (w) => w is Pressable && w.selected == true,
      ),
    );
    expect(selectedRows, findsOneWidget);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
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

  browseTest('selects several rows with Ctrl and Shift', (tester) async {
    await pump(tester);
    await tester.tap(inList('猫'));
    await settle(tester);
    expect(find.byType(NoteEditorScreen), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(inList('犬'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.text('2 notes selected'), findsOneWidget);
    expect(find.byType(NoteEditorScreen), findsNothing);

    await tester.tap(inList('文法'));
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(inList('猫'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await settle(tester);
    expect(find.text('3 notes selected'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.textContaining('selected'), findsNothing);
  });

  browseTest('sorts by a column, then the other way, then newest first', (
    tester,
  ) async {
    await pump(tester);
    double top(String text) => tester.getTopLeft(inList(text)).dy;
    await tester.tap(find.text('Sort field'));
    await settle(tester);
    expect(top('文法') < top('猫'), isTrue);
    await tester.tap(find.text('Sort field'));
    await settle(tester);
    expect(top('猫') < top('文法'), isTrue);
  });

  browseTest('clears every filter at once', (tester) async {
    await pump(tester);
    expect(find.text('Clear'), findsNothing);
    await tester.tap(find.text('Grammar').first);
    await settle(tester);
    await search(tester, '文');
    await tester.tap(find.text('Clear'));
    await settle(tester);
    expect(find.text('3 notes'), findsOneWidget);
    expect(find.text('Clear'), findsNothing);
  });

  browseTest('keeps the sidebar width, hidden columns, and sort', (
    tester,
  ) async {
    final preferences = MemoryDevicePreferences({
      browseModeKey: 'advanced',
      browseLayoutKey:
          '{"sidebar": 300, "hidden": {"notes": ["noteType"]},'
          ' "sort": {"notes": {"column": "sortField", "ascending": false}}}',
    });
    await pump(tester, preferences: preferences);
    expect(find.text('Note type'), findsNothing);
    double top(String text) => tester.getTopLeft(inList(text)).dy;
    expect(top('猫') < top('文法'), isTrue);

    final handle = find.bySemanticsLabel('Resize sidebar');
    await tester.drag(handle, const Offset(40, 0));
    await settle(tester);
    expect(preferences.getString(browseLayoutKey), contains('"sidebar":340'));

    await tester.tap(find.bySemanticsLabel('Columns'));
    await settle(tester);
    await tester.tap(find.text('Note type').last);
    await settle(tester);
    expect(find.text('Note type'), findsWidgets);
    expect(preferences.getString(browseLayoutKey), contains('"notes":[]'));
  });

  browseTest('shows the fields of the selected note type as columns', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Back'), findsNothing);
    await tester.tap(find.text('Basic').first);
    await settle(tester);
    expect(find.text('Back'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Columns'));
    await settle(tester);
    // The menu sits above the table, so its entry comes before the header.
    await tester.tap(find.text('Back').first);
    await settle(tester);
    expect(find.text('Back'), findsNothing);
  });

  browseTest('collapses sidebar sections and remembers them', (tester) async {
    final preferences = MemoryDevicePreferences({browseModeKey: 'advanced'});
    await pump(tester, preferences: preferences);
    expect(find.text('godan'), findsWidgets);
    await tester.tap(find.text('Tags'));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(ListView).first,
        matching: find.text('godan'),
      ),
      findsNothing,
    );
    expect(preferences.getString(browseLayoutKey), contains('"tags"'));
  });

  group('Basic view', () {
    Future<MemoryDevicePreferences> basic(WidgetTester tester) async {
      final preferences = MemoryDevicePreferences();
      await pump(tester, preferences: preferences);
      return preferences;
    }

    browseTest('is the default, with notes and no advanced controls', (
      tester,
    ) async {
      await basic(tester);
      expect(inList('猫'), findsOneWidget);
      expect(find.text('3 notes'), findsOneWidget);
      expect(find.text('All notes'), findsOneWidget);
      expect(find.text('Cards'), findsNothing);
      expect(find.text('Card states'), findsNothing);
      expect(find.text('Note types'), findsNothing);
      expect(find.bySemanticsLabel('Columns'), findsNothing);
      // The deck of 文法 is named beside it.
      expect(
        find.descendant(
          of: find.byType(BrowseNoteList),
          matching: find.text('Grammar'),
        ),
        findsOneWidget,
      );
    });

    browseTest('sorts from the sort menu, and remembers it', (tester) async {
      final preferences = await basic(tester);
      double top(String text) => tester.getTopLeft(inList(text)).dy;
      expect(top('文法') < top('猫'), isTrue);
      await tester.tap(find.text('Newest first'));
      await settle(tester);
      await tester.tap(find.text('Oldest first').last);
      await settle(tester);
      expect(top('猫') < top('文法'), isTrue);
      expect(preferences.getString(browseBasicSortKey), 'oldest');
    });

    browseTest('switches to Advanced and back, keeping the selection and '
        'remembering the view', (tester) async {
      final preferences = await basic(tester);
      await tester.tap(inList('猫'));
      await settle(tester);
      expect(find.byType(NoteEditorScreen), findsOneWidget);

      await view(tester, 'Advanced');
      expect(preferences.getString(browseModeKey), 'advanced');
      expect(find.text('Cards'), findsWidgets);
      expect(find.byType(NoteEditorScreen), findsOneWidget);

      // A card selected in Advanced becomes its note in Basic.
      await tester.tap(find.text('Cards').first);
      await settle(tester);
      await tester.tap(inList('犬'));
      await settle(tester);
      await view(tester, 'Basic');
      expect(preferences.getString(browseModeKey), 'basic');
      expect(find.text('3 notes'), findsOneWidget);
      final editor = tester.widget<NoteEditorScreen>(
        find.byType(NoteEditorScreen),
      );
      expect(
        find.descendant(of: find.byWidget(editor), matching: find.text('犬')),
        findsWidgets,
      );
    });

    browseTest('ignores filters only Advanced shows', (tester) async {
      await pump(
        tester,
        preferences: MemoryDevicePreferences({browseModeKey: 'advanced'}),
      );
      await tester.tap(find.text('Suspended'));
      await settle(tester);
      expect(find.text('0 notes'), findsOneWidget);
      await view(tester, 'Basic');
      expect(find.text('3 notes'), findsOneWidget);
      await view(tester, 'Advanced');
      // Kept for Advanced.
      expect(find.text('0 notes'), findsOneWidget);
    });
  });
}

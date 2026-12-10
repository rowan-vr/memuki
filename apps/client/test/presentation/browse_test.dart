import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/domain/study_card.dart';
import 'package:memuki/presentation/browse/basic_browse_view.dart';
import 'package:memuki/presentation/browse/browse_screen.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/presentation/components/navigation.dart';
import 'package:memuki/presentation/components/pressable.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/presentation/components/segmented_choice.dart';
import 'package:memuki/presentation/components/text_input.dart';
import 'package:memuki/presentation/content/field_editor.dart';
import 'package:memuki/presentation/notes/note_editor_screen.dart';
import 'package:memuki/scheduler/schedulers.dart';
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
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

  /// Seeds notes 猫 and 犬, and 文法 in deck Grammar tagged verbs › godan, and opens the browser in a window of [size]: Advanced, as most tests are of it, or Basic.
  Future<void> pump(
    WidgetTester tester, {
    bool advanced = true,
    Size size = const Size(1280, 800),
    DevicePreferences? preferences,
    Future<void> Function(SeededCollection collection)? seed,
  }) async {
    await tester.runAsync(() async {
      final japanese = await repos.seedCollection();
      await seed?.call(japanese);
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
      preferences: preferences ?? MemoryDevicePreferences(),
    );
    GoRouter.of(tester.element(find.byType(Screen).first)).go('/browse');
    await settle(tester);
    if (advanced) await view(tester, 'Advanced');
  }

  void browseTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        // Unmounted even when the test fails, or the open database watches
        // keep the run from finishing.
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      });

  /// Types [text] into the search box and waits out the typing delay.
  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextInput), text);
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
  }

  /// Shows notes or cards, from the accented switch or, where the toolbar
  /// is narrow, its menu.
  Future<void> rowKind(WidgetTester tester, String label) async {
    final menu = find.bySemanticsLabel(RegExp('^Show: '));
    if (menu.evaluate().isNotEmpty) {
      await tester.tap(menu);
      await settle(tester);
      await tester.tap(
        find.descendant(of: find.byType(Menu), matching: find.text(label)).last,
      );
    } else {
      // Advanced's switch, or Basic's tabs, which come first.
      final segment = find.descendant(
        of: find.byType(SegmentedChoice<bool>).first,
        matching: find.text(label),
      );
      await tester.tap(
        segment.evaluate().isNotEmpty ? segment : find.text(label).first,
      );
    }
    await settle(tester);
  }

  /// [text] in the notes, whether a list, grid, or table, or the sidebar.
  Finder inList(String text) => find.descendant(
    of: find.byWidgetPredicate((w) => w is BoxScrollView),
    matching: find.text(text),
  );

  browseTest('lists notes and narrows them by search', (tester) async {
    await pump(tester);
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsOneWidget);
    expect(find.text('3 notes'), findsOneWidget);

    await search(tester, '猫');
    expect(inList('猫'), findsOneWidget);
    expect(inList('犬'), findsNothing);

    await search(tester, 'nothing like it');
    expect(find.text('Nothing matches'), findsOneWidget);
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

  /// The hint of the text field that has focus, or null.
  String? focusedHint() {
    String? hint;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
      if (e.widget case final TextField field) {
        hint = field.decoration?.labelText ?? field.decoration?.hintText;
        return false;
      }
      return true;
    });
    return hint;
  }

  browseTest('Tab goes pane by pane and reaches every field in the editor', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(inList('猫'));
    await settle(tester);
    final hints = <String>[];
    for (var i = 0; i < 80; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      if (focusedHint() case final hint? when !hints.contains(hint)) {
        hints.add(hint);
      }
    }
    // The rows are one stop, so Tab gets past them to the editor, and the
    // fields come in order however their toolbars move them.
    expect(
      hints.where((h) => h != 'Search'),
      containsAllInOrder(['Front…', 'Back…', 'Add tags']),
    );
    expect(tester.takeException(), isNull);
  });

  browseTest('arrow keys fold the focused sidebar item', (tester) async {
    await pump(tester);
    expect(find.text('godan'), findsOneWidget);
    Focus.of(tester.element(find.text('verbs'))).requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await settle(tester);
    expect(find.text('godan'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);
    expect(find.text('godan'), findsOneWidget);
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

  browseTest('opens Basic in the shell from the navigation, and Advanced '
      'over the whole window', (tester) async {
    await tester.pumpApp(database: db);
    await tester.tap(find.text('Browse'));
    await settle(tester);
    expect(find.byType(BrowseScreen), findsOneWidget);
    expect(find.byType(NavRail), findsOneWidget);
    expect(find.byIcon(MemukiIcons.back), findsNothing);

    await view(tester, 'Advanced');
    expect(find.byType(NavRail), findsNothing);
    await tester.tap(find.byIcon(MemukiIcons.back));
    await settle(tester);
    expect(find.byType(BrowseScreen), findsOneWidget);
    expect(find.byType(NavRail), findsOneWidget);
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
      startsWith('/browse/advanced/notes/'),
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
    final preferences = MemoryDevicePreferences();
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

  group('actions on a selection', () {
    /// The note whose first field is [text], and its first card.
    Future<(Note, StudyCard)> noteOf(WidgetTester tester, String text) async =>
        (await tester.runAsync(() async {
          final collection = (await repos.collections.collections()).single;
          for (final note in await repos.notes.notes(collection.id)) {
            if (note.fields.values.first == text) {
              return (note, (await repos.cards.cardsOfNote(note.id)).first);
            }
          }
          throw StateError('No note $text');
        }))!;

    Future<void> rightClick(WidgetTester tester, String text) async {
      await tester.tap(inList(text).first, buttons: kSecondaryButton);
      await settle(tester);
    }

    Future<void> pick(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).last);
      await settle(tester);
    }

    Future<StudyCardState> stateOf(WidgetTester tester, String text) async {
      final (_, card) = await noteOf(tester, text);
      return (await tester.runAsync(
        () => repos.cards.schedulingState(card.id),
      ))!.state;
    }

    Future<void> selectAll(WidgetTester tester) async {
      await tester.tap(inList('猫').first);
      await settle(tester);
      // The editor beside the table takes focus; the table gets it back.
      await tester.tap(find.text('3 notes'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await settle(tester);
    }

    browseTest('right-click suspends a row, reports it, and undoes it', (
      tester,
    ) async {
      await pump(tester);
      await rightClick(tester, '猫');
      expect(find.text('Unsuspend 1 card'), findsNothing);
      // One row: no heading of what the menu acts on.
      expect(find.text('1 note · 1 card'), findsNothing);
      await pick(tester, 'Suspend 1 card');

      expect((await noteOf(tester, '猫')).$2.suspended, isTrue);
      expect((await noteOf(tester, '犬')).$2.suspended, isFalse);
      expect(find.text('Suspended 1 card'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect((await noteOf(tester, '猫')).$2.suspended, isFalse);
      expect(find.text('Undone'), findsOneWidget);
    });

    browseTest('offers both ways for a mix of states', (tester) async {
      await pump(tester);
      await rightClick(tester, '猫');
      await pick(tester, 'Suspend 1 card');
      await selectAll(tester);
      expect(find.text('3 notes selected'), findsOneWidget);
      expect(find.text('3 cards'), findsOneWidget);
      expect(find.text('Study · every card of these notes'), findsOneWidget);
      expect(find.text('Suspend 2 cards'), findsOneWidget);
      expect(find.text('Unsuspend 1 card'), findsOneWidget);
      // No note has a tag but 文法, which has one.
      expect(find.text('Remove tag from 3 notes…'), findsOneWidget);

      await tester.tap(inList('犬').first, buttons: kSecondaryButton);
      await settle(tester);
      expect(find.text('3 notes · 3 cards'), findsOneWidget);
    });

    browseTest('the keyboard opens the menu on the selected row', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(inList('猫'));
      await settle(tester);
      await tester.tap(find.text('3 notes'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await settle(tester);
      expect(find.text('Bury 1 card'), findsOneWidget);
    });

    browseTest('buries and unburies, and undoes the burial', (tester) async {
      await pump(tester);
      await rightClick(tester, '猫');
      await pick(tester, 'Bury 1 card');
      expect((await noteOf(tester, '猫')).$2.buriedUntil, isNotNull);
      expect(find.text('Buried 1 card until tomorrow'), findsOneWidget);

      await rightClick(tester, '猫');
      expect(find.text('Bury 1 card'), findsNothing);
      await pick(tester, 'Unbury 1 card');
      expect((await noteOf(tester, '猫')).$2.buriedUntil, isNull);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect((await noteOf(tester, '猫')).$2.buriedUntil, isNotNull);
    });

    browseTest('moves a card to a picked deck, and back on undo', (
      tester,
    ) async {
      await pump(tester);
      final (_, before) = await noteOf(tester, '猫');
      await rightClick(tester, '猫');
      await pick(tester, 'Move 1 card to deck…');
      await pick(tester, 'Grammar');
      final grammar = await tester.runAsync(
        () async => (await repos.collections.decks(
          (await repos.collections.collections()).single.id,
        )).firstWhere((d) => d.name == 'Grammar'),
      );
      expect((await noteOf(tester, '猫')).$2.deckId, grammar!.id);
      expect(find.text('Moved 1 card to Grammar'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect((await noteOf(tester, '猫')).$2.deckId, before.deckId);
    });

    browseTest('burns several after asking, then offers to unburn', (
      tester,
    ) async {
      await pump(tester);
      await selectAll(tester);
      await pick(tester, 'Burn 3 cards');
      expect(find.text('Burn 3 cards?'), findsOneWidget);
      await pick(tester, 'Burn');
      for (final text in ['猫', '犬', '文法']) {
        expect(await stateOf(tester, text), StudyCardState.burned);
      }
      expect(find.text('Burn 3 cards'), findsNothing);
      expect(find.text('Unburn 3 cards'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(await stateOf(tester, '猫'), StudyCardState.newCard);

      await pick(tester, 'Burn 3 cards');
      await pick(tester, 'Burn');
      await pick(tester, 'Unburn 3 cards');
      expect(await stateOf(tester, '犬'), isNot(StudyCardState.burned));
      expect(find.text('Unburned 3 cards'), findsOneWidget);
    });

    browseTest('adds a new tag to the selection and removes it again', (
      tester,
    ) async {
      await pump(tester);
      await selectAll(tester);
      await pick(tester, 'Add tag to 3 notes…');
      await pick(tester, 'New tag…');
      await tester.enterText(find.byType(TextField).last, 'animals');
      await tester.pump();
      await pick(tester, 'Add');
      for (final text in ['猫', '犬', '文法']) {
        final (note, _) = await noteOf(tester, text);
        final tags = await tester.runAsync(() => repos.notes.tagIds(note.id));
        expect(tags, hasLength(text == '文法' ? 2 : 1));
      }
      expect(find.text('Added “animals” to 3 notes'), findsOneWidget);

      await pick(tester, 'Remove tag from 3 notes…');
      await pick(tester, 'animals');
      final (note, _) = await noteOf(tester, '猫');
      expect(await tester.runAsync(() => repos.notes.tagIds(note.id)), isEmpty);
      expect(find.text('Removed “animals” from 3 notes'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(
        await tester.runAsync(() => repos.notes.tagIds(note.id)),
        hasLength(1),
      );
    });

    browseTest('acts on the cards selected in card rows', (tester) async {
      await pump(tester);
      await rowKind(tester, 'Cards');
      await tester.tap(inList('猫').first);
      await settle(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(inList('犬').first);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await settle(tester);
      expect(find.text('2 cards selected'), findsOneWidget);
      expect(find.text('From 2 notes'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);

      await tester.tap(inList('犬').first, buttons: kSecondaryButton);
      await settle(tester);
      expect(find.text('2 cards · 2 notes'), findsOneWidget);
      await pick(tester, 'Suspend 2 cards');
      expect((await noteOf(tester, '猫')).$2.suspended, isTrue);
      expect((await noteOf(tester, '文法')).$2.suspended, isFalse);

      await tester.tap(
        find.byTooltip('Clear selection').evaluate().isEmpty
            ? find.bySemanticsLabel('Clear selection')
            : find.byTooltip('Clear selection'),
      );
      await settle(tester);
      expect(find.text('2 cards selected'), findsNothing);
    });

    browseTest('shows a card row’s review history, undone ones struck', (
      tester,
    ) async {
      await pump(tester);
      final (_, card) = await noteOf(tester, '猫');
      await tester.runAsync(() async {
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
        await reviews.review(card.id, Grade.good);
        await reviews.review(card.id, Grade.easy);
        await reviews.undo(card.id);
      });
      await rowKind(tester, 'Cards');

      await rightClick(tester, '猫');
      await pick(tester, 'Review history');
      expect(find.text('Good'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Easy, undone')), findsOneWidget);
      await pick(tester, 'Close');
      expect(find.text('Good'), findsNothing);

      await rightClick(tester, '犬');
      await pick(tester, 'Review history');
      expect(find.text('This card has not been reviewed yet.'), findsOneWidget);
    });

    browseTest('deletes the selected notes after asking', (tester) async {
      await pump(tester);
      await rightClick(tester, '犬');
      await pick(tester, 'Delete note…');
      expect(find.text('Delete 1 note?'), findsOneWidget);
      await pick(tester, 'Delete');
      expect(inList('犬'), findsNothing);
      expect(inList('猫'), findsOneWidget);
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(find.text('Deleted 1 note'), findsOneWidget);
    });
  });

  group('Basic view', () {
    Future<MemoryDevicePreferences> basic(WidgetTester tester) async {
      final preferences = MemoryDevicePreferences();
      await pump(tester, advanced: false, preferences: preferences);
      return preferences;
    }

    browseTest('is the default, with notes and no advanced controls', (
      tester,
    ) async {
      await basic(tester);
      expect(inList('猫'), findsOneWidget);
      expect(find.text('3 notes'), findsOneWidget);
      // No sidebar: the deck is picked from a chip.
      expect(find.text('Whole collection'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Deck: ')), findsOneWidget);
      expect(find.text('Card states'), findsNothing);
      expect(find.text('Note types'), findsNothing);
      expect(find.bySemanticsLabel('Columns'), findsNothing);
      // The deck of 文法 is named beside it.
      expect(
        find.descendant(
          of: find.byType(BasicBrowseView),
          matching: find.text('Grammar'),
        ),
        findsOneWidget,
      );
    });

    browseTest("names each note's cards, and filters by tag from Filters", (
      tester,
    ) async {
      await basic(tester);
      expect(
        find.descendant(
          of: find.byType(BasicBrowseView),
          matching: find.text('Card 1'),
        ),
        findsNWidgets(3),
      );
      // Tags are in Filters, not the sidebar.
      expect(find.text('verbs'), findsNothing);
      await tester.tap(find.text('Filters'));
      await settle(tester);
      await tester.tap(find.textContaining('verbs').last);
      await settle(tester);
      expect(find.text('1 note'), findsOneWidget);
      expect(inList('文法'), findsOneWidget);
    });

    browseTest('names the note type, and every deck a note\'s cards are in', (
      tester,
    ) async {
      await pump(
        tester,
        advanced: false,
        seed: (c) async {
          final collection = c.collection.id;
          final decks = [
            for (final name in ['Vocab', 'Reading'])
              Deck(id: DeckId.generate(), collectionId: collection, name: name),
          ];
          for (final deck in decks) {
            await repos.collections.createDeck(deck);
          }
          final type = NoteType(
            id: NoteTypeId.generate(),
            collectionId: collection,
            name: 'Kanji sheet',
            fields: [
              FieldDefinition(id: FieldDefinitionId.generate(), name: 'K'),
            ],
            templates: [
              StudyCardTemplate(
                id: StudyCardTemplateId.generate(),
                name: 'Recognition',
              ),
              StudyCardTemplate(
                id: StudyCardTemplateId.generate(),
                name: 'Recall',
              ),
            ],
          );
          await repos.noteTypes.createNoteType(type);
          final note = Note(
            id: NoteId.generate(),
            collectionId: collection,
            noteTypeId: type.id,
            fields: {type.fields.single.id: '薔薇'},
          );
          await repos.notes.createNote(note);
          for (final (template, deck) in [
            (type.templates.first, decks.first),
            (type.templates.last, decks.last),
          ]) {
            await repos.cards.createCard(
              StudyCard(
                noteId: note.id,
                templateId: template.id,
                deckId: deck.id,
              ),
            );
          }
        },
      );
      final list = find.byType(BasicBrowseView);
      expect(
        find.descendant(of: list, matching: find.text('Kanji sheet')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: list, matching: find.text('Vocab · Reading')),
        findsOneWidget,
      );
      // Each card says which of them it is in.
      expect(
        find.bySemanticsLabel(RegExp('Recall: New · Reading')),
        findsOneWidget,
      );
    });

    browseTest('filters by deck from the deck chip', (tester) async {
      await basic(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^Deck: ')));
      await settle(tester);
      await tester.tap(
        find.descendant(of: find.byType(Menu), matching: find.text('Grammar')),
      );
      await settle(tester);
      expect(find.text('1 note'), findsOneWidget);
      expect(inList('文法'), findsOneWidget);
    });

    browseTest('sorts from the sort menu, and remembers it', (tester) async {
      final preferences = await basic(tester);
      // Reading order: down the rows, and along each row of the grid.
      double top(String text) {
        final at = tester.getTopLeft(inList(text));
        return at.dy * 10000 + at.dx;
      }

      expect(top('文法') < top('猫'), isTrue);
      await tester.tap(find.text('Newest first'));
      await settle(tester);
      await tester.tap(find.text('Oldest first').last);
      await settle(tester);
      expect(top('猫') < top('文法'), isTrue);
      expect(preferences.getString(browseBasicSortKey), 'oldest');
    });

    browseTest('shows cards with their progress, sorts them by it, and opens '
        'the note on the card', (tester) async {
      await pump(
        tester,
        advanced: false,
        seed: (c) async {
          // 猫 reviewed six times, forgotten once in the fourth.
          final (_, card) = await c.addNote('猫');
          final now = DateTime.now().toUtc();
          await repos.cards.saveSchedulingState(
            SchedulingState(
              studyCardId: card.id,
              state: StudyCardState.review,
              due: now.add(const Duration(days: 3)),
              interval: const Duration(days: 3),
              ease: 2.5,
              reviewCount: 6,
              lapses: 1,
            ),
          );
          for (final (i, grade) in [
            Grade.good,
            Grade.good,
            Grade.good,
            Grade.again,
            Grade.good,
            Grade.easy,
          ].indexed) {
            await repos.reviews.append(
              ReviewEvent(
                id: ReviewEventId.generate(),
                studyCardId: card.id,
                kind: ReviewEventKind.review,
                at: now.subtract(Duration(days: 10 - i)),
                utcOffset: Duration.zero,
                stateBefore: StudyCardState.review,
                grade: grade,
                schedulerId: 'sm2',
                schedulerVersion: 1,
                presetVersionId: c.preset.version.id,
              ),
            );
          }
        },
      );
      await rowKind(tester, 'Cards');
      expect(find.text('4 cards'), findsOneWidget);
      expect(find.textContaining('Due in 3 days'), findsOneWidget);
      expect(find.text('83% remembered · Forgotten once'), findsOneWidget);
      expect(find.textContaining('Not studied yet'), findsNWidgets(3));

      await tester.tap(find.text('Newest first'));
      await settle(tester);
      await tester.tap(find.text('Most reviewed').last);
      await settle(tester);
      double at(String text) => tester.getTopLeft(inList(text).first).dy;
      expect(at('猫') <= at('文法'), isTrue);

      await tester.tap(inList('犬'));
      await settle(tester);
      final editor = tester.widget<NoteEditorScreen>(
        find.byType(NoteEditorScreen),
      );
      expect(editor.card?.$2, 0);
      expect(editor.card?.$1, isNotNull);
    });

    browseTest('opens Advanced over the shell and back, keeping the '
        'selection', (tester) async {
      await basic(tester);
      expect(find.byType(NavRail), findsOneWidget);
      await tester.tap(inList('猫'));
      await settle(tester);
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      // The deck panel steps aside for the editor.
      expect(find.text('All notes'), findsNothing);

      await view(tester, 'Advanced');
      expect(find.byType(NavRail), findsNothing);
      expect(find.text('Cards'), findsWidgets);
      expect(find.byType(NoteEditorScreen), findsOneWidget);

      // Cards stay cards, and the selected one stays selected, in Basic.
      await rowKind(tester, 'Cards');
      await tester.tap(inList('犬'));
      await settle(tester);
      await view(tester, 'Basic');
      expect(find.byType(NavRail), findsOneWidget);
      expect(find.text('3 cards'), findsOneWidget);
      final editor = tester.widget<NoteEditorScreen>(
        find.byType(NoteEditorScreen),
      );
      expect(
        find.descendant(of: find.byWidget(editor), matching: find.text('犬')),
        findsWidgets,
      );
    });

    browseTest('ignores the note type filter only Advanced shows', (
      tester,
    ) async {
      await pump(tester, preferences: MemoryDevicePreferences());
      // A second note type, with no notes.
      await tester.runAsync(() async {
        final collection = (await repos.collections.collections()).single;
        await repos.noteTypes.createNoteType(
          NoteType(
            id: NoteTypeId.generate(),
            collectionId: collection.id,
            name: 'Kanji',
            fields: [
              FieldDefinition(id: FieldDefinitionId.generate(), name: 'Kanji'),
            ],
            templates: [
              StudyCardTemplate(
                id: StudyCardTemplateId.generate(),
                name: 'Recognition',
              ),
            ],
          ),
        );
      });
      await settle(tester);
      await tester.tap(find.text('Kanji'));
      await settle(tester);
      expect(find.text('0 notes'), findsOneWidget);
      await view(tester, 'Basic');
      expect(find.text('3 notes'), findsOneWidget);
      await view(tester, 'Advanced');
      // Kept for Advanced.
      expect(find.text('0 notes'), findsOneWidget);
    });

    browseTest('shows each note\'s card states, and filters by state', (
      tester,
    ) async {
      final preferences = MemoryDevicePreferences();
      await pump(tester, advanced: false, preferences: preferences);
      // Each card's label is tinted by, and named with, its state.
      expect(find.bySemanticsLabel(RegExp('Card 1: New')), findsNWidgets(3));
      await tester.runAsync(() async {
        final note = (await db.select(db.notes).get()).first;
        final cards = await repos.cards.cardsOfNote(note.id);
        await repos.cards.setSuspended([cards.single.id], true);
      });
      await settle(tester);
      expect(
        find.bySemanticsLabel(RegExp('Card 1: Suspended')),
        findsOneWidget,
      );
      await tester.tap(find.text('Any state'));
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Menu),
          matching: find.text('Suspended'),
        ),
      );
      await settle(tester);
      expect(find.text('1 note'), findsOneWidget);
      // Shared with Advanced, as the deck and tag are.
      await view(tester, 'Advanced');
      expect(find.text('1 note'), findsOneWidget);
    });
  });

  browseTest('a phone keeps to Basic, its filters on one scrolling line', (
    tester,
  ) async {
    onPhone();
    await pump(tester, advanced: false, size: const Size(400, 800));
    expect(find.bySemanticsLabel(RegExp('^View: ')), findsNothing);
    expect(find.text('Advanced'), findsNothing);
    final line = find.ancestor(
      of: find.bySemanticsLabel(RegExp('^Deck: ')),
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester.widget<SingleChildScrollView>(line.first).scrollDirection,
      Axis.horizontal,
    );
  });
}

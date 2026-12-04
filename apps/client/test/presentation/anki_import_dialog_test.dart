import 'dart:io';

import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/import/anki/anki_import_plan.dart';
import 'package:memuki/import/anki/anki_package.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/import/anki_import_dialog.dart';
import 'package:memuki/presentation/theme/app_theme.dart';
import 'package:memuki/services/providers.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/providers.dart';

import '../helpers/media_fakes.dart';
import '../helpers/test_database.dart';

const _fixture = 'test/fixtures/anki/anki-export.apkg';

void main() {
  late MemukiDatabase db;
  late IoMediaStore store;
  late Directory temp;

  setUp(() async {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('memuki_anki_dialog');
    store = await IoMediaStore.open(Directory('${temp.path}/store'));
    final file = File(_fixture);
    FilePickerPlatform.instance = FakeFilePicker([
      FakeFile('anki-export.apkg', const [], path: file.absolute.path),
    ]);
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  /// Pumps until [finder] matches, letting file and database work run.
  Future<Finder> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 500 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      // Moves fake time too, for the import's yields between batches.
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (finder.evaluate().isEmpty) {
      debugPrint(
        find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .join(' | '),
      );
    }
    expect(finder, findsWidgets);
    return finder;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = await waitFor(tester, find.text(label));
    await tester.ensureVisible(target.last);
    await tester.tap(target.last);
    await tester.pump();
  }

  Future<void> pump(WidgetTester tester, {CollectionId? active}) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          mediaStoreProvider.overrideWithValue(store),
          devicePreferencesProvider.overrideWithValue(
            MemoryDevicePreferences({
              if (active != null) activeCollectionKey: active.value,
            }),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AnkiImportDialog()),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Fires Drift's timer for closing the dialog's watched queries.
    await tester.pump(const Duration(milliseconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }

  testWidgets('imports a package into a new collection', (tester) async {
    await pump(tester);
    await tap(tester, 'Choose file…');
    while (find.textContaining('· Summary').evaluate().isEmpty) {
      await tap(tester, 'Next');
    }
    await tap(tester, 'Import');
    await waitFor(tester, find.text('Open decks'));
    // The summary figures stay in the tree during the switch to Done.
    expect(find.text('13'), findsWidgets);
    expect(find.textContaining('already in'), findsNothing);
    await finish(tester);
  });

  testWidgets('says a re-import updates instead of duplicating', (
    tester,
  ) async {
    final repos = Repositories(db);
    final collection = await tester.runAsync(() async {
      final pkg = AnkiPackage.open(_fixture);
      try {
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            mediaStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);
        return (await container
                .read(ankiImportServiceProvider)
                .run(AnkiImportPlan(pkg), newCollection: 'Anki'))
            .collectionId;
      } finally {
        pkg.close();
      }
    });
    await pump(tester, active: collection);
    await tap(tester, 'Choose file…');
    // Its decks are there, so the collection is chosen; its types match.
    while (find.textContaining('· Summary').evaluate().isEmpty) {
      await tap(tester, 'Next');
    }
    await waitFor(tester, find.textContaining('already in'));
    expect(find.text('New notes'), findsOneWidget);
    await tap(tester, 'Import');
    await waitFor(tester, find.text('Open decks'));
    expect(find.text('Unchanged notes'), findsOneWidget);
    final notes = await tester.runAsync(() => repos.notes.notes(collection!));
    expect(notes, hasLength(10));
    await finish(tester);
  });
}

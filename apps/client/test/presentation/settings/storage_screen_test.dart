import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/components/buttons.dart';
import 'package:memuki/services/providers.dart';
import 'package:memuki/services/storage_usage_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/repositories/media_repository.dart';
import 'package:memuki/storage/repositories/repositories.dart';
import 'package:path/path.dart' as p;

import '../../helpers/pump_app.dart';
import '../../helpers/test_database.dart' show SeedCollection;

void main() {
  testWidgets('shows where the space goes and frees what is not needed', (
    tester,
  ) async {
    // Real files: set up outside the fake async zone.
    final (support, db, media) = (await tester.runAsync(() async {
      final support = await Directory.systemTemp.createTemp('memuki-storage');
      await File(p.join(support.path, 'memuki-v13-1.sqlite'))
          .writeAsBytes(List.filled(3 << 20, 0));
      final db = MemukiDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      final media = MediaRepository(
        db,
        await IoMediaStore.open(Directory(p.join(support.path, 'media'))),
      );
      final repos = Repositories(db);
      final seeded = await repos.seedCollection(name: 'Japanese');
      final gone = await seeded.addDeck('Gone');
      await media.addMedia(
        seeded.id,
        Stream.value(List.filled(2 << 20, 1)),
        name: 'a.mp3',
      );
      await media.addMedia(
        seeded.id,
        Stream.value(List.filled(1 << 20, 2)),
        name: 'b.mp3',
      );
      await seeded.addNote('{audio a.mp3}');
      await seeded.addNote('{audio b.mp3}', deckId: gone.id);
      await repos.collections.deleteDeck(gone.id);
      return (support, db, media);
    }))!;
    addTearDown(() async {
      await db.close();
      await support.delete(recursive: true);
    });

    /// Lets file work finish, then the frames it causes: the work takes
    /// turns between real files and the test's clock.
    Future<void> settle() async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.pumpApp(
      size: const Size(1280, 1800),
      database: db,
      overrides: [
        storageUsageServiceProvider.overrideWithValue(
          StorageUsageService(db, media, () async => support),
        ),
      ],
    );
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Storage'));
    await settle();

    expect(find.text('Notes and reviews'), findsOneWidget);
    expect(find.text('Old copies'), findsOneWidget);
    expect(find.text('Media from deleted notes'), findsOneWidget);
    expect(find.text('1 file no note uses any more, 1.0 MB'), findsOneWidget);

    await tester.tap(find.widgetWithText(Button, 'Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Button, 'Remove').last);
    await settle();
    expect(find.text('Old copies'), findsNothing);

    await tester.tap(find.widgetWithText(Button, 'Clean up'));
    await tester.pumpAndSettle();
    expect(find.text('Clean up 1 file?'), findsOneWidget);
    await tester.tap(find.widgetWithText(Button, 'Clean up').last);
    await settle();
    expect(find.text('Cleaned up 1 file'), findsOneWidget);
    expect(find.text('Media from deleted notes'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

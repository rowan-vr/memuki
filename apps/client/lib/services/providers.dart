import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/channel.dart';

import '../domain/collection.dart';
import '../domain/ids.dart';
import '../l10n/generated/app_localizations.dart';
import '../scheduler/schedulers.dart';
import '../storage/database.dart';
import '../storage/providers.dart';
import 'anki_import_service.dart';
import 'built_in_note_types.dart';
import 'note_service.dart';
import 'rebuild_service.dart';
import 'review_service.dart';
import 'storage_usage_service.dart';
import 'study_queue_service.dart';

final storageUsageServiceProvider = Provider(
  (ref) => StorageUsageService(
    ref.watch(databaseProvider),
    ref.watch(mediaRepositoryProvider),
    appSupportDirectory,
  ),
);

final schedulerRegistryProvider = Provider((ref) => allSchedulers);

final reviewServiceProvider = Provider(
  (ref) => ReviewService(
    db: ref.watch(databaseProvider),
    collections: ref.watch(collectionRepositoryProvider),
    presets: ref.watch(presetRepositoryProvider),
    cards: ref.watch(studyCardRepositoryProvider),
    notes: ref.watch(noteRepositoryProvider),
    tags: ref.watch(tagRepositoryProvider),
    reviews: ref.watch(reviewRepositoryProvider),
    schedulers: ref.watch(schedulerRegistryProvider),
    now: () => _correctedNow(ref.read(databaseProvider)),
  ),
);

/// The device's time, corrected by the sync server's when the device clock
/// is wrong (see `HlcClock.offset`), so review times order with other
/// devices' reviews. The UTC offset stays the device's.
({DateTime at, Duration utcOffset}) _correctedNow(MemukiDatabase db) {
  final now = deviceNow();
  return (at: now.at.add(db.clock.offset), utcOffset: now.utcOffset);
}

final noteServiceProvider = Provider(
  (ref) => NoteService(
    db: ref.watch(databaseProvider),
    collections: ref.watch(collectionRepositoryProvider),
    noteTypes: ref.watch(noteTypeRepositoryProvider),
    notes: ref.watch(noteRepositoryProvider),
    cards: ref.watch(studyCardRepositoryProvider),
  ),
);

final rebuildServiceProvider = Provider(
  (ref) => RebuildService(
    db: ref.watch(databaseProvider),
    collections: ref.watch(collectionRepositoryProvider),
    presets: ref.watch(presetRepositoryProvider),
    cards: ref.watch(studyCardRepositoryProvider),
    reviews: ref.watch(reviewRepositoryProvider),
    schedulers: ref.watch(schedulerRegistryProvider),
  ),
);

final ankiImportServiceProvider = Provider(
  (ref) => AnkiImportService(
    db: ref.watch(databaseProvider),
    collections: ref.watch(collectionRepositoryProvider),
    tags: ref.watch(tagRepositoryProvider),
    noteTypes: ref.watch(noteTypeRepositoryProvider),
    notes: ref.watch(noteRepositoryProvider),
    presets: ref.watch(presetRepositoryProvider),
    cards: ref.watch(studyCardRepositoryProvider),
    reviews: ref.watch(reviewRepositoryProvider),
    media: ref.watch(mediaRepositoryProvider),
    schedulers: ref.watch(schedulerRegistryProvider),
  ),
);

final studyQueueServiceProvider = Provider(
  (ref) => StudyQueueService(
    db: ref.watch(databaseProvider),
    collections: ref.watch(collectionRepositoryProvider),
    presets: ref.watch(presetRepositoryProvider),
    cards: ref.watch(studyCardRepositoryProvider),
    reviews: ref.watch(reviewRepositoryProvider),
    schedulers: ref.watch(schedulerRegistryProvider),
  ),
);

/// The device preference holding the collection picked last.
const activeCollectionKey = 'collections.active';

/// The collection this device made by itself on first start: sync removes it
/// while it holds no notes once another collection has some.
const starterCollectionKey = 'collections.starter';

/// The collection picked on this device, saved in its preferences; null
/// until one is picked.
final pickedCollectionProvider =
    NotifierProvider<PickedCollection, CollectionId?>(PickedCollection.new);

class PickedCollection extends Notifier<CollectionId?> {
  @override
  CollectionId? build() {
    final value = ref
        .watch(devicePreferencesProvider)
        .getString(activeCollectionKey);
    return value == null ? null : CollectionId.parse(value);
  }

  /// Makes [id] the collection the app works on.
  Future<void> pick(CollectionId id) {
    state = id;
    return ref
        .read(devicePreferencesProvider)
        .setString(activeCollectionKey, id.value);
  }
}

/// The collections, by name, as they change.
final collectionsProvider = StreamProvider<List<Collection>>(
  (ref) => ref.watch(collectionRepositoryProvider).watchCollections(),
);

/// The collection the app works on: the one picked, or else the first by
/// name, or else a new one with the built-in note types, named and made in
/// the language of the argument the first time one is needed.
final activeCollectionProvider =
    FutureProvider.family<CollectionId, AppLocalizations>((ref, l10n) async {
      final picked = ref.watch(pickedCollectionProvider);
      final existing = await ref
          .watch(collectionRepositoryProvider)
          .collections();
      if (existing.any((c) => c.id == picked)) return picked!;
      if (existing.isNotEmpty) return existing.first.id;
      final collection = Collection(
        id: CollectionId.generate(),
        name: l10n.collectionDefaultName,
      );
      await ref
          .read(noteServiceProvider)
          .createCollection(collection, builtInNoteTypes(l10n));
      await ref
          .read(devicePreferencesProvider)
          .setString(starterCollectionKey, collection.id.value);
      return collection.id;
    });

import 'package:drift/drift.dart';
import 'package:mime/mime.dart';

import '../../domain/ids.dart';
import '../../domain/media_asset.dart';
import '../database.dart';
import '../media/media_store.dart';
import '../sync/change_recorder.dart';
import 'repository_exceptions.dart';
import 'visibility.dart';

/// Media files of a collection: their bytes in a [MediaStore] and their
/// metadata in the database.
///
/// Adding writes the file before its row, so a row never points to a missing
/// file. An interrupted add can leave a file without a row, which is harmless
/// and is removed with other unused files when tombstones are purged
/// (Phase 8). Deleting tombstones the row and keeps the file for the same
/// reason.
class MediaRepository {
  MediaRepository(this._db, this._store) : _changes = ChangeRecorder(_db);

  static const _fallbackMimeType = 'application/octet-stream';

  final MemukiDatabase _db;
  final MediaStore _store;
  final ChangeRecorder _changes;

  Future<MediaAsset?> media(CollectionId collectionId, ContentHash hash) async {
    final row =
        await (_db.select(_db.visibleMediaAssets)..where(
              (m) =>
                  m.collectionId.equalsValue(collectionId) &
                  m.hash.equalsValue(hash),
            ))
            .getSingleOrNull();
    return row == null ? null : _asset(row);
  }

  /// The media of a collection named [name], as content refers to it.
  Future<MediaAsset?> mediaNamed(CollectionId collectionId, String name) async {
    final row =
        await (_db.select(_db.visibleMediaAssets)
              ..where(
                (m) =>
                    m.collectionId.equalsValue(collectionId) &
                    m.originalName.equals(name),
              )
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : _asset(row);
  }

  /// All media of a collection, by hash.
  Future<List<MediaAsset>> mediaOf(CollectionId collectionId) =>
      (_db.select(_db.visibleMediaAssets)
            ..where((m) => m.collectionId.equalsValue(collectionId))
            ..orderBy([(m) => OrderingTerm(expression: m.hash)]))
          .map(_asset)
          .get();

  /// Adds a file to a collection and returns its asset.
  ///
  /// The MIME type is detected from the file's first bytes and its [name];
  /// [mimeType] is used when neither identifies it. Adding a file the
  /// collection already has returns the existing asset, and adding one that
  /// was deleted brings it back. Adding a file again corrects its type when
  /// it is now detected differently. Names are unique in a collection, so a
  /// [name] another file has gets a number: `kanji-2.png`.
  Future<MediaAsset> addMedia(
    CollectionId collectionId,
    Stream<List<int>> bytes, {
    String? name,
    String? mimeType,
  }) async {
    await _requireCollection(collectionId);
    final header = <int>[];
    final stored = await _store.put(
      collectionId,
      bytes.map((chunk) {
        final missing = defaultMagicNumbersMaxLength - header.length;
        if (missing > 0) header.addAll(chunk.take(missing));
        return chunk;
      }),
    );
    final detected = _detect(header, name, mimeType);
    return _changes.write((hlc) async {
      await _requireCollection(collectionId);
      if (await media(collectionId, stored.hash) case final existing?) {
        if (existing.mimeType == detected) return existing;
        // Detected better than when it was added, such as a WebM video once
        // taken for sound.
        await (_db.update(_db.mediaAssets)..where(
              (m) =>
                  m.collectionId.equalsValue(collectionId) &
                  m.hash.equalsValue(stored.hash),
            ))
            .write(
              MediaAssetsCompanion(mimeType: Value(detected), hlc: Value(hlc)),
            );
        return existing.copyWith(mimeType: detected);
      }
      final asset = MediaAsset(
        collectionId: collectionId,
        hash: stored.hash,
        mimeType: detected,
        sizeBytes: stored.sizeBytes,
        originalName: name == null
            ? null
            : await _freeName(collectionId, name, stored.hash),
      );
      await _db
          .into(_db.mediaAssets)
          .insertOnConflictUpdate(
            MediaAssetsCompanion.insert(
              collectionId: collectionId,
              hash: asset.hash,
              mimeType: asset.mimeType,
              sizeBytes: asset.sizeBytes,
              originalName: Value(asset.originalName),
              hlc: hlc,
              deleted: const Value(false),
            ),
          );
      return asset;
    });
  }

  /// Adds [files] to a collection, as [addMedia] does for each, and returns
  /// their assets in order. Faster for many files: files are written a few
  /// at a time, and each batch of rows is one change.
  Future<List<MediaAsset>> addMediaBatch(
    CollectionId collectionId,
    List<({List<int> bytes, String name})> files, {
    int batchSize = 200,
  }) async {
    await _requireCollection(collectionId);
    final result = <MediaAsset>[];
    for (var start = 0; start < files.length; start += batchSize) {
      final batch = files.skip(start).take(batchSize).toList();
      final stored = <(StoredMedia, String)>[];
      const parallel = 4;
      for (var i = 0; i < batch.length; i += parallel) {
        stored.addAll(
          await Future.wait([
            for (final f in batch.skip(i).take(parallel))
              _store
                  .put(collectionId, Stream.value(f.bytes))
                  .then(
                    (s) => (
                      s,
                      _detect(
                        f.bytes.take(defaultMagicNumbersMaxLength).toList(),
                        f.name,
                        null,
                      ),
                    ),
                  ),
          ]),
        );
      }
      result.addAll(
        await _changes.write((hlc) async {
          await _requireCollection(collectionId);
          final hashes = {for (final (s, _) in stored) s.hash};
          final existing = {
            for (final row
                in await (_db.select(_db.visibleMediaAssets)..where(
                      (m) =>
                          m.collectionId.equalsValue(collectionId) &
                          m.hash.isInValues(hashes),
                    ))
                    .get())
              row.hash: _asset(row),
          };
          // Names other files of the collection have, deleted ones too.
          final taken = <String>{
            for (final row
                in await (_db.select(_db.mediaAssets)..where(
                      (m) =>
                          m.collectionId.equalsValue(collectionId) &
                          m.originalName.isIn([for (final f in batch) f.name]) &
                          m.hash.isNotInValues(hashes),
                    ))
                    .get())
              ?row.originalName,
          };
          final added = <ContentHash, MediaAsset>{};
          final out = <MediaAsset>[];
          for (final (i, (stored, detected)) in stored.indexed) {
            if (existing[stored.hash] ?? added[stored.hash] case final asset?) {
              if (asset.mimeType != detected && added[stored.hash] == null) {
                await (_db.update(_db.mediaAssets)..where(
                      (m) =>
                          m.collectionId.equalsValue(collectionId) &
                          m.hash.equalsValue(stored.hash),
                    ))
                    .write(
                      MediaAssetsCompanion(
                        mimeType: Value(detected),
                        hlc: Value(hlc),
                      ),
                    );
                existing[stored.hash] = asset.copyWith(mimeType: detected);
              }
              out.add(existing[stored.hash] ?? added[stored.hash]!);
              continue;
            }
            final name = batch[i].name;
            final asset = MediaAsset(
              collectionId: collectionId,
              hash: stored.hash,
              mimeType: detected,
              sizeBytes: stored.sizeBytes,
              // Rare clashes take the per-file path to find a free number.
              originalName: taken.contains(name)
                  ? await _freeName(collectionId, name, stored.hash, taken)
                  : name,
            );
            taken.add(asset.originalName!);
            added[stored.hash] = asset;
            out.add(asset);
          }
          await _db.batch(
            (b) => b.insertAllOnConflictUpdate(_db.mediaAssets, [
              for (final a in added.values)
                MediaAssetsCompanion.insert(
                  collectionId: collectionId,
                  hash: a.hash,
                  mimeType: a.mimeType,
                  sizeBytes: a.sizeBytes,
                  originalName: Value(a.originalName),
                  hlc: hlc,
                  deleted: const Value(false),
                ),
            ]),
          );
          return out;
        }),
      );
    }
    return result;
  }

  /// The type of a file from its first bytes and [name], or else
  /// [mimeType].
  static String _detect(List<int> header, String? name, String? mimeType) {
    final byHeader = lookupMimeType('', headerBytes: header);
    final byName = lookupMimeType(name ?? '');
    // Containers such as WebM and MP4 hold sound or video, which their first
    // bytes don't tell apart, so there the name decides.
    bool timed(String? type) =>
        type != null &&
        (type.startsWith('audio/') || type.startsWith('video/'));
    return (timed(byHeader) && timed(byName) ? byName : byHeader) ??
        byName ??
        mimeType ??
        _fallbackMimeType;
  }

  /// The bytes of a media file.
  ///
  /// Fails with an [EntityNotFoundException] if the collection has no such
  /// media, and with a [MediaFileNotFoundException] if the file is missing
  /// (for example, not yet downloaded by sync).
  Stream<List<int>> read(CollectionId collectionId, ContentHash hash) async* {
    if (await media(collectionId, hash) == null) throw _notFound(hash);
    yield* _store.read(collectionId, hash);
  }

  /// Deletes a media asset. Its file is kept until tombstones are purged.
  Future<void> deleteMedia(CollectionId collectionId, ContentHash hash) =>
      _changes.write((hlc) async {
        if (await media(collectionId, hash) == null) throw _notFound(hash);
        await (_db.update(_db.mediaAssets)..where(
              (m) =>
                  m.collectionId.equalsValue(collectionId) &
                  m.hash.equalsValue(hash),
            ))
            .write(
              MediaAssetsCompanion(deleted: const Value(true), hlc: Value(hlc)),
            );
      });

  /// [name], or else it with the first free number before its extension.
  Future<String> _freeName(
    CollectionId collectionId,
    String name,
    ContentHash hash, [
    Set<String> alsoTaken = const {},
  ]) async {
    final dot = name.lastIndexOf('.');
    final (stem, ext) = dot > 0
        ? (name.substring(0, dot), name.substring(dot))
        : (name, '');
    var candidate = name;
    for (
      var n = 2;
      alsoTaken.contains(candidate) ||
          await _nameTaken(collectionId, candidate, hash);
      n++
    ) {
      candidate = '$stem-$n$ext';
    }
    return candidate;
  }

  /// Whether another file of the collection, deleted ones too, has [name],
  /// so a deleted file brought back by sync keeps its own.
  Future<bool> _nameTaken(
    CollectionId collectionId,
    String name,
    ContentHash hash,
  ) async {
    final rows =
        await (_db.select(_db.mediaAssets)
              ..where(
                (m) =>
                    m.collectionId.equalsValue(collectionId) &
                    m.originalName.equals(name) &
                    m.hash.equalsValue(hash).not(),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  Future<void> _requireCollection(CollectionId id) async {
    final collection =
        await (_db.select(_db.collections)..where(
              (c) => c.id.equalsValue(id) & _db.isVisibleCollection(c.id),
            ))
            .getSingleOrNull();
    if (collection == null) {
      throw EntityNotFoundException('Collection $id does not exist');
    }
  }
}

MediaAsset _asset(VisibleMediaAsset row) => MediaAsset(
  collectionId: row.collectionId,
  hash: row.hash,
  mimeType: row.mimeType,
  sizeBytes: row.sizeBytes,
  originalName: row.originalName,
);

EntityNotFoundException _notFound(ContentHash hash) =>
    EntityNotFoundException('Media $hash does not exist');

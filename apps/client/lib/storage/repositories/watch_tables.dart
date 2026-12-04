import 'dart:async';

import 'package:drift/drift.dart';

import '../database.dart';

/// Emits [load] now and again whenever one of [sources] changes. A view
/// changes when one of the tables it reads does. Used for models assembled
/// from several queries, which a single Drift query cannot watch.
///
/// Nothing is loaded while the stream is paused, as Riverpod does for
/// screens out of sight: changes meanwhile cause one load on resuming.
/// Changes during a load likewise cause one more load after it.
Stream<T> watchTables<T>(
  MemukiDatabase db,
  Iterable<ResultSetImplementation<Object?, Object?>> sources,
  Future<T> Function() load,
) {
  final names = {
    for (final source in sources)
      ...switch (source) {
        ViewInfo(:final readTables) => readTables,
        _ => {source.entityName},
      },
  };
  final tables = db.allTables.where((t) => names.contains(t.actualTableName));
  StreamSubscription<void>? updates;
  var stale = true;
  var loading = false;
  late final StreamController<T> out;

  Future<void> drain() async {
    if (loading) return;
    loading = true;
    try {
      while (stale && out.hasListener && !out.isPaused) {
        stale = false;
        try {
          out.add(await load());
        } on Object catch (error, stack) {
          out.addError(error, stack);
        }
      }
    } finally {
      loading = false;
    }
  }

  out = StreamController<T>(
    onListen: () {
      updates = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((
        _,
      ) {
        stale = true;
        unawaited(drain());
      });
      unawaited(drain());
    },
    onResume: () => unawaited(drain()),
    onCancel: () => updates?.cancel(),
  );
  return out.stream;
}

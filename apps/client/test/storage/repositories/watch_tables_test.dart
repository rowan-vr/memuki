import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/repositories/watch_tables.dart';

import '../../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  var loads = 0;

  setUp(() {
    db = openTestDatabase();
    loads = 0;
  });

  void change() => db.markTablesUpdated({db.presets});

  test('loads on listening and again after a change', () async {
    final values = <int>[];
    final sub = watchTables(db, [
      db.presets,
    ], () async => ++loads).listen(values.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    change();
    await pumpEventQueue();
    db.markTablesUpdated({db.notes});
    await pumpEventQueue();
    expect(values, [1, 2]);
  });

  test('loads nothing while paused, then once on resuming', () async {
    final values = <int>[];
    final sub = watchTables(db, [
      db.presets,
    ], () async => ++loads).listen(values.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    sub.pause();
    for (var i = 0; i < 5; i++) {
      change();
      await pumpEventQueue();
    }
    expect(loads, 1);
    sub.resume();
    await pumpEventQueue();
    expect(values, [1, 2]);
  });

  test('changes during a load cause one more load after it', () async {
    var gate = Completer<void>();
    final values = <int>[];
    final sub = watchTables(db, [db.presets], () async {
      await gate.future;
      return ++loads;
    }).listen(values.add);
    addTearDown(sub.cancel);
    for (var i = 0; i < 3; i++) {
      change();
      await pumpEventQueue();
    }
    gate.complete();
    gate = Completer<void>()..complete();
    await pumpEventQueue();
    expect(values, [1, 2]);
  });

  test('a failed load is reported, and watching goes on', () async {
    final values = <int>[];
    final errors = <Object>[];
    final sub = watchTables(db, [db.presets], () async {
      if (++loads == 1) throw StateError('first');
      return loads;
    }).listen(values.add, onError: errors.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    change();
    await pumpEventQueue();
    expect(errors, [isA<StateError>()]);
    expect(values, [2]);
  });
}

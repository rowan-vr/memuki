import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/app.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/providers.dart';

extension PumpApp on WidgetTester {
  /// Pumps the full app in a window of [size] logical pixels, with
  /// [overrides] applied to its providers. Device preferences are
  /// [preferences], empty by default, and the database is [database], a new
  /// empty one by default.
  Future<void> pumpApp({
    Size size = const Size(1280, 800),
    List<Override> overrides = const [],
    DevicePreferences? preferences,
    MemukiDatabase? database,
  }) async {
    view.physicalSize = size;
    view.devicePixelRatio = 1;
    addTearDown(view.reset);

    await pumpWidget(
      ProviderScope(
        overrides: [
          devicePreferencesProvider.overrideWithValue(
            preferences ?? MemoryDevicePreferences(),
          ),
          databaseProvider.overrideWithValue(database ?? _appDatabase()),
          ...overrides,
        ],
        child: const MemukiApp(),
      ),
    );
    await pumpAndSettle();
  }
}

/// A database for a test that leaves the app up when it ends: its streams
/// close at once rather than on a drift timer, which would outlive the test.
MemukiDatabase _appDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = MemukiDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(db.close);
  return db;
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player_media_kit/video_player_media_kit.dart';

import 'app.dart';
import 'core/error_handling.dart';
import 'core/logging.dart';
import 'presentation/settings/appearance_settings.dart';
import 'presentation/startup/startup_error_app.dart';
import 'scheduler/schedulers.dart';
import 'services/backup_service.dart';
import 'services/rebuild_service.dart';
import 'storage/database.dart';
import 'storage/database_exceptions.dart';
import 'storage/device_preferences.dart';
import 'storage/media/io_media_store.dart';
import 'storage/open_database.dart';
import 'storage/providers.dart';

final _log = Logger('memuki.startup');

Future<void> main() async {
  configureLogging();
  installErrorHandlers();
  // Linux has no video_player of its own; the other platforms keep their
  // system players, and no libmpv. Windows needs a redistributable libmpv
  // first; see docs/COMPLIANCE.md.
  VideoPlayerMediaKit.ensureInitialized(linux: true);

  // Read first, so even a startup error appears in the chosen appearance.
  final prefs = await _openPreferences();

  final String support;
  final _Storage storage;
  try {
    support = (await getApplicationSupportDirectory()).path;
    storage = await _openStorage(support);
  } catch (error, stackTrace) {
    _log.shout('Could not open storage', error, stackTrace);
    runApp(_errorApp(error, prefs));
    return;
  }
  runApp(_AppRoot(storage: storage, prefs: prefs, support: support));
}

typedef _Storage = ({MemukiDatabase database, IoMediaStore media});

/// Opens the database and media store in [support], swapping in a confirmed
/// restore first, while the files are not in use. Opening creates or
/// upgrades the schema, so a database that cannot be used is reported before
/// the app starts.
Future<_Storage> _openStorage(String support) async {
  try {
    if (applyPendingRestore(support) case final safety?) {
      _log.info('Restored a backup; the replaced data is in $safety');
    }
  } on FileSystemException catch (error) {
    // A file still in use (Windows): the restore stays staged for next start.
    _log.warning('Could not restore the backup yet', error);
  }
  final database = openAppDatabase(replayHistory: historyReplay(allSchedulers));
  try {
    await database.ensureOpen();
    final media = await IoMediaStore.open(Directory(p.join(support, 'media')));
    return (database: database, media: media);
  } catch (_) {
    await database.close();
    rethrow;
  }
}

Widget _errorApp(Object error, DevicePreferences prefs) => StartupErrorApp(
  error: switch (error) {
    DatabaseTooNewException() => StartupError.dataTooNew,
    DatabaseMigrationException() => StartupError.upgradeFailed,
    _ => StartupError.unknown,
  },
  details: '$error',
  appearance: AppearanceSettings.read(prefs),
);

/// Holds the open storage, and restarts the app on it: see [restartProvider].
class _AppRoot extends StatefulWidget {
  const _AppRoot({
    required this.storage,
    required this.prefs,
    required this.support,
  });

  final _Storage storage;
  final DevicePreferences prefs;
  final String support;

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  late _Storage _storage = widget.storage;
  var _generation = 0;
  var _restarting = false;
  Object? _error;

  Future<void> _restart(void Function(String support) change) async {
    // Tear the app down first, so nothing still reads the old database.
    setState(() => _restarting = true);
    await WidgetsBinding.instance.endOfFrame;
    await _storage.database.close();
    try {
      change(widget.support);
      final storage = await _openStorage(widget.support);
      setState(() {
        _storage = storage;
        _generation++;
        _restarting = false;
      });
    } catch (error, stackTrace) {
      _log.shout('Could not reopen storage', error, stackTrace);
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) return _errorApp(error, widget.prefs);
    if (_restarting) {
      final appearance = AppearanceSettings.read(widget.prefs);
      return MaterialApp(
        theme: appearance.theme,
        darkTheme: appearance.darkTheme,
        themeMode: appearance.themeMode,
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    return ProviderScope(
      // A new scope, so every provider starts over on the new storage.
      key: ValueKey(_generation),
      overrides: [
        databaseProvider.overrideWithValue(_storage.database),
        mediaStoreProvider.overrideWithValue(_storage.media),
        devicePreferencesProvider.overrideWithValue(widget.prefs),
        restartProvider.overrideWithValue(_restart),
      ],
      child: const MemukiApp(),
    );
  }
}

/// The device's preferences, or empty ones held in memory when the platform
/// store cannot be opened, so the app still starts.
Future<DevicePreferences> _openPreferences() async {
  try {
    return await SharedDevicePreferences.open();
  } catch (error, stackTrace) {
    _log.warning('Could not open device preferences', error, stackTrace);
    return MemoryDevicePreferences();
  }
}

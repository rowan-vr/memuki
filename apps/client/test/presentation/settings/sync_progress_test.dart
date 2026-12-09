import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/settings/sync_account_sections.dart';
import 'package:memuki/sync/sync_engine.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  SyncStatus at(SyncPhase phase, [int done = 0, int total = 0]) =>
      SyncStatus(running: true, phase: phase, done: done, total: total);

  test('syncing data and syncing media are told apart', () {
    expect(syncRunningText(l10n, at(SyncPhase.uploading)), 'Syncing…');
    expect(syncRunningText(l10n, at(SyncPhase.scheduling)), 'Syncing…');
    for (final phase in SyncPhase.values.where((p) => p.media)) {
      expect(syncRunningText(l10n, at(phase)), 'Syncing media…');
    }
  });

  test('says what the media step is doing', () {
    expect(
      syncProgressText(l10n, at(SyncPhase.mediaChecking)),
      'Checking for changes',
    );
    expect(
      syncProgressText(l10n, at(SyncPhase.mediaRemoving, 0, 3)),
      'Removing 3',
    );
    expect(
      syncProgressText(l10n, at(SyncPhase.mediaUploading, 1, 4)),
      'Uploading 1 / 4',
    );
    expect(
      syncProgressText(l10n, at(SyncPhase.mediaDownloading, 2, 5)),
      'Downloading 2 / 5',
    );
  });
}

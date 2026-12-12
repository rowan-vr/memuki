import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../core/channel.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/backup_service.dart';
import '../../storage/providers.dart';
import '../components/dialogs.dart';
import '../components/icon_badge.dart';
import '../components/icons.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../shell/native_dialogs.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

final _log = Logger('memuki.backup');

/// Backs up everything to a zip in a folder the user picks, then says what
/// it holds. The backup is checked before it is reported as saved. Completes
/// with whether it was saved.
// shortcut: a folder, not a save dialog, because file_picker's saveFile
// holds the whole file in memory; revisit for mobile (Phase 8).
Future<bool> backUp(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final folder = (await FilePicker.pickDirectory(
    dialogTitle: l10n.backupChooseFolder,
  ))?.toFilePath();
  if (folder == null || !context.mounted) return false;
  final stamp = DateFormat('yyyy-MM-dd-HHmm').format(DateTime.now());
  final target = p.join(folder, 'memuki-backup-$stamp.$backupExtension');
  final db = ref.read(databaseProvider);
  final summary = await _busy(context, l10n.backupWorking, (progress) async {
    final support = await appSupportDirectory();
    return createBackup(
      db,
      mediaRoot: p.join(support.path, 'media'),
      target: target,
      onProgress: progress,
    );
  });
  if (summary == null) return false;
  if (!context.mounted) return true;
  await showDetails(
    context,
    title: l10n.backupSaved,
    close: l10n.backupFinish,
    body: _Saved(summary: summary, path: target),
  );
  return true;
}

/// Checks a backup the user picks, asks to confirm, and sets it to replace
/// everything on the next start.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const [backupExtension],
  );
  final path = files.firstOrNull?.path;
  if (path == null || !context.mounted) return;
  final support = (await appSupportDirectory()).path;
  final schema = ref.read(databaseProvider).schemaVersion;
  if (!context.mounted) return;
  final summary = await _busy(
    context,
    l10n.restoreChecking,
    (progress) => stageRestore(
      path,
      support: support,
      supportedSchema: schema,
      onProgress: progress,
    ),
  );
  if (summary == null || !context.mounted) return;

  final when = DateFormat.yMMMd(l10n.localeName)
      .add_jm()
      .format(summary.createdAt.toLocal());
  final ok = await confirm(
    context,
    title: l10n.restoreConfirmTitle,
    message:
        '${l10n.restoreMadeOn(when)} ${_contents(l10n, summary)}\n\n'
        '${l10n.restoreConfirmMessage}',
    confirm: l10n.restoreConfirm,
  );
  if (!ok) {
    await cancelRestore(support);
    return;
  }
  final restart = ref.read(restartProvider);
  await confirmRestore(support);
  // Reopening applies the confirmed restore.
  await restart((_) {});
}

/// Asks to confirm, then deletes everything and starts Memuki over empty.
/// With Back up first, deletes only once the backup is saved.
Future<void> confirmDeleteAll(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final restart = ref.read(restartProvider);
  final choice = await confirmOr(
    context,
    title: l10n.deleteAllTitle,
    message: l10n.deleteAllMessage,
    confirm: l10n.deleteAllBackUpFirst,
    alternative: l10n.deleteAllConfirm,
    alternativeDestructive: true,
    warning: l10n.deleteAllWarning,
  );
  if (choice == null || !context.mounted) return;
  if (choice && !await backUp(context, ref)) return;
  await restart(deleteAllData);
}

String _contents(AppLocalizations l10n, BackupSummary s) =>
    l10n.backupContents(s.notes, s.reviews, s.mediaFiles, s.collections);

String _step(AppLocalizations l10n, BackupProgress progress) =>
    switch (progress.phase) {
      BackupPhase.snapshot => l10n.backupPhaseSnapshot,
      BackupPhase.media => l10n.backupPhaseMedia(progress.done, progress.total),
      BackupPhase.verify => l10n.backupPhaseVerify(
        progress.done,
        progress.total,
      ),
      BackupPhase.database => l10n.backupPhaseDatabase,
    };

/// Runs [work] behind a dialog that cannot be closed, with [label] over the
/// step [work] reports. Shows the error and completes with null if it fails.
Future<T?> _busy<T>(
  BuildContext context,
  String label,
  Future<T> Function(void Function(BackupProgress) progress) work,
) async {
  final l10n = AppLocalizations.of(context);
  if (NativeDialogs.use(context)) {
    NativeDialogs.progress(context, label, '');
    try {
      return await work((now) {
        if (!context.mounted) return;
        NativeDialogs.progress(
          context,
          label,
          _step(l10n, now),
          now.total > 0 ? now.done / now.total : null,
        );
      });
    } on Object catch (error) {
      NativeDialogs.dismiss();
      if (context.mounted) await _failed(context, error);
      return null;
    } finally {
      NativeDialogs.dismiss();
    }
  }
  // showDialog uses the root navigator, not the page's one in the shell.
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<BackupProgress?>(null);
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: Dialog(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: ValueListenableBuilder(
            valueListenable: progress,
            // Fixed width, so the dialog does not resize as the step
            // text changes.
            builder: (context, now, _) => SizedBox(
              width: MediaQuery.textScalerOf(context).scale(360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(label, style: context.type.body),
                  const SizedBox(height: Spacing.xs),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      now == null ? '' : _step(l10n, now),
                      style: context.type.caption.copyWith(
                        color: context.colors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  LinearProgressIndicator(
                    value: now != null && now.total > 0
                        ? now.done / now.total
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // Disposed once the dialog is gone, as it listens until then.
  unawaited(dialog.whenComplete(progress.dispose));
  try {
    final result = await work((p) => progress.value = p);
    navigator.pop();
    return result;
  } on Object catch (error) {
    navigator.pop();
    if (context.mounted) await _failed(context, error);
    return null;
  }
}

Future<void> _failed(BuildContext context, Object error) => showDetails(
  context,
  title: AppLocalizations.of(context).backupFailed,
  body: _Body([
    switch (error) {
      BackupException(:final message) => message,
      _ => '$error'.split('\n').first,
    },
  ]),
);

/// Shows [path] in the system file manager. Failures are only logged: the
/// path is on screen anyway.
Future<void> _reveal(String path) async {
  try {
    // Each desktop has its own command; no package needed for three.
    if (Platform.isMacOS) {
      await Process.start('open', ['-R', path]);
    } else if (Platform.isWindows) {
      await Process.start('explorer', ['/select,', path]);
    } else {
      await Process.start('xdg-open', [p.dirname(path)]);
    }
  } on ProcessException catch (e) {
    _log.warning('Could not open the file manager', e);
  }
}

/// What a saved backup holds, and where it is.
class _Saved extends StatelessWidget {
  const _Saved({required this.summary, required this.path});

  final BackupSummary summary;
  final String path;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final muted = context.type.caption.copyWith(color: colors.textMuted);
    final size = File(path).lengthSync() / 1e6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _contents(l10n, summary),
          style: context.type.body.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        Pressable(
          onPressed: () => _reveal(path),
          borderRadius: BorderRadius.circular(Radii.md),
          semanticLabel: l10n.backupShowFile,
          builder: (context, state) => Panel(
            child: Row(
              children: [
                IconBadge(icon: MemukiIcons.history, tone: colors.accent),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.basename(path),
                        style: context.type.bodyStrong,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${l10n.importFileSize(size)} · ${p.dirname(path)}',
                        style: muted,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Icon(
                  MemukiIcons.forward,
                  size: 18,
                  color: state.hovered || state.focused
                      ? colors.text
                      : colors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (summary.missingMedia > 0) ...[
          const SizedBox(height: Spacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(MemukiIcons.warning, size: 16, color: colors.textMuted),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  l10n.backupMissingMedia(summary.missingMedia),
                  style: muted,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Spacing.sm,
    children: [
      for (final line in lines)
        Text(
          line,
          style: context.type.body.copyWith(color: context.colors.textMuted),
        ),
    ],
  );
}

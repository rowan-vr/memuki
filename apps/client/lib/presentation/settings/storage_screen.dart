import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../services/storage_usage_service.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/indicators.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../theme/spacing.dart';
import 'sync_account_sections.dart' show sizeText;

final _log = Logger('settings.storage');

/// What uses space on this device: the database, media per collection and
/// deck, copies left by upgrades and restores, and media nothing uses.
class StorageScreen extends ConsumerStatefulWidget {
  const StorageScreen({super.key});

  @override
  ConsumerState<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends ConsumerState<StorageScreen> {
  StorageUsage? _usage;

  /// An action is running: its buttons are off until it is done.
  bool _busy = false;

  StorageUsageService get _service => ref.read(storageUsageServiceProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final usage = await _service.usage();
    if (mounted) setState(() => _usage = usage);
  }

  /// Runs [action], then reads the usage again unless [reload] is false.
  Future<void> _attempt(
    Future<void> Function() action, {
    bool reload = true,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      if (reload) await _load();
    } on Exception catch (e, s) {
      _log.warning('storage action failed', e, s);
      if (mounted) {
        showNotice(context, AppLocalizations.of(context).storageActionFailed);
      }
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeLeftovers(StorageUsage usage) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.storageRemoveLeftoversTitle,
      message: l10n.storageRemoveLeftoversBody,
      confirm: l10n.storageRemove,
    )) {
      return;
    }
    await _attempt(reload: false, () async {
      await _service.removeLeftovers(usage.leftovers);
      // Nothing else changed: no need to measure everything again.
      if (mounted) {
        setState(
          () => _usage = (
            databaseBytes: usage.databaseBytes,
            mediaBytes: usage.mediaBytes,
            leftovers: const [],
            leftoverBytes: 0,
            collections: usage.collections,
          ),
        );
      }
    });
  }

  Future<void> _deleteUnused(CollectionMedia collection) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.storageDeleteUnusedTitle(collection.unused.length),
      message: l10n.storageDeleteUnusedBody,
      confirm: l10n.storageCleanUp,
    )) {
      return;
    }
    await _attempt(() async {
      final deleted = await _service.deleteUnused(collection.id);
      if (mounted) {
        showNotice(
          context,
          AppLocalizations.of(context).storageDeletedUnused(deleted),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final usage = _usage;
    return Screen(
      maxWidth: PageWidth.standard,
      title: l10n.settingsStorage,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          PageWidth(
            maxWidth: PageWidth.standard,
            child: usage == null
                ? const Skeleton(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBar(width: 0.3, height: 14),
                        SizedBox(height: Spacing.md),
                        SkeletonBar(width: 1, height: 120),
                      ],
                    ),
                  )
                : Entrance(child: _content(l10n, usage)),
          ),
        ],
      ),
    );
  }

  Widget _content(AppLocalizations l10n, StorageUsage usage) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionHeader(title: l10n.settingsThisDevice),
      RowGroup(
        children: [
          ListRow(
            title: l10n.storageDatabase,
            subtitle: l10n.storageDatabaseDetail,
            trailing: Text(sizeText(l10n, usage.databaseBytes)),
          ),
          ListRow(
            title: l10n.storageMedia,
            trailing: Text(sizeText(l10n, usage.mediaBytes)),
          ),
          if (usage.leftovers.isNotEmpty)
            ListRow(
              title: l10n.storageLeftovers,
              subtitle: l10n.storageLeftoversDetail(
                sizeText(l10n, usage.leftoverBytes),
              ),
              trailing: Button(
                label: l10n.storageRemove,
                kind: ButtonKind.secondary,
                onPressed: _busy ? null : () => _removeLeftovers(usage),
              ),
            ),
        ],
      ),
      for (final c in usage.collections) ...[
        const SizedBox(height: Spacing.xl),
        SectionHeader(title: l10n.settingsCollectionGroup(c.name)),
        RowGroup(
          children: [
            ListRow(
              title: l10n.storageAllMedia,
              subtitle: l10n.storageFiles(c.files),
              trailing: Text(sizeText(l10n, c.bytes)),
            ),
            for (final d in c.decks)
              ListRow(
                title: d.name,
                subtitle: d.shared
                    ? l10n.storageFilesShared(d.files)
                    : l10n.storageFiles(d.files),
                trailing: Text(sizeText(l10n, d.bytes)),
              ),
            if (c.unused.isNotEmpty)
              ListRow(
                title: l10n.storageUnused,
                subtitle: l10n.storageUnusedDetail(
                  c.unused.length,
                  sizeText(l10n, c.unusedBytes),
                ),
                trailing: Button(
                  label: l10n.storageCleanUp,
                  kind: ButtonKind.secondary,
                  onPressed: _busy ? null : () => _deleteUnused(c),
                ),
              ),
          ],
        ),
      ],
    ],
  );
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../sync/sync_account.dart';
import '../components/animations.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../developer/developer_tools_provider.dart';
import '../import/anki_import_dialog.dart';
import '../note_types/note_types_screen.dart';
import '../presets/presets_screen.dart';
import '../routing/router.dart';
import '../shell/native_tab_bar.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/spacing.dart';
import 'appearance_settings.dart';
import 'backup_actions.dart';
import 'review_shortcuts.dart';
import 'sync_screen.dart';

/// The release version, passed by release-client.yml with
/// `--dart-define=MEMUKI_VERSION=<version>`; `dev` for other builds.
const appVersion = String.fromEnvironment(
  'MEMUKI_VERSION',
  defaultValue: 'dev',
);

/// The settings: those kept on this device, then those of the collection
/// being worked on, each opening its page, and the app's version.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final mode = switch (ref.watch(appearanceProvider).mode) {
      ModeChoice.system => l10n.settingsModeSystem,
      ModeChoice.light => l10n.settingsModeLight,
      ModeChoice.dark => l10n.settingsModeDark,
      ModeChoice.sepia => l10n.settingsModeSepia,
      ModeChoice.highContrast => l10n.settingsModeContrast,
    };
    final active = ref.watch(activeCollectionProvider(l10n)).value;
    final collection = ref
        .watch(collectionsProvider)
        .value
        ?.where((c) => c.id == active)
        .firstOrNull;
    final noteTypes = active == null
        ? null
        : ref.watch(noteTypesProvider(active)).value?.length;
    final presets = active == null
        ? null
        : ref.watch(presetsProvider(active)).value?.all.length;
    final muted = context.colors.textMuted;
    final sync = ref.watch(syncAccountProvider);
    return Screen(
      maxWidth: PageWidth.standard,
      title: l10n.navSettings,
      scrollsUnderBars: true,
      body: ListView(
        padding: pagePadding(context),
        children: [
          PageWidth(
            maxWidth: PageWidth.standard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(title: l10n.settingsThisDevice),
                Entrance(
                  child: RowGroup(
                    children: [
                      ListRow(
                        leading: Icon(MemukiIcons.appearance, color: muted),
                        title: l10n.settingsAppearance,
                        subtitle: mode,
                        onTap: () => const AppearanceRoute().go(context),
                      ),
                      if (showShortcutKeys)
                        ListRow(
                          leading: Icon(MemukiIcons.typedAnswer, color: muted),
                          title: l10n.settingsShortcuts,
                          subtitle: l10n.settingsShortcutsDetail,
                          onTap: () => const ShortcutsRoute().go(context),
                        ),
                      if (!kIsWeb)
                        ListRow(
                          leading: Icon(MemukiIcons.storage, color: muted),
                          title: l10n.settingsStorage,
                          subtitle: l10n.settingsStorageDetail,
                          onTap: () => const StorageRoute().go(context),
                        ),
                    ],
                  ),
                ),
                if (collection != null) ...[
                  const SizedBox(height: Spacing.xl),
                  SectionHeader(
                    title: l10n.settingsCollectionGroup(collection.name),
                  ),
                  Entrance(
                    index: 1,
                    child: RowGroup(
                      children: [
                        ListRow(
                          leading: Icon(MemukiIcons.library, color: muted),
                          title: l10n.settingsNoteTypes,
                          subtitle: switch (noteTypes) {
                            final n? => l10n.settingsNoteTypesCount(n),
                            null => null,
                          },
                          onTap: () => const NoteTypesRoute().go(context),
                        ),
                        ListRow(
                          leading: Icon(MemukiIcons.study, color: muted),
                          title: l10n.settingsPresets,
                          subtitle: switch (presets) {
                            final n? => l10n.settingsPresetsCount(n),
                            null => null,
                          },
                          onTap: () => const PresetsRoute().go(context),
                        ),
                        ListRow(
                          leading: Icon(MemukiIcons.lightTheme, color: muted),
                          title: l10n.settingsDayStart,
                          subtitle: _hour(context, collection.dayStart),
                          onTap: () => _pickDayStart(context, ref, collection),
                        ),
                        ListRow(
                          leading: Icon(MemukiIcons.moveToDeck, color: muted),
                          title: l10n.importAnki,
                          subtitle: l10n.importAnkiDetail,
                          onTap: () => showAnkiImport(context),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: Spacing.xl),
                SectionHeader(title: l10n.settingsSyncGroup),
                Entrance(
                  index: 2,
                  child: RowGroup(
                    children: [
                      ListRow(
                        leading: Icon(MemukiIcons.sync, color: muted),
                        title: l10n.settingsSync,
                        subtitle: sync == null
                            ? l10n.settingsSyncSignedOut
                            : l10n.settingsSyncSignedIn(
                                serverName(sync.server),
                              ),
                        onTap: () => const SyncRoute().go(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                SectionHeader(title: l10n.settingsBackupGroup),
                Entrance(
                  index: 3,
                  child: RowGroup(
                    children: [
                      ListRow(
                        leading: Icon(MemukiIcons.history, color: muted),
                        title: l10n.backupAction,
                        subtitle: l10n.backupActionDetail,
                        onTap: () => backUp(context, ref),
                      ),
                      ListRow(
                        leading: Icon(MemukiIcons.undo, color: muted),
                        title: l10n.restoreAction,
                        subtitle: l10n.restoreActionDetail,
                        onTap: () => restoreBackup(context, ref),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                SectionHeader(title: l10n.settingsAboutGroup),
                Entrance(
                  index: 4,
                  child: RowGroup(
                    children: [
                      for (final (icon, title, uri) in [
                        (
                          MemukiIcons.privacy,
                          l10n.settingsPrivacy,
                          privacyPolicy,
                        ),
                        (MemukiIcons.terms, l10n.settingsTerms, termsOfService),
                        (
                          MemukiIcons.support,
                          l10n.settingsSupport,
                          supportEmail,
                        ),
                      ])
                        ListRow(
                          leading: Icon(icon, color: muted),
                          title: title,
                          onTap: () => ref.read(openBrowserProvider)(uri),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                SectionHeader(title: l10n.settingsDangerGroup),
                Entrance(
                  index: 5,
                  child: RowGroup(
                    children: [
                      ListRow(
                        leading: Icon(
                          MemukiIcons.delete,
                          color: context.colors.danger,
                        ),
                        title: l10n.deleteAllAction,
                        subtitle: l10n.deleteAllDetail,
                        onTap: () => confirmDeleteAll(context, ref),
                      ),
                    ],
                  ),
                ),
                // Phones' tab bars have no room for Developer (see AppShell).
                if (ref.watch(developerToolsProvider) &&
                    NativeTabBar.supported &&
                    WindowSize.of(context) == WindowSize.compact) ...[
                  const SizedBox(height: Spacing.xl),
                  RowGroup(
                    children: [
                      ListRow(
                        leading: Icon(MemukiIcons.developer, color: muted),
                        title: 'Developer',
                        onTap: () => const DeveloperRoute().go(context),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: Spacing.xl),
                SelectableText(
                  l10n.settingsVersion(appVersion),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// [time] after midnight as a time of day in the user's format.
  static String _hour(BuildContext context, Duration time) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay(hour: time.inHours, minute: time.inMinutes % 60),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  Future<void> _pickDayStart(
    BuildContext context,
    WidgetRef ref,
    Collection collection,
  ) async {
    final l10n = AppLocalizations.of(context);
    final picked = await choose<Duration>(
      context,
      title: l10n.settingsDayStart,
      choices: [
        for (var h = 0; h < 24; h++)
          Choice(Duration(hours: h), _hour(context, Duration(hours: h))),
      ],
    );
    if (picked == null || picked.value == collection.dayStart) return;
    await ref
        .read(collectionRepositoryProvider)
        .updateCollection(collection.copyWith(dayStart: picked.value));
  }
}

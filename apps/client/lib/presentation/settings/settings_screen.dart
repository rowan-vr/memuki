import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/animations.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import 'appearance_settings.dart';

/// The settings, grouped into pages.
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
    };
    final active = ref.watch(activeCollectionProvider(l10n)).value;
    final collection = ref
        .watch(collectionsProvider)
        .value
        ?.where((c) => c.id == active)
        .firstOrNull;
    return Screen(
      title: l10n.navSettings,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Entrance(
                child: RowGroup(
                  children: [
                    ListRow(
                      leading: Icon(
                        MemukiIcons.appearance,
                        color: context.colors.textMuted,
                      ),
                      title: l10n.settingsAppearance,
                      subtitle: mode,
                      onTap: () => const AppearanceRoute().go(context),
                    ),
                    ListRow(
                      leading: Icon(
                        MemukiIcons.typedAnswer,
                        color: context.colors.textMuted,
                      ),
                      title: l10n.settingsShortcuts,
                      onTap: () => const ShortcutsRoute().go(context),
                    ),
                    ListRow(
                      leading: Icon(
                        MemukiIcons.library,
                        color: context.colors.textMuted,
                      ),
                      title: l10n.settingsNoteTypes,
                      onTap: () => const NoteTypesRoute().go(context),
                    ),
                    ListRow(
                      leading: Icon(
                        MemukiIcons.study,
                        color: context.colors.textMuted,
                      ),
                      title: l10n.settingsPresets,
                      onTap: () => const PresetsRoute().go(context),
                    ),
                    if (collection != null)
                      ListRow(
                        leading: Icon(
                          MemukiIcons.lightTheme,
                          color: context.colors.textMuted,
                        ),
                        title: l10n.settingsDayStart,
                        subtitle: l10n.settingsDayStartValue(
                          _hour(context, collection.dayStart),
                          collection.name,
                        ),
                        onTap: () => _pickDayStart(context, ref, collection),
                      ),
                  ],
                ),
              ),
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

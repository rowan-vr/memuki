import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/preset.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';

/// The presets of a collection, by name, and which is its default, as they
/// change.
final presetsProvider = StreamProvider.autoDispose
    .family<({List<Preset> all, PresetId defaultId}), CollectionId>((
      ref,
      collection,
    ) async* {
      final db = ref.watch(databaseProvider);
      final repo = ref.watch(presetRepositoryProvider);
      Future<({List<Preset> all, PresetId defaultId})> read() async => (
        all: await repo.presets(collection),
        defaultId: (await repo.defaultPreset(collection)).id,
      );
      yield await read();
      await for (final _ in db.tableUpdates(
        TableUpdateQuery.onAllTables([db.presets, db.presetVersions]),
      )) {
        yield await read();
      }
    });

/// Asks for a name and makes a preset with [settings], returning it.
Future<Preset?> createPreset(
  BuildContext context,
  WidgetRef ref,
  CollectionId collection,
  PresetVersion settings,
) async {
  final l10n = AppLocalizations.of(context);
  final name = await promptName(
    context,
    title: l10n.presetsNew,
    label: l10n.presetName,
    confirm: l10n.decksCreate,
  );
  if (name == null) return null;
  final preset = Preset(
    id: PresetId.generate(),
    collectionId: collection,
    name: name,
    version: settings.copyWith(id: PresetVersionId.generate()),
  );
  await ref.read(presetRepositoryProvider).createPreset(preset);
  return preset;
}

/// The study presets of the active collection, each with the decks that use
/// it, and a button to make one.
class PresetsScreen extends ConsumerWidget {
  const PresetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    final presets = collection == null
        ? null
        : ref.watch(presetsProvider(collection)).value;
    final decks = collection == null
        ? const <Deck>[]
        : ref.watch(decksProvider(collection)).value ?? const <Deck>[];
    return Screen(
      title: l10n.settingsPresets,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(640),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.presetsIntro,
                    style: context.type.body.copyWith(
                      color: context.colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (presets != null)
                    RowGroup(
                      children: [
                        for (final preset in presets.all)
                          ListRow(
                            title: preset.name,
                            // Decks follow the default unless they or a
                            // parent pick another, so it has no count.
                            subtitle: preset.id == presets.defaultId
                                ? l10n.presetDefault
                                : l10n.presetDeckCount(
                                    decks
                                        .where((d) => d.presetId == preset.id)
                                        .length,
                                  ),
                            onTap: () =>
                                PresetRoute(id: preset.id.value).go(context),
                          ),
                      ],
                    ),
                  const SizedBox(height: Spacing.md),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Button(
                      label: l10n.presetsNew,
                      icon: MemukiIcons.add,
                      onPressed: presets == null
                          ? null
                          : () async {
                              final base = presets.all.firstWhere(
                                (p) => p.id == presets.defaultId,
                              );
                              final made = await createPreset(
                                context,
                                ref,
                                collection!,
                                base.version,
                              );
                              if (made != null && context.mounted) {
                                PresetRoute(id: made.id.value).go(context);
                              }
                            },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

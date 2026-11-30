import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/content/content_parser.dart';
import '../../domain/content/mark_kinds.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/icons.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../note_types/note_types_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';

/// How many recent notes Home lists.
const _recentCount = 8;

/// The notes of a collection changed most recently, newest first.
final recentNotesProvider = StreamProvider.family<List<Note>, CollectionId>(
  (ref, collection) => ref
      .watch(noteRepositoryProvider)
      .watchRecentNotes(collection, _recentCount),
);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final collection = ref
        .watch(activeCollectionProvider(l10n.collectionDefaultName))
        .value;
    final recent = collection == null
        ? const <Note>[]
        : ref.watch(recentNotesProvider(collection)).value ?? const <Note>[];
    final types = collection == null
        ? const <NoteType>[]
        : ref.watch(noteTypesProvider(collection)).value ?? const <NoteType>[];
    return Screen(
      title: l10n.navHome,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Entrance(
                    child: Text(
                      l10n.homeWelcomeTitle,
                      style: context.type.title,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Entrance(
                    index: 1,
                    child: Text(
                      l10n.homeWelcomeBody,
                      style: context.type.body.copyWith(
                        color: context.colors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Button(
                      label: l10n.homeAddNote,
                      icon: MemukiIcons.add,
                      onPressed: () => const NewNoteRoute().go(context),
                    ),
                  ),
                  if (recent.isNotEmpty) ...[
                    const SizedBox(height: Spacing.xl),
                    SectionHeader(title: l10n.homeRecentNotes),
                    RowGroup(
                      children: [
                        for (final note in recent)
                          _NoteRow(
                            note: note,
                            type: types
                                .where((t) => t.id == note.noteTypeId)
                                .firstOrNull,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A note, named by the text of its first field that has some, opening it
/// in the note editor.
class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, required this.type});

  final Note note;
  final NoteType? type;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = [
      for (final field in type?.fields ?? const <FieldDefinition>[])
        MarkKinds.builtIn
            .plainText(parseContent(note.fields[field.id] ?? '').nodes)
            .trim()
            .replaceAll(RegExp(r'\s+'), ' '),
    ];
    return ListRow(
      title: texts.where((t) => t.isNotEmpty).firstOrNull ?? l10n.noteEmpty,
      subtitle: type?.name,
      onTap: () => NoteRoute(id: note.id.value).go(context),
    );
  }
}

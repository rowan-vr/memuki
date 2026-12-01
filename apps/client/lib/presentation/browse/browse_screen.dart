import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../domain/review.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/dialogs.dart';
import '../components/menu.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../note_types/note_types_screen.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

final browseNotesProvider = StreamProvider.autoDispose
    .family<List<BrowsedNote>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchNotes(query),
    );

final browseCardsProvider = StreamProvider.autoDispose
    .family<List<BrowsedCard>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchCards(query),
    );

final tagsProvider = StreamProvider.family<List<Tag>, CollectionId>(
  (ref, collection) => ref.watch(tagRepositoryProvider).watchTags(collection),
);

/// From this width, the selected note is edited beside the list.
const _sideBySideWidth = 960.0;
const _listWidth = 440.0;

/// Searches the notes or cards of the active collection by the text of their
/// fields, filtered by deck, note type, tag, and card state.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final _search = TextEditingController();
  final _editorDirty = ValueNotifier(false);
  bool _cards = false;
  DeckId? _deckId;
  NoteTypeId? _noteTypeId;
  TagId? _tagId;
  CardFilter? _cardFilter;
  NoteId? _selected;

  /// The rows last shown, kept while a changed query loads.
  List<Object> _shown = const [];

  @override
  void dispose() {
    _search.dispose();
    _editorDirty.dispose();
    super.dispose();
  }

  Future<void> _open(NoteId id, {required bool beside}) async {
    if (!beside) {
      BrowseNoteRoute(id: id.value).go(context);
      return;
    }
    if (id == _selected) return;
    if (_editorDirty.value) {
      final l10n = AppLocalizations.of(context);
      final discard = await confirm(
        context,
        title: l10n.noteTypeDiscardTitle,
        message: l10n.noteEditorDiscardBody,
        confirm: l10n.noteTypeDiscard,
      );
      if (!discard || !mounted) return;
    }
    _editorDirty.value = false;
    setState(() => _selected = id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    return Screen(
      title: l10n.navBrowse,
      body: collection == null
          ? const SizedBox.shrink()
          : LayoutBuilder(
              builder: (context, constraints) {
                final beside = constraints.maxWidth >= _sideBySideWidth;
                final list = _list(context, collection, beside: beside);
                if (!beside) return list;
                final selected = _selected;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: _listWidth, child: list),
                    VerticalDivider(width: 1, color: context.colors.border),
                    Expanded(
                      child: selected == null
                          ? Center(
                              child: Text(
                                l10n.browseSelect,
                                style: context.type.body.copyWith(
                                  color: context.colors.textMuted,
                                ),
                              ),
                            )
                          : NoteEditorScreen(
                              key: ValueKey(selected),
                              id: selected,
                              dirty: _editorDirty,
                              onDeleted: () => setState(() => _selected = null),
                            ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _list(
    BuildContext context,
    CollectionId collection, {
    required bool beside,
  }) {
    final l10n = AppLocalizations.of(context);
    final decks = ref.watch(decksProvider(collection)).value ?? const [];
    final types = ref.watch(noteTypesProvider(collection)).value ?? const [];
    final tags = ref.watch(tagsProvider(collection)).value ?? const [];
    final BrowseQuery query = (
      collectionId: collection,
      text: _search.text,
      deckId: _deckId,
      noteTypeId: _noteTypeId,
      tagId: _tagId,
      cardFilter: _cardFilter,
    );
    final unfiltered =
        query.text.trim().isEmpty &&
        _deckId == null &&
        _noteTypeId == null &&
        _tagId == null &&
        _cardFilter == null;
    final List<Object>? loaded = _cards
        ? ref.watch(browseCardsProvider(query)).value
        : ref.watch(browseNotesProvider(query)).value;
    final rows = _shown = loaded ?? _shown;

    final deckNames = _paths(
      decks,
      (d) => d.id,
      (d) => d.parentId,
      (d) => d.name,
    );
    final tagNames = _paths(
      tags,
      (t) => t.id,
      (t) => t.parentId,
      (t) => t.name,
    );
    final typesById = {for (final t in types) t.id: t};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextInput(
                controller: _search,
                label: l10n.browseSearch,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    label: l10n.browseShow,
                    child: SegmentedChoice<bool>(
                      choices: [
                        Choice(false, l10n.browseNotes),
                        Choice(true, l10n.browseCards),
                      ],
                      selected: _cards,
                      onSelected: (cards) => setState(() {
                        _cards = cards;
                        _shown = const [];
                      }),
                    ),
                  ),
                  MenuChip<DeckId?>(
                    semanticLabel: l10n.browseDeck,
                    choices: [
                      Choice(null, l10n.browseAllDecks),
                      for (final MapEntry(:key, :value) in deckNames.entries)
                        Choice(key, value),
                    ],
                    selected: _deckId,
                    onSelected: (id) => setState(() => _deckId = id),
                  ),
                  MenuChip<NoteTypeId?>(
                    semanticLabel: l10n.browseNoteType,
                    choices: [
                      Choice(null, l10n.browseAllNoteTypes),
                      for (final type in types) Choice(type.id, type.name),
                    ],
                    selected: _noteTypeId,
                    onSelected: (id) => setState(() => _noteTypeId = id),
                  ),
                  if (tags.isNotEmpty)
                    MenuChip<TagId?>(
                      semanticLabel: l10n.browseTag,
                      choices: [
                        Choice(null, l10n.browseAllTags),
                        for (final MapEntry(:key, :value) in tagNames.entries)
                          Choice(key, value),
                      ],
                      selected: _tagId,
                      onSelected: (id) => setState(() => _tagId = id),
                    ),
                  MenuChip<CardFilter?>(
                    semanticLabel: l10n.browseCardState,
                    choices: [
                      Choice(null, l10n.browseAnyState),
                      for (final filter in CardFilter.values)
                        Choice(filter, _filterLabel(l10n, filter)),
                    ],
                    selected: _cardFilter,
                    onSelected: (filter) =>
                        setState(() => _cardFilter = filter),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              if (loaded != null && rows.isNotEmpty)
                Text(
                  l10n.browseCount(rows.length),
                  style: context.type.caption.copyWith(
                    color: context.colors.textMuted,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: loaded != null && rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Text(
                    unfiltered ? l10n.browseEmpty : l10n.browseNoMatches,
                    style: context.type.body.copyWith(
                      color: context.colors.textMuted,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    0,
                    Spacing.md,
                    Spacing.lg,
                  ),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => switch (rows[i]) {
                    final BrowsedNote note => _Row(
                      key: ValueKey(note.id),
                      title: note.sortText,
                      subtitle: [
                        ?typesById[note.noteTypeId]?.name,
                        l10n.browseNoteCards(note.cardCount),
                      ].join(' · '),
                      selected: beside && note.id == _selected,
                      onTap: () => _open(note.id, beside: beside),
                    ),
                    final BrowsedCard card => _Row(
                      key: ValueKey(card.card.id),
                      title: card.sortText,
                      subtitle: [
                        ?_templateName(typesById, card),
                        ?deckNames[card.card.deckId],
                        _stateLabel(context, card),
                      ].join(' · '),
                      selected: beside && card.card.noteId == _selected,
                      onTap: () => _open(card.card.noteId, beside: beside),
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
        ),
      ],
    );
  }
}

/// Each item's name, prefixed with the names of those above it, in the
/// order of [items].
Map<I, String> _paths<T, I>(
  List<T> items,
  I Function(T) id,
  I? Function(T) parent,
  String Function(T) name,
) {
  final byId = {for (final item in items) id(item): item};
  String path(T item, int depth) => switch (parent(item)) {
    final p? when byId[p] != null && depth < 64 =>
      '${path(byId[p] as T, depth + 1)} › ${name(item)}',
    _ => name(item),
  };
  final paths = {for (final item in items) id(item): path(item, 0)};
  return Map.fromEntries(
    paths.entries.toList()..sort((a, b) => a.value.compareTo(b.value)),
  );
}

String? _templateName(Map<NoteTypeId, NoteType> types, BrowsedCard card) {
  final noteTypes = types.values.where(
    (t) => t.templates.any((s) => s.id == card.card.templateId),
  );
  final template = noteTypes.firstOrNull?.templates.firstWhere(
    (s) => s.id == card.card.templateId,
  );
  if (template == null) return null;
  return card.card.cloze > 0
      ? '${template.name} ${card.card.cloze}'
      : template.name;
}

String _filterLabel(AppLocalizations l10n, CardFilter filter) =>
    switch (filter) {
      CardFilter.newCards => l10n.cardStateNew,
      CardFilter.learning => l10n.cardStateLearning,
      CardFilter.review => l10n.cardStateReview,
      CardFilter.burned => l10n.cardStateBurned,
      CardFilter.suspended => l10n.cardStateSuspended,
      CardFilter.buried => l10n.cardStateBuried,
    };

String _stateLabel(BuildContext context, BrowsedCard card) {
  final l10n = AppLocalizations.of(context);
  if (card.card.suspended) return l10n.cardStateSuspended;
  if (card.card.buriedUntil?.isAfter(DateTime.now()) ?? false) {
    return l10n.cardStateBuried;
  }
  final state = switch (card.state) {
    StudyCardState.newCard => l10n.cardStateNew,
    StudyCardState.learning ||
    StudyCardState.relearning => l10n.cardStateLearning,
    StudyCardState.review => l10n.cardStateReview,
    StudyCardState.burned => l10n.cardStateBurned,
  };
  final due = card.due;
  if (due == null ||
      card.state == StudyCardState.newCard ||
      card.state == StudyCardState.burned) {
    return state;
  }
  final locale = Localizations.localeOf(context).toLanguageTag();
  return '$state · ${l10n.browseDue(DateFormat.yMMMd(locale).format(due.toLocal()))}';
}

/// A result row; the selected one is highlighted.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? context.colors.surfaceSunken : null,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: ListRow(
          title: title.trim().isEmpty ? l10n.browseUntitled : title.trim(),
          subtitle: subtitle,
          onTap: onTap,
        ),
      ),
    );
  }
}

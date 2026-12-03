import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/review.dart';
import '../../domain/study_card.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../scheduler/study_day.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/notice.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import 'review_history_dialog.dart';

/// What a selection of browser rows acts on, loaded once per selection:
/// its notes, every card it covers with its state, and the notes' tags.
/// Selected card rows cover just those cards; selected note rows cover
/// every card of each note. Both are deduplicated, so several cards of one
/// note count it once.
class SelectionTarget {
  SelectionTarget._({
    required this.cardRows,
    required this.notes,
    required this.cards,
    required this.tags,
  });

  /// Whether the rows were cards rather than notes.
  final bool cardRows;
  final Set<NoteId> notes;
  final List<({StudyCard card, StudyCardState state})> cards;

  /// The tags of each note that has any.
  final Map<NoteId, Set<TagId>> tags;

  /// Loads what [rows], [BrowsedNote]s or [BrowsedCard]s, act on.
  static Future<SelectionTarget> load(WidgetRef ref, List<Object> rows) async {
    final cardRows = rows.isNotEmpty && rows.first is BrowsedCard;
    final notes = <NoteId>{};
    final cards = <({StudyCard card, StudyCardState state})>[];
    if (cardRows) {
      for (final row in rows.cast<BrowsedCard>()) {
        notes.add(row.card.noteId);
        cards.add((card: row.card, state: row.state));
      }
    } else {
      // A note row has its cards' states but not their IDs, so its cards
      // are matched to them by template and cloze number.
      final states = <(NoteId, StudyCardTemplateId, int), StudyCardState>{};
      for (final row in rows.cast<BrowsedNote>()) {
        notes.add(row.id);
        for (final c in row.cards) {
          states[(row.id, c.template, c.cloze)] = c.state;
        }
      }
      for (final card
          in await ref.read(studyCardRepositoryProvider).cardsOfNotes(notes)) {
        cards.add((
          card: card,
          state:
              states[(card.noteId, card.templateId, card.cloze)] ??
              StudyCardState.newCard,
        ));
      }
    }
    return SelectionTarget._(
      cardRows: cardRows,
      notes: notes,
      cards: cards,
      tags: await ref.read(noteRepositoryProvider).tagsOfNotes(notes),
    );
  }
}

/// The groups actions are listed in, divided from each other.
enum SelectionActionGroup { study, organise, destructive }

/// One action on a selection, as the context menu and the selection panel
/// both list it.
class SelectionAction {
  const SelectionAction({
    required this.group,
    required this.label,
    required this.icon,
    required this.run,
    this.description,
    this.destructive = false,
  });

  final SelectionActionGroup group;

  /// Says what it acts on, e.g. "Suspend 3 cards".
  final String label;
  final IconData icon;
  final VoidCallback run;

  /// What it does, for actions that may be unfamiliar.
  final String? description;
  final bool destructive;

  MenuItem menuItem({bool describe = false}) => MenuItem(
    label: label,
    icon: icon,
    description: describe ? description : null,
    destructive: destructive,
    onPressed: run,
  );
}

/// The browser's actions on a [target]: suspending, burying, and burning
/// its cards, moving them to a deck, tagging its notes, and deleting its
/// notes. An action is offered only while it would change something, so a
/// mix of states offers both ways, e.g. Suspend and Unsuspend. Each
/// confirms first where it is hard to take back, and reports what it did
/// with Undo where it can be undone.
///
/// Shared by every list that selects notes or cards: the browser's table,
/// Basic's list and grid, and selection on touch screens.
class SelectionActions {
  SelectionActions({
    required this.context,
    required this.ref,
    required this.collectionId,
    required this.target,
    required this.decks,
    required this.tags,
    required this.onDeleted,
  });

  final BuildContext context;
  final WidgetRef ref;
  final CollectionId collectionId;
  final SelectionTarget target;

  /// The collection's decks and tags in tree order, with their depth.
  final List<(Deck, int)> decks;
  final List<(Tag, int)> tags;

  /// Called once the target's notes are deleted.
  final VoidCallback onDeleted;

  AppLocalizations get _l10n => AppLocalizations.of(context);

  /// What the target is, e.g. "3 notes · 5 cards".
  String get summary {
    final l10n = _l10n;
    final notes = l10n.browseNoteCount(target.notes.length);
    final cards = l10n.browseCardCount(target.cards.length);
    return target.cardRows ? '$cards · $notes' : '$notes · $cards';
  }

  /// What the selection covers besides its rows: the cards of selected
  /// notes, or the notes of selected cards.
  String get covered => target.cardRows
      ? _l10n.browseFromNotes(target.notes.length)
      : _l10n.browseCardCount(target.cards.length);

  /// The heading of a group, saying what its actions act on. Deleting
  /// stands alone under its line, without one.
  String? groupTitle(SelectionActionGroup group) => switch (group) {
    SelectionActionGroup.study =>
      target.cardRows ? _l10n.browseGroupStudy : _l10n.browseGroupStudyAll,
    SelectionActionGroup.organise => _l10n.browseGroupOrganise,
    SelectionActionGroup.destructive => null,
  };

  List<SelectionAction> actions() {
    final l10n = _l10n;
    final now = DateTime.now().toUtc();
    bool buried(StudyCard c) => c.buriedUntil?.isAfter(now) ?? false;
    final cards = target.cards;
    final suspended = [
      for (final c in cards)
        if (c.card.suspended) c.card,
    ];
    final active = [
      for (final c in cards)
        if (!c.card.suspended) c.card,
    ];
    final buriedNow = [
      for (final c in cards)
        if (buried(c.card)) c.card,
    ];
    final unburied = [
      for (final c in cards)
        if (!buried(c.card)) c.card,
    ];
    final burned = [
      for (final c in cards)
        if (c.state == StudyCardState.burned) c.card,
    ];
    final unburned = [
      for (final c in cards)
        if (c.state != StudyCardState.burned) c.card,
    ];
    final inDecks = {for (final c in cards) c.card.deckId};
    final notes = target.notes.length;
    return [
      if (active.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseSuspendCards(active.length),
          description: l10n.browseSuspendHint,
          icon: MemukiIcons.suspend,
          run: () => _suspend(active, true),
        ),
      if (suspended.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseUnsuspendCards(suspended.length),
          description: l10n.browseUnsuspendHint,
          icon: MemukiIcons.unsuspend,
          run: () => _suspend(suspended, false),
        ),
      if (unburied.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseBuryCards(unburied.length),
          description: l10n.browseBuryHint,
          icon: MemukiIcons.bury,
          run: () => _bury(unburied, true),
        ),
      if (buriedNow.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseUnburyCards(buriedNow.length),
          description: l10n.browseUnburyHint,
          icon: MemukiIcons.unbury,
          run: () => _bury(buriedNow, false),
        ),
      if (unburned.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseBurnCards(unburned.length),
          description: l10n.browseBurnHint,
          icon: MemukiIcons.burned,
          run: () => _burn(unburned, true),
        ),
      if (burned.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseUnburnCards(burned.length),
          description: l10n.browseUnburnHint,
          icon: MemukiIcons.unburn,
          run: () => _burn(burned, false),
        ),
      if (target.cardRows && cards.length == 1)
        SelectionAction(
          group: SelectionActionGroup.study,
          label: l10n.browseReviewHistory,
          icon: MemukiIcons.history,
          run: () => showReviewHistory(context, ref, cards.single.card.id),
        ),
      if (cards.isNotEmpty && (decks.length > 1 || inDecks.length > 1))
        SelectionAction(
          group: SelectionActionGroup.organise,
          label: l10n.browseMoveCards(cards.length),
          icon: MemukiIcons.moveToDeck,
          run: _move,
        ),
      SelectionAction(
        group: SelectionActionGroup.organise,
        label: l10n.browseAddTagNotes(notes),
        icon: MemukiIcons.addTag,
        run: _addTag,
      ),
      if (target.tags.isNotEmpty)
        SelectionAction(
          group: SelectionActionGroup.organise,
          label: l10n.browseRemoveTagNotes(notes),
          icon: MemukiIcons.removeTag,
          run: _removeTag,
        ),
      SelectionAction(
        group: SelectionActionGroup.destructive,
        label: l10n.browseDeleteNotes(notes),
        description: l10n.browseDeleteHint,
        icon: MemukiIcons.delete,
        destructive: true,
        run: _delete,
      ),
    ];
  }

  /// The actions as a context menu: the target's size over them when it is
  /// more than one row, and a line between groups.
  List<MenuItem> menuItems({required bool several}) {
    final items = <MenuItem>[if (several) MenuItem.heading(summary)];
    SelectionActionGroup? group;
    for (final action in actions()) {
      if (group != null && action.group != group) {
        items.add(const MenuItem.separator());
      }
      group = action.group;
      items.add(action.menuItem());
    }
    return items;
  }

  /// Reports [message] with Undo running [undo], once [undo] can be run.
  void _done(String message, Future<void> Function()? undo) {
    if (!context.mounted) return;
    showNotice(
      context,
      message,
      onUndo: undo == null
          ? null
          : () async {
              await undo();
              if (context.mounted) showNotice(context, _l10n.browseUndone);
            },
    );
  }

  Future<void> _suspend(List<StudyCard> cards, bool suspend) async {
    final l10n = _l10n;
    final repo = ref.read(studyCardRepositoryProvider);
    final ids = [for (final c in cards) c.id];
    await repo.setSuspended(ids, suspend);
    _done(
      suspend
          ? l10n.browseSuspendedCards(ids.length)
          : l10n.browseUnsuspendedCards(ids.length),
      () => repo.setSuspended(ids, !suspend),
    );
  }

  /// Buries until the next study day starts, as the collection counts days.
  /// Undoing gives each card back the burial it had.
  Future<void> _bury(List<StudyCard> cards, bool bury) async {
    final l10n = _l10n;
    final repo = ref.read(studyCardRepositoryProvider);
    DateTime? until;
    if (bury) {
      final collection = await ref
          .read(collectionRepositoryProvider)
          .collection(collectionId);
      final now = DateTime.now();
      until = StudyDay(
        utcOffset: now.timeZoneOffset,
        start: collection?.dayStart ?? StudyDay.defaultStart,
      ).startAfter(now.toUtc(), 1);
    }
    await repo.setBuriedUntil([for (final c in cards) c.id], until);
    _done(
      bury
          ? l10n.browseBuriedCards(cards.length)
          : l10n.browseUnburiedCards(cards.length),
      () async {
        final before = <DateTime?, List<StudyCardId>>{};
        for (final c in cards) {
          (before[c.buriedUntil] ??= []).add(c.id);
        }
        for (final MapEntry(key: until, value: ids) in before.entries) {
          await repo.setBuriedUntil(ids, until);
        }
      },
    );
  }

  /// Burning several asks first. Undoing undoes each card's burn or unburn
  /// in its review history.
  Future<void> _burn(List<StudyCard> cards, bool burn) async {
    final l10n = _l10n;
    if (burn && cards.length > 1) {
      final confirmed = await confirm(
        context,
        title: l10n.browseBurnTitle(cards.length),
        message: l10n.browseBurnBody,
        confirm: l10n.browseBurnConfirm,
      );
      if (!confirmed) return;
    }
    final reviews = ref.read(reviewServiceProvider);
    final ids = [for (final c in cards) c.id];
    await (burn ? reviews.burnAll(ids) : reviews.unburnAll(ids));
    _done(
      burn
          ? l10n.browseBurnedCards(ids.length)
          : l10n.browseUnburnedCards(ids.length),
      () async {
        for (final id in ids) {
          await reviews.undo(id);
        }
      },
    );
  }

  /// Offers every deck but the one all the cards are in already, and
  /// moves the cards not in the deck picked.
  Future<void> _move() async {
    final l10n = _l10n;
    final cards = [for (final c in target.cards) c.card];
    final inDecks = {for (final c in cards) c.deckId};
    final picked = await choose<Deck>(
      context,
      title: l10n.browseMoveTitle(cards.length),
      choices: [
        for (final (deck, depth) in decks)
          if (inDecks.length > 1 || !inDecks.contains(deck.id))
            Choice(deck, '${'    ' * depth}${deck.name}'),
      ],
    );
    if (picked == null) return;
    final deck = picked.value;
    final moving = [
      for (final c in cards)
        if (c.deckId != deck.id) c,
    ];
    final repo = ref.read(studyCardRepositoryProvider);
    await repo.moveCards([for (final c in moving) c.id], deck.id);
    _done(l10n.browseMovedCards(moving.length, deck.name), () async {
      final before = <DeckId, List<StudyCardId>>{};
      for (final c in moving) {
        (before[c.deckId] ??= []).add(c.id);
      }
      for (final MapEntry(key: deck, value: ids) in before.entries) {
        await repo.moveCards(ids, deck);
      }
    });
  }

  Future<void> _addTag() async {
    final l10n = _l10n;
    final notes = target.notes;
    final picked = await choose<Tag?>(
      context,
      title: l10n.browseAddTagTitle(notes.length),
      choices: [
        Choice(null, l10n.browseNewTag),
        for (final (tag, depth) in tags)
          // A tag every note has already would change nothing.
          if (!notes.every((n) => target.tags[n]?.contains(tag.id) ?? false))
            Choice(tag, '${'    ' * depth}${tag.name}'),
      ],
    );
    if (picked == null || !context.mounted) return;
    var tag = picked.value;
    if (tag == null) {
      final name = await promptName(
        context,
        title: l10n.browseNewTagTitle,
        label: l10n.browseNewTagLabel,
        confirm: l10n.browseAddTagConfirm,
      );
      if (name == null) return;
      // A root tag of that name already is the one meant.
      final lower = name.toLowerCase();
      tag = tags
          .map((t) => t.$1)
          .where((t) => t.parentId == null && t.name.toLowerCase() == lower)
          .firstOrNull;
      if (tag == null) {
        tag = Tag(id: TagId.generate(), collectionId: collectionId, name: name);
        await ref.read(tagRepositoryProvider).createTag(tag);
      }
    }
    final tagId = tag.id;
    final adding = [
      for (final n in notes)
        if (!(target.tags[n]?.contains(tagId) ?? false)) n,
    ];
    final repo = ref.read(noteRepositoryProvider);
    await repo.addTagToNotes(adding, tagId);
    _done(
      l10n.browseTagAdded(adding.length, tag.name),
      () => repo.removeTagFromNotes(adding, tagId),
    );
  }

  /// Offers only the tags on at least one of the notes.
  Future<void> _removeTag() async {
    final l10n = _l10n;
    final present = {for (final t in target.tags.values) ...t};
    final picked = await choose<Tag>(
      context,
      title: l10n.browseRemoveTagTitle(target.notes.length),
      choices: [
        for (final (tag, depth) in tags)
          if (present.contains(tag.id))
            Choice(tag, '${'    ' * depth}${tag.name}'),
      ],
    );
    if (picked == null) return;
    final tag = picked.value;
    final removing = [
      for (final MapEntry(key: note, value: ids) in target.tags.entries)
        if (ids.contains(tag.id)) note,
    ];
    final repo = ref.read(noteRepositoryProvider);
    await repo.removeTagFromNotes(removing, tag.id);
    _done(
      l10n.browseTagRemoved(removing.length, tag.name),
      () => repo.addTagToNotes(removing, tag.id),
    );
  }

  /// Asks first, as deleting cannot be undone here.
  Future<void> _delete() async {
    final l10n = _l10n;
    final notes = target.notes;
    final confirmed = await confirm(
      context,
      title: l10n.browseDeleteNotesTitle(notes.length),
      message: l10n.browseDeleteNotesBody(notes.length),
      confirm: l10n.browseDelete,
    );
    if (!confirmed) return;
    await ref.read(noteRepositoryProvider).deleteNotes(notes);
    onDeleted();
    _done(l10n.browseDeletedNotes(notes.length), null);
  }
}

/// Takes the note editor's place while several rows are selected: what is
/// selected, with a button to clear it, and the actions on it in their
/// groups, each with a line on what it does where that may be unfamiliar.
class SelectionPanel extends StatelessWidget {
  const SelectionPanel({
    super.key,
    required this.count,
    required this.cards,
    required this.actions,
    required this.onClear,
  });

  final int count;

  /// Whether the rows selected are cards rather than notes.
  final bool cards;

  /// Null until what the selection acts on has loaded.
  final SelectionActions? actions;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final actions = this.actions;
    final list = actions?.actions() ?? const [];
    final entries = <Widget>[];
    SelectionActionGroup? group;
    for (final action in list) {
      if (action.group != group) {
        if (group != null) entries.add(const MenuSeparator());
        group = action.group;
        if (actions!.groupTitle(group) case final title?) {
          entries.add(MenuHeading(title));
        }
      }
      entries.add(
        MenuEntry(item: action.menuItem(describe: true), onPressed: action.run),
      );
    }
    return ColoredBox(
      color: colors.background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.md,
          Spacing.sm,
          Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: Spacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            cards
                                ? l10n.browseSelectedCards(count)
                                : l10n.browseSelectedNotes(count),
                            style: context.type.heading,
                          ),
                        ),
                        Text(
                          actions?.covered ?? '',
                          style: context.type.caption.copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconAction(
                  icon: MemukiIcons.close,
                  semanticLabel: l10n.browseClearSelection,
                  onPressed: onClear,
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: Spacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: entries,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.sm,
                Spacing.sm,
                Spacing.sm,
                0,
              ),
              child: Text(
                l10n.browseSelectionHint,
                style: context.type.caption.copyWith(color: colors.textFaint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'card_state_mark.dart';

/// The browser's filters as a list: the whole collection, the deck tree,
/// note types, the tag tree, and card states. Selecting an item sets its
/// filter, and selecting it again clears it. Trees collapse.
class BrowseSidebar extends StatefulWidget {
  const BrowseSidebar({
    super.key,
    required this.decks,
    required this.noteTypes,
    required this.tags,
    required this.deckId,
    required this.noteTypeId,
    required this.tagId,
    required this.cardFilter,
    required this.onDeck,
    required this.onNoteType,
    required this.onTag,
    required this.onCardFilter,
    required this.onClear,
  });

  /// The deck and tag trees in order, each item with its depth.
  final List<(Deck, int)> decks;
  final List<NoteType> noteTypes;
  final List<(Tag, int)> tags;

  final DeckId? deckId;
  final NoteTypeId? noteTypeId;
  final TagId? tagId;
  final CardFilter? cardFilter;

  final ValueChanged<DeckId?> onDeck;
  final ValueChanged<NoteTypeId?> onNoteType;
  final ValueChanged<TagId?> onTag;
  final ValueChanged<CardFilter?> onCardFilter;
  final VoidCallback onClear;

  @override
  State<BrowseSidebar> createState() => _BrowseSidebarState();
}

class _BrowseSidebarState extends State<BrowseSidebar> {
  final _collapsed = <Object>{};

  /// The items of a tree that are shown: those with no collapsed item above
  /// them. Each comes with whether it has items below it.
  List<(T, int, bool)> _visible<T>(List<(T, int)> tree, Object Function(T) id) {
    final out = <(T, int, bool)>[];
    int? hiddenBelow;
    for (final (i, (item, depth)) in tree.indexed) {
      if (hiddenBelow != null && depth > hiddenBelow) continue;
      hiddenBelow = null;
      final parent = i + 1 < tree.length && tree[i + 1].$2 > depth;
      out.add((item, depth, parent));
      if (parent && _collapsed.contains(id(item))) hiddenBelow = depth;
    }
    return out;
  }

  void _toggle(Object id) => setState(() {
    if (!_collapsed.remove(id)) _collapsed.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final w = widget;
    final none =
        w.deckId == null &&
        w.noteTypeId == null &&
        w.tagId == null &&
        w.cardFilter == null;
    final items = <Widget>[
      _Item(
        label: l10n.browseWholeCollection,
        leading: const _Icon(MemukiIcons.library),
        selected: none,
        onTap: w.onClear,
      ),
      _Section(l10n.navDecks),
      for (final (deck, depth, parent) in _visible(w.decks, (d) => d.id))
        _Item(
          label: deck.name,
          depth: depth,
          tree: true,
          expanded: parent ? !_collapsed.contains(deck.id) : null,
          onToggle: () => _toggle(deck.id),
          leading: const _Icon(MemukiIcons.decks),
          selected: w.deckId == deck.id,
          onTap: () => w.onDeck(w.deckId == deck.id ? null : deck.id),
        ),
      _Section(l10n.settingsNoteTypes),
      for (final type in w.noteTypes)
        _Item(
          label: type.name,
          leading: const _Icon(MemukiIcons.noteType),
          selected: w.noteTypeId == type.id,
          onTap: () => w.onNoteType(w.noteTypeId == type.id ? null : type.id),
        ),
      if (w.tags.isNotEmpty) ...[
        _Section(l10n.browseSectionTags),
        for (final (tag, depth, parent) in _visible(w.tags, (t) => t.id))
          _Item(
            label: tag.name,
            depth: depth,
            tree: true,
            expanded: parent ? !_collapsed.contains(tag.id) : null,
            onToggle: () => _toggle(tag.id),
            leading: const _Icon(MemukiIcons.tag),
            selected: w.tagId == tag.id,
            onTap: () => w.onTag(w.tagId == tag.id ? null : tag.id),
          ),
      ],
      _Section(l10n.browseSectionStates),
      for (final state in CardFilter.values)
        _Item(
          label: cardStateLabel(l10n, state),
          leading: CardStateMark(state),
          selected: w.cardFilter == state,
          onTap: () => w.onCardFilter(w.cardFilter == state ? null : state),
        ),
    ];
    return ColoredBox(
      color: context.colors.surface,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.sm,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => items[i],
      ),
    );
  }
}

/// A section heading, set off from the section above by a line.
class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.sm,
            Spacing.sm + 2,
            Spacing.sm,
            Spacing.xs,
          ),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: context.type.caption.copyWith(
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Icon extends StatelessWidget {
  const _Icon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: CardStateMark.size,
    child: Icon(icon, size: 14, color: context.colors.textMuted),
  );
}

/// One filter. Tree items keep a slot for the chevron so names line up at
/// every depth, whether or not an item has items below it.
class _Item extends StatelessWidget {
  const _Item({
    required this.label,
    required this.leading,
    required this.selected,
    required this.onTap,
    this.depth = 0,
    this.tree = false,
    this.expanded,
    this.onToggle,
  });

  final String label;
  final Widget leading;
  final bool selected;
  final VoidCallback onTap;
  final int depth;
  final bool tree;

  /// Whether the items below are shown, or null when there are none.
  final bool? expanded;
  final VoidCallback? onToggle;

  static const _indent = 14.0;
  static const _chevron = 16.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final expanded = this.expanded;
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: BorderRadius.circular(Radii.xs),
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        padding: EdgeInsetsDirectional.fromSTEB(
          (tree ? 0 : Spacing.xs) + depth * _indent,
          context.layout.dense(Spacing.xs + 1),
          Spacing.sm,
          context.layout.dense(Spacing.xs + 1),
        ),
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.soft
              : state.hovered || state.pressed
              ? colors.surfaceSunken
              : null,
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
        child: Row(
          children: [
            if (tree)
              SizedBox(
                width: _chevron,
                child: expanded == null
                    ? null
                    : Semantics(
                        button: true,
                        label: expanded
                            ? l10n.browseCollapse(label)
                            : l10n.browseExpand(label),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onToggle,
                          child: AnimatedRotation(
                            turns: expanded ? 0 : -0.25,
                            duration: Motion.quick,
                            child: Icon(
                              MemukiIcons.expand,
                              size: 14,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ),
              ),
            leading,
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // The label size keeps the list dense; weight marks selection.
                style: context.type.label.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? colors.accent.onSoft : colors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

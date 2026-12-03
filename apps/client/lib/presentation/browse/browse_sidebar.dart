import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_type.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'card_state_mark.dart';

enum BrowseSection { decks, noteTypes, tags, states }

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
    required this.collapsed,
    required this.onToggleSection,
  });

  /// The sections whose items are hidden, by [BrowseSection.name].
  final Set<String> collapsed;
  final ValueChanged<BrowseSection> onToggleSection;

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
    bool open(BrowseSection section) => !w.collapsed.contains(section.name);
    Widget section(BrowseSection section, String title) => _Section(
      title,
      expanded: open(section),
      onToggle: () => w.onToggleSection(section),
    );
    final items = <Widget>[
      _Item(
        label: l10n.browseWholeCollection,
        leading: const _Icon(MemukiIcons.library),
        selected: none,
        onTap: w.onClear,
      ),
      section(BrowseSection.decks, l10n.navDecks),
      if (open(BrowseSection.decks))
        for (final (deck, depth, parent) in _visible(w.decks, (d) => d.id))
          _Item(
            // Keyed so a row isn't reused at another depth, which would
            // animate its indent.
            key: ValueKey(deck.id),
            label: deck.name,
            depth: depth,
            tree: true,
            expanded: parent ? !_collapsed.contains(deck.id) : null,
            onToggle: () => _toggle(deck.id),
            leading: const _Icon(MemukiIcons.decks),
            selected: w.deckId == deck.id,
            onTap: () => w.onDeck(w.deckId == deck.id ? null : deck.id),
          ),
      section(BrowseSection.noteTypes, l10n.settingsNoteTypes),
      if (open(BrowseSection.noteTypes))
        for (final type in w.noteTypes)
          _Item(
            label: type.name,
            leading: const _Icon(MemukiIcons.noteType),
            selected: w.noteTypeId == type.id,
            onTap: () => w.onNoteType(w.noteTypeId == type.id ? null : type.id),
          ),
      if (w.tags.isNotEmpty) ...[
        section(BrowseSection.tags, l10n.browseSectionTags),
        if (open(BrowseSection.tags))
          for (final (tag, depth, parent) in _visible(w.tags, (t) => t.id))
            _Item(
              key: ValueKey(tag.id),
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
      section(BrowseSection.states, l10n.browseSectionStates),
      if (open(BrowseSection.states))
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
        padding: const EdgeInsets.fromLTRB(
          Spacing.sm,
          Spacing.sm + 2,
          Spacing.sm,
          Spacing.lg,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => items[i],
      ),
    );
  }
}

/// A section heading, set off from the section above by a line. Clicking it
/// shows or hides the section's items.
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.expanded, required this.onToggle});

  final String title;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm + 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: Spacing.xs + 2),
          child: Semantics(
            header: true,
            expanded: expanded,
            child: Pressable(
              onPressed: onToggle,
              borderRadius: BorderRadius.circular(Radii.xs),
              builder: (context, state) => Container(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.sm,
                  Spacing.xs + 2,
                  Spacing.xs,
                  Spacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: state.hovered ? colors.surfaceSunken : null,
                  borderRadius: BorderRadius.circular(Radii.xs),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: context.type.caption
                            .weight(FontWeight.w600)
                            .copyWith(
                              color: state.hovered
                                  ? colors.text
                                  : colors.textMuted,
                              letterSpacing: 0.2,
                            ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0 : -0.25,
                      duration: Motion.enabled(context)
                          ? Motion.quick
                          : Duration.zero,
                      child: Icon(
                        MemukiIcons.expand,
                        size: 14,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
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
    child: Icon(icon, size: 16, color: context.colors.textMuted),
  );
}

/// One filter. Tree items keep a slot for the chevron so names line up at
/// every depth, whether or not an item has items below it.
class _Item extends StatelessWidget {
  const _Item({
    super.key,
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
    // Tree keys: Right shows the items below the focused row, Left hides them.
    final row = Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: BorderRadius.circular(Radii.xs),
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        padding: EdgeInsetsDirectional.fromSTEB(
          (tree ? 0 : Spacing.xs) + depth * _indent,
          context.layout.dense(5),
          Spacing.sm,
          context.layout.dense(5),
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
                width: MediaQuery.textScalerOf(context).scale(_chevron),
                child: expanded == null
                    ? null
                    : Semantics(
                        button: true,
                        expanded: expanded,
                        label: expanded
                            ? l10n.browseCollapse(label)
                            : l10n.browseExpand(label),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onToggle,
                          child: AnimatedRotation(
                            turns: expanded ? 0 : -0.25,
                            duration: Motion.enabled(context)
                                ? Motion.quick
                                : Duration.zero,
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
            const SizedBox(width: Spacing.sm + 2),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: selected
                    ? context.type.row
                          .weight(FontWeight.w600)
                          .copyWith(color: colors.accent.onSoft)
                    : context.type.row,
              ),
            ),
          ],
        ),
      ),
    );
    final toggle = onToggle;
    if (expanded == null || toggle == null) return row;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (!expanded) toggle();
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (expanded) toggle();
        },
      },
      child: row,
    );
  }
}

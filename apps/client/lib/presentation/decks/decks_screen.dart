import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../scheduler/study_queue.dart';
import '../../services/built_in_note_types.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/watch_tables.dart';
import '../browse/browse_screen.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/empty_state.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/menu.dart';
import '../components/pressable.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../settings/sync_account_sections.dart';
import '../shell/native_tab_bar.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

/// What a deck has to study today, and how many burned cards it has to
/// review in a session of their own, counting the decks below it.
typedef DeckStudy = ({StudyQueue queue, int burned});

/// What each deck of a collection has to study, as cards and reviews
/// change (see [DeckStudy]).
// shortcut: does not tick over at the day's start; add a timer when decks
// stay open overnight.
final deckQueuesProvider = StreamProvider.autoDispose
    .family<Map<DeckId, DeckStudy>, CollectionId>((ref, collection) async* {
      final db = ref.watch(databaseProvider);
      final service = ref.watch(studyQueueServiceProvider);
      // Deck changes, and a deck's choice of preset, come through here.
      await ref.watch(decksProvider(collection).future);
      yield* watchTables(
        db,
        [
          db.studyCards,
          db.schedulingStates,
          db.reviewEvents,
          // Limits; a deck's choice of preset comes through decksProvider.
          db.presets,
          db.presetVersions,
        ],
        () async {
          final updating = ref.read(
            deckQueuesUpdatingProvider(collection).notifier,
          );
          // After the frame: providers can't change while widgets build.
          await Future<void>(() {});
          updating.set(true);
          try {
            return await service.deckQueues(collection);
          } finally {
            updating.set(false);
          }
        },
      );
    });

/// Whether the counts of [deckQueuesProvider] are being read, e.g. again
/// after a study session, so screens can pulse them meanwhile.
final deckQueuesUpdatingProvider =
    NotifierProvider.family<DeckQueuesUpdating, bool, CollectionId>(
      (_) => DeckQueuesUpdating(),
    );

class DeckQueuesUpdating extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool updating) => state = updating;
}

/// The collection the app works on, with a picker to switch and a menu to
/// manage collections, and its decks as a tree with what each has to study
/// today.
class DecksScreen extends ConsumerStatefulWidget {
  const DecksScreen({super.key});

  @override
  ConsumerState<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends ConsumerState<DecksScreen> {
  /// Decks whose subdecks are hidden.
  final _collapsed = <DeckId>{};

  AppLocalizations get _l10n => AppLocalizations.of(context);

  Future<void> _newCollection() async {
    final name = await promptName(
      context,
      title: _l10n.decksNewCollection,
      label: _l10n.decksName,
      confirm: _l10n.decksCreate,
    );
    if (name == null) return;
    final collection = Collection(id: CollectionId.generate(), name: name);
    await ref
        .read(noteServiceProvider)
        .createCollection(collection, builtInNoteTypes(_l10n));
    await ref.read(pickedCollectionProvider.notifier).pick(collection.id);
  }

  Future<void> _renameCollection(Collection collection) async {
    final name = await promptName(
      context,
      title: _l10n.decksRenameCollection,
      label: _l10n.decksName,
      confirm: _l10n.commonSave,
      initial: collection.name,
    );
    if (name == null || name == collection.name) return;
    await ref
        .read(collectionRepositoryProvider)
        .updateCollection(collection.copyWith(name: name));
  }

  Future<void> _deleteCollection(
    Collection collection,
    List<Collection> all,
  ) async {
    final confirmed = await confirm(
      context,
      title: _l10n.decksDeleteCollectionTitle(collection.name),
      message: _l10n.decksDeleteCollectionBody,
      confirm: _l10n.decksDelete,
    );
    if (!confirmed) return;
    await ref
        .read(collectionRepositoryProvider)
        .deleteCollection(collection.id);
    final next = all.firstWhere((c) => c.id != collection.id);
    await ref.read(pickedCollectionProvider.notifier).pick(next.id);
  }

  Future<void> _addDeck(CollectionId collection, {Deck? parent}) async {
    final name = await promptName(
      context,
      title: parent == null ? _l10n.decksAdd : _l10n.decksAddSubdeck,
      label: _l10n.decksName,
      confirm: _l10n.decksCreate,
    );
    if (name == null) return;
    await ref
        .read(collectionRepositoryProvider)
        .createDeck(
          Deck(
            id: DeckId.generate(),
            collectionId: collection,
            parentId: parent?.id,
            name: name,
          ),
        );
    if (parent != null) setState(() => _collapsed.remove(parent.id));
  }

  Future<void> _renameDeck(Deck deck) async {
    final name = await promptName(
      context,
      title: _l10n.decksRenameTitle,
      label: _l10n.decksName,
      confirm: _l10n.commonSave,
      initial: deck.name,
    );
    if (name == null || name == deck.name) return;
    await ref
        .read(collectionRepositoryProvider)
        .updateDeck(deck.copyWith(name: name));
  }

  Future<void> _moveDeck(Deck deck, _DeckTree tree) async {
    final below = tree.subtree(deck.id);
    final picked = await choose<DeckId?>(
      context,
      title: _l10n.decksMoveTitle(deck.name),
      choices: [
        if (deck.parentId != null) Choice(null, _l10n.decksTopLevel),
        for (final (other, depth) in tree.ordered(collapsed: const {}))
          if (!below.contains(other.id) && other.id != deck.parentId)
            Choice(other.id, '${'    ' * depth}${other.name}'),
      ],
    );
    if (picked == null) return;
    await ref
        .read(collectionRepositoryProvider)
        .updateDeck(deck.copyWith(parentId: picked.value));
    if (picked.value case final parent?) {
      setState(() => _collapsed.remove(parent));
    }
  }

  Future<void> _deleteDeck(Deck deck, _DeckTree tree) async {
    final cards = await ref
        .read(studyCardRepositoryProvider)
        .cardsInDeck(deck.id, includeSubdecks: true);
    if (!mounted) return;
    final confirmed = await confirm(
      context,
      title: _l10n.decksDeleteTitle(deck.name),
      message: _l10n.decksDeleteBody(
        cards.length,
        tree.subtree(deck.id).length - 1,
      ),
      confirm: _l10n.decksDelete,
    );
    if (confirmed) {
      await ref.read(collectionRepositoryProvider).deleteDeck(deck.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final active = ref.watch(activeCollectionProvider(l10n)).value;
    final collections = ref.watch(collectionsProvider).value ?? const [];
    final collection = collections.where((c) => c.id == active).firstOrNull;
    final decksLoad = active == null ? null : ref.watch(decksProvider(active));
    final decks = decksLoad?.value;
    final failed = decksLoad != null && decksLoad.hasError && decks == null;
    final queues = active == null
        ? const <DeckId, DeckStudy>{}
        : ref.watch(deckQueuesProvider(active)).value ?? const {};
    final updating =
        active != null && ref.watch(deckQueuesUpdatingProvider(active));
    final tree = _DeckTree(decks ?? const []);
    return Screen(
      maxWidth: PageWidth.standard,
      title: l10n.navDecks,
      scrollsUnderBars: true,
      body: PullToSync(
        child: ListView(
          // Phones need the width for deck names.
          padding: pagePadding(
            context,
            EdgeInsets.all(
              WindowSize.of(context) == WindowSize.compact
                  ? Spacing.md
                  : Spacing.lg,
            ),
          ),
          children: [
            PageWidth(
              maxWidth: PageWidth.standard,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (collection != null)
                    _CollectionBar(
                      collection: collection,
                      collections: collections,
                      onPick: (id) =>
                          ref.read(pickedCollectionProvider.notifier).pick(id),
                      onNew: _newCollection,
                      onRename: () => _renameCollection(collection),
                      onDelete: collections.length < 2
                          ? null
                          : () => _deleteCollection(collection, collections),
                    ),
                  const SizedBox(height: Spacing.lg),
                  if (failed)
                    LoadError(
                      onRetry: () => ref.invalidate(decksProvider(active!)),
                    )
                  else if (decks == null)
                    const _Loading()
                  else if (decks.isEmpty)
                    EmptyState(
                      icon: MemukiIcons.decks,
                      title: l10n.decksEmptyTitle,
                      body: l10n.decksEmpty,
                      actions: [
                        Button(
                          label: l10n.decksAdd,
                          icon: MemukiIcons.add,
                          onPressed: () => _addDeck(active!),
                        ),
                      ],
                    )
                  else
                    RowGroup(
                      children: [
                        for (final (deck, depth) in tree.ordered(
                          collapsed: _collapsed,
                        ))
                          _DeckRow(
                            key: ValueKey(deck.id),
                            deck: deck,
                            depth: depth,
                            queue: queues[deck.id]?.queue,
                            burned: queues[deck.id]?.burned ?? 0,
                            updating: updating,
                            collapsed: tree.hasChildren(deck.id)
                                ? _collapsed.contains(deck.id)
                                : null,
                            onToggle: () => setState(() {
                              if (!_collapsed.remove(deck.id)) {
                                _collapsed.add(deck.id);
                              }
                            }),
                            onBrowse: () {
                              ref
                                  .read(browseDeckProvider.notifier)
                                  .set(deck.id);
                              const BrowseRoute().go(context);
                            },
                            onAddSubdeck: () =>
                                _addDeck(deck.collectionId, parent: deck),
                            onRename: () => _renameDeck(deck),
                            onMove: () => _moveDeck(deck, tree),
                            onDelete: () => _deleteDeck(deck, tree),
                          ),
                      ],
                    ),
                  if (decks != null && decks.isNotEmpty) ...[
                    const SizedBox(height: Spacing.md),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Button(
                        label: l10n.decksAdd,
                        icon: MemukiIcons.add,
                        onPressed: () => _addDeck(active!),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder rows in the deck list's shape while the decks load.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Spacing.lg,
      children: [
        for (final width in const [0.5, 0.35, 0.6])
          SkeletonBar(width: width, height: 18),
      ],
    ),
  );
}

/// The decks of a collection as a tree, by [Deck.parentId].
class _DeckTree {
  _DeckTree(List<Deck> decks) {
    final ids = {for (final deck in decks) deck.id};
    for (final deck in decks) {
      // A deck whose parent is not here stands at the top.
      final parent = ids.contains(deck.parentId) ? deck.parentId : null;
      (_children[parent] ??= []).add(deck);
    }
  }

  /// The decks below each deck, by name; those at the top under null.
  final _children = <DeckId?, List<Deck>>{};

  bool hasChildren(DeckId id) => _children[id]?.isNotEmpty ?? false;

  /// Each deck with how deep it is, parents before their children, leaving
  /// out those below [collapsed] decks.
  Iterable<(Deck, int)> ordered({
    required Set<DeckId> collapsed,
    DeckId? parent,
    int depth = 0,
  }) sync* {
    for (final deck in _children[parent] ?? const <Deck>[]) {
      yield (deck, depth);
      if (!collapsed.contains(deck.id)) {
        yield* ordered(collapsed: collapsed, parent: deck.id, depth: depth + 1);
      }
    }
  }

  /// [id] and the decks below it.
  Set<DeckId> subtree(DeckId id) => {
    id,
    for (final child in _children[id] ?? const <Deck>[]) ...subtree(child.id),
  };
}

/// The collection the app works on, to switch, and a menu to make, rename,
/// and delete collections. The last collection cannot be deleted.
class _CollectionBar extends StatelessWidget {
  const _CollectionBar({
    required this.collection,
    required this.collections,
    required this.onPick,
    required this.onNew,
    required this.onRename,
    required this.onDelete,
  });

  final Collection collection;
  final List<Collection> collections;
  final ValueChanged<CollectionId> onPick;
  final VoidCallback onNew;
  final VoidCallback onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Text(
          l10n.decksCollection,
          style: context.type.label.copyWith(color: context.colors.textMuted),
        ),
        const SizedBox(width: Spacing.sm),
        Flexible(
          child: MenuChip(
            choices: [for (final c in collections) Choice(c.id, c.name)],
            selected: collection.id,
            onSelected: onPick,
            semanticLabel: l10n.decksCollection,
          ),
        ),
        const SizedBox(width: Spacing.xs),
        Menu(
          items: [
            MenuItem(
              label: l10n.decksNewCollection,
              icon: MemukiIcons.add,
              onPressed: onNew,
            ),
            MenuItem(
              label: l10n.decksRenameCollection,
              icon: MemukiIcons.edit,
              onPressed: onRename,
            ),
            MenuItem(
              label: l10n.decksDeleteCollection,
              icon: MemukiIcons.delete,
              onPressed: onDelete,
            ),
          ],
          builder: (context, toggle) => IconAction(
            icon: MemukiIcons.more,
            semanticLabel: l10n.decksCollectionActions,
            onPressed: toggle,
          ),
        ),
      ],
    );
  }
}

/// A deck, indented by [depth], with an arrow to show or hide its subdecks
/// when [collapsed] is not null, what it has to study today, and a menu of
/// actions.
class _DeckRow extends StatelessWidget {
  const _DeckRow({
    super.key,
    required this.deck,
    required this.depth,
    required this.queue,
    required this.burned,
    required this.updating,
    required this.collapsed,
    required this.onToggle,
    required this.onBrowse,
    required this.onAddSubdeck,
    required this.onRename,
    required this.onMove,
    required this.onDelete,
  });

  final Deck deck;
  final int depth;
  final StudyQueue? queue;

  /// Burned cards to review, offered in the menu when there are any.
  final int burned;

  /// Whether [queue] is being read again; its counts pulse meanwhile.
  final bool updating;
  final bool? collapsed;
  final VoidCallback onToggle;
  final VoidCallback onBrowse;
  final VoidCallback onAddSubdeck;
  final VoidCallback onRename;
  final VoidCallback onMove;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final queue = this.queue;
    final phone = NativeTabBar.isPhone(context);
    final items = <MenuItem>[
      if (burned > 0) ...[
        MenuItem(
          label: l10n.studyReviewBurned(burned),
          icon: MemukiIcons.burned,
          onPressed: () =>
              StudyRoute(id: deck.id.value, burned: true).push<void>(context),
        ),
        const MenuItem.separator(),
      ],
      MenuItem(
        label: l10n.homeAddNote,
        icon: MemukiIcons.add,
        onPressed: () => NewNoteRoute(deck: deck.id.value).go(context),
      ),
      MenuItem(
        label: l10n.decksBrowse,
        icon: MemukiIcons.search,
        onPressed: onBrowse,
      ),
      MenuItem(
        label: l10n.decksStats,
        icon: MemukiIcons.stats,
        onPressed: () => StatsRoute(deck: deck.id.value).go(context),
      ),
      const MenuItem.separator(),
      MenuItem(
        label: l10n.decksStudyOptions,
        icon: MemukiIcons.settings,
        onPressed: () => DeckOptionsRoute(id: deck.id.value).go(context),
      ),
      MenuItem(
        label: l10n.decksAddSubdeck,
        icon: MemukiIcons.add,
        onPressed: onAddSubdeck,
      ),
      MenuItem(
        label: l10n.decksRename,
        icon: MemukiIcons.edit,
        onPressed: onRename,
      ),
      MenuItem(
        label: l10n.decksMove,
        icon: MemukiIcons.drag,
        onPressed: onMove,
      ),
      const MenuItem.separator(),
      MenuItem(
        label: l10n.decksDelete,
        icon: MemukiIcons.delete,
        destructive: true,
        onPressed: onDelete,
      ),
    ];
    final row = ListRow(
      title: deck.name,
      onTap: () => StudyRoute(id: deck.id.value).push<void>(context),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: depth * Spacing.md),
          SizedBox.square(
            dimension: MediaQuery.textScalerOf(context).scale(28),
            child: switch (collapsed) {
              null => null,
              final collapsed => Pressable(
                onPressed: onToggle,
                semanticLabel: collapsed
                    ? l10n.decksExpand(deck.name)
                    : l10n.decksCollapse(deck.name),
                borderRadius: BorderRadius.circular(Radii.xs),
                builder: (context, _) => AnimatedRotation(
                  turns: collapsed ? -0.25 : 0,
                  duration: Motion.enabled(context)
                      ? Motion.quick
                      : Duration.zero,
                  child: Icon(
                    MemukiIcons.expand,
                    size: 18,
                    color: colors.textMuted,
                  ),
                ),
              ),
            },
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: Motion.enabled(context) ? Motion.standard : Duration.zero,
            child: queue == null
                ? const _CountsLoading()
                : Semantics(
                    label: l10n.decksCounts(
                      queue.newCount,
                      queue.learningCount,
                      queue.reviewCount,
                    ),
                    child: ExcludeSemantics(
                      child: Skeleton(
                        pulsing: updating,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Count(queue.newCount, colors.accent.base),
                            _Count(queue.learningCount, colors.again.base),
                            _Count(queue.reviewCount, colors.good.base),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          // Phones open the actions by long-pressing the row instead.
          if (!phone) ...[
            const SizedBox(width: Spacing.xs),
            Menu(
              items: items,
              builder: (context, toggle) => IconAction(
                icon: MemukiIcons.more,
                semanticLabel: l10n.decksDeckActions(deck.name),
                onPressed: toggle,
              ),
            ),
          ],
        ],
      ),
    );
    if (!phone) return row;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.decksDeckActions(deck.name)): () {
          final box = context.findRenderObject()! as RenderBox;
          showMenuAt(
            context,
            box.localToGlobal(box.size.centerRight(Offset.zero)),
            items,
          );
        },
      },
      child: GestureDetector(
        onLongPressStart: (details) {
          HapticFeedback.mediumImpact();
          showMenuAt(context, details.globalPosition, items);
        },
        child: row,
      ),
    );
  }
}

/// Pulsing stand-ins for a deck's three counts while its queue loads.
class _CountsLoading extends StatelessWidget {
  const _CountsLoading();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(40),
            child: const Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SizedBox(width: 18, child: SkeletonBar(height: 12)),
            ),
          ),
      ],
    ),
  );
}

/// A count of cards to study, faint when there are none. Its slot grows
/// with the text size so counts keep apart.
class _Count extends StatelessWidget {
  const _Count(this.count, this.color);

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: MediaQuery.textScalerOf(context)
        .scale(WindowSize.of(context) == WindowSize.compact ? 32 : 40),
    child: Text(
      '$count',
      textAlign: TextAlign.end,
      style: context.type.label.copyWith(
        color: count == 0 ? context.colors.textFaint : color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

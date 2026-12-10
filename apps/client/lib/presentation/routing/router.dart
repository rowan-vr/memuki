import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/ids.dart';
import '../../storage/repositories/browse_repository.dart' show CardFilter;
import '../browse/browse_screen.dart';
import '../catalogue/catalogue_screen.dart';
import '../catalogue/concepts/concepts_screen.dart';
import '../decks/decks_screen.dart';
import '../developer/content_playground_screen.dart';
import '../developer/developer_screen.dart';
import '../developer/developer_tools_provider.dart';
import '../home/home_screen.dart';
import '../note_types/note_type_editor_screen.dart';
import '../note_types/note_types_screen.dart';
import '../notes/note_editor_screen.dart';
import '../presets/preset_editor_screen.dart';
import '../presets/presets_screen.dart';
import '../settings/appearance_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/shortcuts_screen.dart';
import '../settings/storage_screen.dart';
import '../settings/sync_screen.dart';
import '../shell/app_shell.dart';
import '../shell/native_tab_bar.dart';
import '../stats/stats_screen.dart';
import '../study/review_screen.dart';

part 'router.g.dart';

/// The navigator above the shell, for pages that cover the whole window.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    routes: $appRoutes,
    observers: [ref.watch(coveringPagesProvider)],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Top-level destinations. Each branch keeps its own navigation stack, so
/// switching destinations preserves where the user was in each one.
///
/// The branch order defines the order of the navigation destinations in
/// [AppShell].
@TypedStatefulShellRoute<ShellRouteData>(
  branches: [
    TypedStatefulShellBranch<HomeBranchData>(
      routes: [
        TypedGoRoute<HomeRoute>(
          path: '/',
          routes: [
            TypedGoRoute<NewNoteRoute>(path: 'notes/new'),
            TypedGoRoute<NoteRoute>(path: 'notes/:id'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<DecksBranchData>(
      routes: [
        TypedGoRoute<DecksRoute>(
          path: '/decks',
          routes: [TypedGoRoute<DeckOptionsRoute>(path: ':id/options')],
        ),
      ],
    ),
    TypedStatefulShellBranch<BrowseBranchData>(
      routes: [
        TypedGoRoute<BrowseRoute>(
          path: '/browse',
          routes: [
            TypedGoRoute<BrowseNoteRoute>(path: 'notes/:id'),
            TypedGoRoute<AdvancedBrowseRoute>(
              path: 'advanced',
              routes: [
                TypedGoRoute<AdvancedBrowseNoteRoute>(path: 'notes/:id'),
              ],
            ),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<StatsBranchData>(
      routes: [TypedGoRoute<StatsRoute>(path: '/stats')],
    ),
    TypedStatefulShellBranch<SettingsBranchData>(
      routes: [
        TypedGoRoute<SettingsRoute>(
          path: '/settings',
          routes: [
            TypedGoRoute<AppearanceRoute>(path: 'appearance'),
            TypedGoRoute<ShortcutsRoute>(path: 'shortcuts'),
            TypedGoRoute<SyncRoute>(path: 'sync'),
            TypedGoRoute<StorageRoute>(path: 'storage'),
            TypedGoRoute<NoteTypesRoute>(
              path: 'note-types',
              routes: [TypedGoRoute<NoteTypeRoute>(path: ':id')],
            ),
            TypedGoRoute<PresetsRoute>(
              path: 'presets',
              routes: [TypedGoRoute<PresetRoute>(path: ':id')],
            ),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<DeveloperBranchData>(
      routes: [
        TypedGoRoute<DeveloperRoute>(
          path: '/developer',
          routes: [
            TypedGoRoute<CatalogueRoute>(path: 'catalogue'),
            TypedGoRoute<ConceptsRoute>(path: 'concepts'),
            TypedGoRoute<ContentPlaygroundRoute>(path: 'content'),
          ],
        ),
      ],
    ),
  ],
)
class ShellRouteData extends StatefulShellRouteData {
  const ShellRouteData();

  @override
  Widget builder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) => AppShell(navigationShell: navigationShell);
}

class HomeBranchData extends StatefulShellBranchData {
  const HomeBranchData();
}

class DecksBranchData extends StatefulShellBranchData {
  const DecksBranchData();
}

class BrowseBranchData extends StatefulShellBranchData {
  const BrowseBranchData();
}

class StatsBranchData extends StatefulShellBranchData {
  const StatsBranchData();
}

class SettingsBranchData extends StatefulShellBranchData {
  const SettingsBranchData();
}

/// Development tools. Last, so [AppShell] can leave its destination out when
/// they are not available.
class DeveloperBranchData extends StatefulShellBranchData {
  const DeveloperBranchData();
}

class HomeRoute extends GoRouteData with $HomeRoute {
  const HomeRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => const HomeScreen();
}

class DecksRoute extends GoRouteData with $DecksRoute {
  const DecksRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const DecksScreen();
}

/// Statistics, of the deck with [deck] when given.
class StatsRoute extends GoRouteData with $StatsRoute {
  const StatsRoute({this.deck});

  final String? deck;

  @override
  Widget build(BuildContext context, GoRouterState state) => StatsScreen(
    deckId: switch (deck) {
      final id? => DeckId.parse(id),
      null => null,
    },
  );
}

/// The Basic browser, in the shell.
class BrowseRoute extends GoRouteData with $BrowseRoute {
  const BrowseRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const BrowseScreen();
}

/// The note editor opened from the Basic browser when there is no room
/// beside the grid.
class BrowseNoteRoute extends GoRouteData with $BrowseNoteRoute {
  const BrowseNoteRoute({required this.id, this.template, this.cloze = 0});

  final String id;

  /// The card to preview first, when the note was opened from one of its
  /// cards.
  final String? template;
  final int cloze;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      _browseNote(id, template, cloze, () => const BrowseRoute().go(context));
}

/// The Advanced browser, over the whole window so its sidebar, table, and
/// editor have room. Starts from [$extra], what Basic showed, and hands
/// back what it shows when it closes.
class AdvancedBrowseRoute extends GoRouteData with $AdvancedBrowseRoute {
  const AdvancedBrowseRoute({this.$extra});

  static final GlobalKey<NavigatorState> $parentNavigatorKey = rootNavigatorKey;

  final BrowseSession? $extra;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      BrowseScreen(advanced: true, session: $extra);
}

/// The note editor opened from the Advanced browser when there is no room
/// beside the table.
class AdvancedBrowseNoteRoute extends GoRouteData
    with $AdvancedBrowseNoteRoute {
  const AdvancedBrowseNoteRoute({
    required this.id,
    this.template,
    this.cloze = 0,
  });

  static final GlobalKey<NavigatorState> $parentNavigatorKey = rootNavigatorKey;

  final String id;
  final String? template;
  final int cloze;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      _browseNote(id, template, cloze, context.pop);
}

Widget _browseNote(
  String id,
  String? template,
  int cloze,
  VoidCallback onDeleted,
) => NoteEditorScreen(
  id: NoteId.parse(id),
  card: switch (template) {
    final t? => (StudyCardTemplateId.parse(t), cloze),
    null => null,
  },
  onDeleted: onDeleted,
);

/// The review screen, studying the deck with [id] and the decks below it,
/// or their burned cards when [burned]. Outside the shell, so nothing but
/// the card is on screen.
@TypedGoRoute<StudyRoute>(path: '/study/:id')
class StudyRoute extends GoRouteData with $StudyRoute {
  const StudyRoute({required this.id, this.burned = false});

  final String id;
  final bool burned;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ReviewScreen(deckId: DeckId.parse(id), burned: burned);
}

class SettingsRoute extends GoRouteData with $SettingsRoute {
  const SettingsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const SettingsScreen();
}

/// Mode, accent colour, card style, and density.
class AppearanceRoute extends GoRouteData with $AppearanceRoute {
  const AppearanceRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const AppearanceScreen();
}

/// The keys of the review screen.
class ShortcutsRoute extends GoRouteData with $ShortcutsRoute {
  const ShortcutsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const ShortcutsScreen();
}

/// Signing in to a sync server.
class SyncRoute extends GoRouteData with $SyncRoute {
  const SyncRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => const SyncScreen();
}

/// What uses space on this device.
class StorageRoute extends GoRouteData with $StorageRoute {
  const StorageRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const StorageScreen();
}

/// The note types of the active collection.
class NoteTypesRoute extends GoRouteData with $NoteTypesRoute {
  const NoteTypesRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const NoteTypesScreen();
}

/// One note type's fields and cards.
class NoteTypeRoute extends GoRouteData with $NoteTypeRoute {
  const NoteTypeRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      NoteTypeEditorScreen(id: NoteTypeId.parse(id));
}

/// The study presets of the active collection.
class PresetsRoute extends GoRouteData with $PresetsRoute {
  const PresetsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const PresetsScreen();
}

/// One study preset's settings.
class PresetRoute extends GoRouteData with $PresetRoute {
  const PresetRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      PresetEditorScreen(id: PresetId.parse(id));
}

/// The study options of the deck with [id]: which preset it uses, and that
/// preset's settings.
class DeckOptionsRoute extends GoRouteData with $DeckOptionsRoute {
  const DeckOptionsRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      PresetEditorScreen(deckId: DeckId.parse(id));
}

/// The note editor, for a new note.
class NewNoteRoute extends GoRouteData with $NewNoteRoute {
  const NewNoteRoute({this.deck});

  /// The deck the note goes in; the last one used when not given.
  final String? deck;

  @override
  Widget build(BuildContext context, GoRouterState state) => NoteEditorScreen(
    deckId: switch (deck) {
      final id? => DeckId.parse(id),
      null => null,
    },
  );
}

/// The note editor, for an existing note.
class NoteRoute extends GoRouteData with $NoteRoute {
  const NoteRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      NoteEditorScreen(id: NoteId.parse(id));
}

/// Development tools; redirects home when they are not available.
class DeveloperRoute extends GoRouteData with $DeveloperRoute {
  const DeveloperRoute();

  @override
  String? redirect(BuildContext context, GoRouterState state) =>
      ProviderScope.containerOf(context).read(developerToolsProvider)
      ? null
      : const HomeRoute().location;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const DeveloperScreen();
}

/// The component catalogue, a development tool.
class CatalogueRoute extends GoRouteData with $CatalogueRoute {
  const CatalogueRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const CatalogueScreen();
}

/// Visual concepts compared on a mock review screen, a development tool.
class ConceptsRoute extends GoRouteData with $ConceptsRoute {
  const ConceptsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const ConceptsScreen();
}

/// The content format with the registered mark kinds, a development tool.
class ContentPlaygroundRoute extends GoRouteData with $ContentPlaygroundRoute {
  const ContentPlaygroundRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const ContentPlaygroundScreen();
}

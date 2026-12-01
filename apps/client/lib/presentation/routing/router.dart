import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/ids.dart';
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
import '../settings/appearance_screen.dart';
import '../settings/settings_screen.dart';
import '../shell/app_shell.dart';
import '../study/review_screen.dart';

part 'router.g.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(routes: $appRoutes);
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
      routes: [TypedGoRoute<DecksRoute>(path: '/decks')],
    ),
    TypedStatefulShellBranch<BrowseBranchData>(
      routes: [
        TypedGoRoute<BrowseRoute>(
          path: '/browse',
          routes: [TypedGoRoute<BrowseNoteRoute>(path: 'notes/:id')],
        ),
      ],
    ),
    TypedStatefulShellBranch<SettingsBranchData>(
      routes: [
        TypedGoRoute<SettingsRoute>(
          path: '/settings',
          routes: [
            TypedGoRoute<AppearanceRoute>(path: 'appearance'),
            TypedGoRoute<NoteTypesRoute>(
              path: 'note-types',
              routes: [TypedGoRoute<NoteTypeRoute>(path: ':id')],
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

/// The note and card browser.
class BrowseRoute extends GoRouteData with $BrowseRoute {
  const BrowseRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const BrowseScreen();
}

/// The note editor opened from the browser on a narrow window.
class BrowseNoteRoute extends GoRouteData with $BrowseNoteRoute {
  const BrowseNoteRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) => NoteEditorScreen(
    id: NoteId.parse(id),
    onDeleted: () => const BrowseRoute().go(context),
  );
}

/// The review screen, studying the deck with [id] and the decks below it.
/// Outside the shell, so nothing but the card is on screen.
@TypedGoRoute<StudyRoute>(path: '/study/:id')
class StudyRoute extends GoRouteData with $StudyRoute {
  const StudyRoute({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ReviewScreen(deckId: DeckId.parse(id));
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

/// The note editor, for a new note.
class NewNoteRoute extends GoRouteData with $NewNoteRoute {
  const NewNoteRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const NoteEditorScreen();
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

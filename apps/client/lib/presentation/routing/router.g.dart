// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'router.dart';

// **************************************************************************
// GoRouterGenerator
// **************************************************************************

List<RouteBase> get $appRoutes => [$shellRouteData, $studyRoute];

RouteBase get $shellRouteData => StatefulShellRouteData.$route(
  factory: $ShellRouteDataExtension._fromState,
  branches: [
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/',
          hasOverriddenOnExit: false,
          factory: $HomeRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'notes/new',
              hasOverriddenOnExit: false,
              factory: $NewNoteRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'notes/:id',
              hasOverriddenOnExit: false,
              factory: $NoteRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/decks',
          hasOverriddenOnExit: false,
          factory: $DecksRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: ':id/options',
              hasOverriddenOnExit: false,
              factory: $DeckOptionsRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/browse',
          hasOverriddenOnExit: false,
          factory: $BrowseRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'notes/:id',
              hasOverriddenOnExit: false,
              factory: $BrowseNoteRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'advanced',
              hasOverriddenOnExit: false,
              parentNavigatorKey: AdvancedBrowseRoute.$parentNavigatorKey,
              factory: $AdvancedBrowseRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: 'notes/:id',
                  hasOverriddenOnExit: false,
                  parentNavigatorKey:
                      AdvancedBrowseNoteRoute.$parentNavigatorKey,
                  factory: $AdvancedBrowseNoteRoute._fromState,
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/stats',
          hasOverriddenOnExit: false,
          factory: $StatsRoute._fromState,
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/settings',
          hasOverriddenOnExit: false,
          factory: $SettingsRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'appearance',
              hasOverriddenOnExit: false,
              factory: $AppearanceRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'shortcuts',
              hasOverriddenOnExit: false,
              factory: $ShortcutsRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'sync',
              hasOverriddenOnExit: false,
              factory: $SyncRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'storage',
              hasOverriddenOnExit: false,
              factory: $StorageRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'note-types',
              hasOverriddenOnExit: false,
              factory: $NoteTypesRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: ':id',
                  hasOverriddenOnExit: false,
                  factory: $NoteTypeRoute._fromState,
                ),
              ],
            ),
            GoRouteData.$route(
              path: 'presets',
              hasOverriddenOnExit: false,
              factory: $PresetsRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: ':id',
                  hasOverriddenOnExit: false,
                  factory: $PresetRoute._fromState,
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/developer',
          hasOverriddenOnExit: false,
          factory: $DeveloperRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'catalogue',
              hasOverriddenOnExit: false,
              factory: $CatalogueRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'concepts',
              hasOverriddenOnExit: false,
              factory: $ConceptsRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'content',
              hasOverriddenOnExit: false,
              factory: $ContentPlaygroundRoute._fromState,
            ),
          ],
        ),
      ],
    ),
  ],
);

extension $ShellRouteDataExtension on ShellRouteData {
  static ShellRouteData _fromState(GoRouterState state) =>
      const ShellRouteData();
}

mixin $HomeRoute on GoRouteData {
  static HomeRoute _fromState(GoRouterState state) => const HomeRoute();

  @override
  String get location => GoRouteData.$location('/');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NewNoteRoute on GoRouteData {
  static NewNoteRoute _fromState(GoRouterState state) =>
      NewNoteRoute(deck: state.uri.queryParameters['deck']);

  NewNoteRoute get _self => this as NewNoteRoute;

  @override
  String get location => GoRouteData.$location(
    '/notes/new',
    queryParams: {if (_self.deck != null) 'deck': _self.deck},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NoteRoute on GoRouteData {
  static NoteRoute _fromState(GoRouterState state) =>
      NoteRoute(id: state.pathParameters['id']!);

  NoteRoute get _self => this as NoteRoute;

  @override
  String get location =>
      GoRouteData.$location('/notes/${Uri.encodeComponent(_self.id)}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $DecksRoute on GoRouteData {
  static DecksRoute _fromState(GoRouterState state) => const DecksRoute();

  @override
  String get location => GoRouteData.$location('/decks');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $DeckOptionsRoute on GoRouteData {
  static DeckOptionsRoute _fromState(GoRouterState state) =>
      DeckOptionsRoute(id: state.pathParameters['id']!);

  DeckOptionsRoute get _self => this as DeckOptionsRoute;

  @override
  String get location =>
      GoRouteData.$location('/decks/${Uri.encodeComponent(_self.id)}/options');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $BrowseRoute on GoRouteData {
  static BrowseRoute _fromState(GoRouterState state) => const BrowseRoute();

  @override
  String get location => GoRouteData.$location('/browse');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $BrowseNoteRoute on GoRouteData {
  static BrowseNoteRoute _fromState(GoRouterState state) => BrowseNoteRoute(
    id: state.pathParameters['id']!,
    template: state.uri.queryParameters['template'],
    cloze:
        _$convertMapValue('cloze', state.uri.queryParameters, int.parse) ?? 0,
  );

  BrowseNoteRoute get _self => this as BrowseNoteRoute;

  @override
  String get location => GoRouteData.$location(
    '/browse/notes/${Uri.encodeComponent(_self.id)}',
    queryParams: {
      if (_self.template != null) 'template': _self.template,
      if (_self.cloze != 0) 'cloze': _self.cloze.toString(),
    },
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $AdvancedBrowseRoute on GoRouteData {
  static AdvancedBrowseRoute _fromState(GoRouterState state) =>
      AdvancedBrowseRoute(
        $extra:
            state.extra
                as ({
                  CardFilter? cardFilter,
                  bool cards,
                  Object? cursor,
                  DeckId? deckId,
                  NoteId? editing,
                  NoteTypeId? noteTypeId,
                  Set<Object> selection,
                  TagId? tagId,
                  String text,
                })?,
      );

  AdvancedBrowseRoute get _self => this as AdvancedBrowseRoute;

  @override
  String get location => GoRouteData.$location('/browse/advanced');

  @override
  void go(BuildContext context) => context.go(location, extra: _self.$extra);

  @override
  Future<T?> push<T>(BuildContext context) =>
      context.push<T>(location, extra: _self.$extra);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location, extra: _self.$extra);

  @override
  void replace(BuildContext context) =>
      context.replace(location, extra: _self.$extra);
}

mixin $AdvancedBrowseNoteRoute on GoRouteData {
  static AdvancedBrowseNoteRoute _fromState(GoRouterState state) =>
      AdvancedBrowseNoteRoute(
        id: state.pathParameters['id']!,
        template: state.uri.queryParameters['template'],
        cloze:
            _$convertMapValue('cloze', state.uri.queryParameters, int.parse) ??
            0,
      );

  AdvancedBrowseNoteRoute get _self => this as AdvancedBrowseNoteRoute;

  @override
  String get location => GoRouteData.$location(
    '/browse/advanced/notes/${Uri.encodeComponent(_self.id)}',
    queryParams: {
      if (_self.template != null) 'template': _self.template,
      if (_self.cloze != 0) 'cloze': _self.cloze.toString(),
    },
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $StatsRoute on GoRouteData {
  static StatsRoute _fromState(GoRouterState state) =>
      StatsRoute(deck: state.uri.queryParameters['deck']);

  StatsRoute get _self => this as StatsRoute;

  @override
  String get location => GoRouteData.$location(
    '/stats',
    queryParams: {if (_self.deck != null) 'deck': _self.deck},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $SettingsRoute on GoRouteData {
  static SettingsRoute _fromState(GoRouterState state) => const SettingsRoute();

  @override
  String get location => GoRouteData.$location('/settings');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $AppearanceRoute on GoRouteData {
  static AppearanceRoute _fromState(GoRouterState state) =>
      const AppearanceRoute();

  @override
  String get location => GoRouteData.$location('/settings/appearance');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ShortcutsRoute on GoRouteData {
  static ShortcutsRoute _fromState(GoRouterState state) =>
      const ShortcutsRoute();

  @override
  String get location => GoRouteData.$location('/settings/shortcuts');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $SyncRoute on GoRouteData {
  static SyncRoute _fromState(GoRouterState state) => const SyncRoute();

  @override
  String get location => GoRouteData.$location('/settings/sync');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $StorageRoute on GoRouteData {
  static StorageRoute _fromState(GoRouterState state) => const StorageRoute();

  @override
  String get location => GoRouteData.$location('/settings/storage');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NoteTypesRoute on GoRouteData {
  static NoteTypesRoute _fromState(GoRouterState state) =>
      const NoteTypesRoute();

  @override
  String get location => GoRouteData.$location('/settings/note-types');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NoteTypeRoute on GoRouteData {
  static NoteTypeRoute _fromState(GoRouterState state) =>
      NoteTypeRoute(id: state.pathParameters['id']!);

  NoteTypeRoute get _self => this as NoteTypeRoute;

  @override
  String get location => GoRouteData.$location(
    '/settings/note-types/${Uri.encodeComponent(_self.id)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $PresetsRoute on GoRouteData {
  static PresetsRoute _fromState(GoRouterState state) => const PresetsRoute();

  @override
  String get location => GoRouteData.$location('/settings/presets');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $PresetRoute on GoRouteData {
  static PresetRoute _fromState(GoRouterState state) =>
      PresetRoute(id: state.pathParameters['id']!);

  PresetRoute get _self => this as PresetRoute;

  @override
  String get location => GoRouteData.$location(
    '/settings/presets/${Uri.encodeComponent(_self.id)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $DeveloperRoute on GoRouteData {
  static DeveloperRoute _fromState(GoRouterState state) =>
      const DeveloperRoute();

  @override
  String get location => GoRouteData.$location('/developer');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $CatalogueRoute on GoRouteData {
  static CatalogueRoute _fromState(GoRouterState state) =>
      const CatalogueRoute();

  @override
  String get location => GoRouteData.$location('/developer/catalogue');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ConceptsRoute on GoRouteData {
  static ConceptsRoute _fromState(GoRouterState state) => const ConceptsRoute();

  @override
  String get location => GoRouteData.$location('/developer/concepts');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ContentPlaygroundRoute on GoRouteData {
  static ContentPlaygroundRoute _fromState(GoRouterState state) =>
      const ContentPlaygroundRoute();

  @override
  String get location => GoRouteData.$location('/developer/content');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

T? _$convertMapValue<T>(
  String key,
  Map<String, String> map,
  T? Function(String) converter,
) {
  final value = map[key];
  return value == null ? null : converter(value);
}

RouteBase get $studyRoute => GoRouteData.$route(
  path: '/study/:id',
  hasOverriddenOnExit: false,
  factory: $StudyRoute._fromState,
);

mixin $StudyRoute on GoRouteData {
  static StudyRoute _fromState(GoRouterState state) => StudyRoute(
    id: state.pathParameters['id']!,
    burned:
        _$convertMapValue(
          'burned',
          state.uri.queryParameters,
          _$boolConverter,
        ) ??
        false,
  );

  StudyRoute get _self => this as StudyRoute;

  @override
  String get location => GoRouteData.$location(
    '/study/${Uri.encodeComponent(_self.id)}',
    queryParams: {if (_self.burned != false) 'burned': _self.burned.toString()},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

bool _$boolConverter(String value) {
  switch (value) {
    case 'true':
      return true;
    case 'false':
      return false;
    default:
      throw UnsupportedError('Cannot convert "$value" into a bool.');
  }
}

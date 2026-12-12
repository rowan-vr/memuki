import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../sync/sync_engine.dart';
import '../components/animations.dart';
import '../components/icons.dart';
import '../components/navigation.dart';
import '../developer/developer_tools_provider.dart';
import '../routing/router.dart';
import '../settings/sync_account_sections.dart';
import '../theme/breakpoints.dart';
import '../theme/spacing.dart';
import 'native_tab_bar.dart';

/// The app frame around the top-level destinations.
///
/// Uses a [NavBar] along the bottom of compact windows (the phone's own tab
/// bar on Android and iOS, see [NativeTabBar]), a [NavRail] on
/// medium windows, and an extended rail with the app's name on expanded
/// windows.
///
/// The Developer destination is shown only when developer tools are
/// available. Its label is not localized. The rail ends with a Sync now
/// button while signed in to sync with changes to push or pull.

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final destinations = [
      NavDestination(icon: MemukiIcons.home, label: l10n.navHome),
      NavDestination(icon: MemukiIcons.decks, label: l10n.navDecks),
      NavDestination(icon: MemukiIcons.search, label: l10n.navBrowse),
      NavDestination(icon: MemukiIcons.stats, label: l10n.navStats),
      NavDestination(icon: MemukiIcons.settings, label: l10n.navSettings),
      if (ref.watch(developerToolsProvider))
        const NavDestination(icon: MemukiIcons.developer, label: 'Developer'),
    ];
    final sync = ref.watch(syncEngineProvider);
    final (:mismatch, :clockWrong, pending: showSync) = syncTrouble(ref);
    final selected = navigationShell.currentIndex;
    final page = SwitchTransition(value: selected, child: navigationShell);

    final windowSize = WindowSize.of(context);
    if (windowSize == WindowSize.compact && NativeTabBar.supported) {
      // Android's Back on another destination goes to Home first, as
      // Material asks; from Home it leaves the app.
      return PopScope(
        canPop:
            selected == 0 || defaultTargetPlatform != TargetPlatform.android,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _goBranch(0);
        },
        child: Scaffold(
          body: NativeTabBar(
            // Five at most, as the platforms' guidelines ask: Developer opens
            // from a row in Settings instead, which stays selected for it.
            tabs: [
              for (final (i, name) in _nativeIcons.take(5).indexed)
                (
                  icon: name,
                  label: destinations[i].label,
                  // Sync's problems on Settings; its progress shows in a pill.
                  badge: name == 'settings' && (mismatch != null || clockWrong)
                      ? '!'
                      : null,
                ),
            ],
            selectedIndex: selected.clamp(0, 4),
            onSelected: _goBranch,
            child: Stack(
              children: [
                Positioned.fill(child: page),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: Spacing.sm,
                  // Above the tab bar, which is the page's bottom padding.
                  child: SafeArea(
                    top: false,
                    child: Center(child: SyncProgressPill()),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (windowSize == WindowSize.compact) {
      return Scaffold(
        body: page,
        bottomNavigationBar: NavBar(
          destinations: destinations,
          selectedIndex: selected,
          onSelected: _goBranch,
        ),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          NavRail(
            destinations: destinations,
            selectedIndex: selected,
            onSelected: _goBranch,
            extended: windowSize == WindowSize.expanded,
            title: l10n.appTitle,
            action: mismatch != null
                ? NavDestination(
                    icon: MemukiIcons.warning,
                    label: l10n.syncCantSync,
                    detail: mismatch.serverOlder
                        ? l10n.syncServerOutdatedShort
                        : l10n.syncAppOutdatedShort,
                    danger: true,
                  )
                : showSync
                ? NavDestination(
                    icon: MemukiIcons.sync,
                    label: sync.running
                        ? syncRunningText(l10n, sync)
                        : l10n.syncNow,
                    detail: sync.running ? syncProgressText(l10n, sync) : null,
                  )
                : clockWrong
                ? NavDestination(
                    icon: MemukiIcons.warning,
                    label: l10n.syncUnreliable,
                    detail: syncClockOffShortText(l10n, sync.clockOffset),
                    warning: true,
                  )
                : null,
            onAction: mismatch != null || (clockWrong && !showSync)
                ? () => const SyncRoute().go(context)
                : ref.read(syncEngineProvider.notifier).syncNow,
          ),
          Expanded(child: page),
        ],
      ),
    );
  }

  /// The destinations' icons on a [NativeTabBar], in branch order.
  static const _nativeIcons = [
    'home',
    'decks',
    'browse',
    'stats',
    'settings',
    'developer',
  ];

  /// Switches branch. Selecting the current destination again returns to the
  /// branch's initial location.
  void _goBranch(int index) => navigationShell.goBranch(
    index,
    initialLocation: index == navigationShell.currentIndex,
  );
}

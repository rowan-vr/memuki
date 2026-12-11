import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../routing/router.dart';
import '../theme/app_theme.dart';

/// A tab in a [NativeTabBar]: [icon] names the platform's own icon for it.
/// [badge] is shown on it: '' for a dot, '!' for a problem, null for none.
typedef NativeTab = ({String icon, String label, String? badge});

/// What covers the shell, for [NativeTabBar]: pages, under which it hides,
/// and dialogs, under whose barrier it dims.
///
/// Follows the routes on the root navigator: the shell is the first page,
/// so any more cover it. The router hands its observers to the branches'
/// navigators too, so routes on those are left out.
class CoveringPages extends NavigatorObserver {
  CoveringPages(this.root);

  final GlobalKey<NavigatorState> root;
  final covered = ValueNotifier(false);

  /// The barrier colour of the dialog on top, if one is.
  final scrim = ValueNotifier<Color?>(null);

  /// How long the bars take to fade to [scrim]: the transition of the
  /// route that changed it, so they keep step with its barrier.
  Duration scrimDuration = Duration.zero;
  final _routes = <ModalRoute<dynamic>>[];

  void _update([Duration duration = Duration.zero]) {
    scrimDuration = duration;
    covered.value = _routes.whereType<PageRoute<dynamic>>().length > 1;
    scrim.value = switch (_routes.lastOrNull) {
      final PopupRoute<dynamic> r => r.barrierColor,
      _ => null,
    };
  }

  bool _onRoot(Route<dynamic>? route) =>
      route is ModalRoute && route.navigator == root.currentState;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_onRoot(route)) _routes.add(route as ModalRoute);
    _update(route is ModalRoute ? route.transitionDuration : Duration.zero);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update(
      route is ModalRoute ? route.reverseTransitionDuration : Duration.zero,
    );
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = _routes.indexWhere((r) => r == oldRoute);
    if (i >= 0) _routes.removeAt(i);
    if (_onRoot(newRoute)) {
      _routes.insert(i >= 0 ? i : _routes.length, newRoute! as ModalRoute);
    }
    _update();
  }
}

/// The root navigator's [CoveringPages], given to the router.
final coveringPagesProvider = Provider(
  (ref) => CoveringPages(rootNavigatorKey),
);

/// The phone's own tab bar along the bottom (a UITabBar on iOS, a Compose
/// NavigationBar on Android), drawn over [child] by the app's native side
/// through the "memuki/tabs" channel.
///
/// Flutter sends "show" with the tabs, the selected one, the app's colours
/// and a scrim colour (0 for none) to fade to over "scrimMs", or "hide". Native sends "select" with a tab's index when one is
/// tapped and "inset" with the bar's height, which [child] gets as its
/// bottom padding.
class NativeTabBar extends ConsumerStatefulWidget {
  const NativeTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
  });

  /// Whether this platform draws a native tab bar.
  // Not final, so tests can be on a phone.
  static bool supported = !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// Whether this is a phone: Android or iOS on a screen too small for the
  /// desktop and tablet layouts' extras.
  static bool isPhone(BuildContext context) =>
      supported && MediaQuery.sizeOf(context).shortestSide < 600;

  final List<NativeTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;

  @override
  ConsumerState<NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends ConsumerState<NativeTabBar> {
  static const _channel = MethodChannel('memuki/tabs');

  late final _covering = ref.read(coveringPagesProvider);
  // The keyboard is up: the bar would sit on it, so it hides.
  bool _keyboard = false;
  double _inset = 0;
  Map<String, Object>? _sent;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'select':
          widget.onSelected(call.arguments as int);
        case 'inset':
          if (!mounted) return;
          setState(() => _inset = (call.arguments as num).toDouble());
      }
    });
    _covering.covered.addListener(_send);
    _covering.scrim.addListener(_send);
  }

  @override
  void dispose() {
    _covering.covered.removeListener(_send);
    _covering.scrim.removeListener(_send);
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod<void>('hide');
    super.dispose();
  }

  void _send() {
    if (!mounted) return;
    if (_covering.covered.value || _keyboard) {
      if (_sent != null) _channel.invokeMethod<void>('hide');
      _sent = null;
      return;
    }
    final colors = context.colors;
    final message = {
      'tabs': [
        for (final t in widget.tabs)
          {'icon': t.icon, 'label': t.label, 'badge': ?t.badge},
      ],
      'selected': widget.selectedIndex,
      'dark': colors.brightness == Brightness.dark,
      'accent': colors.accent.base.toARGB32(),
      'background': colors.surface.toARGB32(),
      'text': colors.textMuted.toARGB32(),
      // Over the bar, so it dims and can't be tapped with a dialog open.
      'scrim': _covering.scrim.value?.toARGB32() ?? 0,
      'scrimMs': _covering.scrimDuration.inMilliseconds,
    };
    // Maps of lists don't compare by value, so compare their text.
    if (message.toString() == _sent.toString()) return;
    _sent = message;
    _channel.invokeMethod<void>('show', message);
  }

  @override
  Widget build(BuildContext context) {
    _keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
    if (_inset == 0) return widget.child;
    // The bar is the page's bottom edge now, covering the system's inset:
    // pages keep clear of it, or scroll under it (see pagePadding).
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(bottom: _inset),
        viewPadding: media.viewPadding.copyWith(bottom: _inset),
      ),
      child: widget.child,
    );
  }
}

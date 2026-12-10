import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../routing/router.dart';
import '../theme/app_theme.dart';

/// A tab in a [NativeTabBar]: [icon] names the platform's own icon for it.
typedef NativeTab = ({String icon, String label});

/// Whether pages cover the shell, for [NativeTabBar] to hide under them.
///
/// Counts the pages on the root navigator: the shell is the first, so any
/// more cover it. Dialogs and sheets are not pages and don't count. The
/// router hands its observers to the branches' navigators too, so pages
/// on those are left out.
class CoveringPages extends NavigatorObserver {
  CoveringPages(this.root);

  final GlobalKey<NavigatorState> root;
  final covered = ValueNotifier(false);
  final _pages = <Route<dynamic>>[];

  void _update() => covered.value = _pages.length > 1;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && route.navigator == root.currentState) {
      _pages.add(route);
    }
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _pages.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _pages.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = _pages.indexOf(oldRoute!);
    if (i >= 0) _pages.removeAt(i);
    if (newRoute is PageRoute && newRoute.navigator == root.currentState) {
      _pages.insert(i >= 0 ? i : _pages.length, newRoute);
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
/// Flutter sends "show" with the tabs, the selected one and the app's
/// colours, or "hide". Native sends "select" with a tab's index when one is
/// tapped and "inset" with the bar's height, by which [child] is padded.
class NativeTabBar extends ConsumerStatefulWidget {
  const NativeTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
  });

  /// Whether this platform draws a native tab bar.
  static final supported = !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  final List<NativeTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;

  @override
  ConsumerState<NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends ConsumerState<NativeTabBar> {
  static const _channel = MethodChannel('memuki/tabs');

  late final _covered = ref.read(coveringPagesProvider).covered;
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
    _covered.addListener(_send);
  }

  @override
  void dispose() {
    _covered.removeListener(_send);
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod<void>('hide');
    super.dispose();
  }

  void _send() {
    if (!mounted) return;
    if (_covered.value) {
      if (_sent != null) _channel.invokeMethod<void>('hide');
      _sent = null;
      return;
    }
    final colors = context.colors;
    final message = {
      'tabs': [
        for (final t in widget.tabs) {'icon': t.icon, 'label': t.label},
      ],
      'selected': widget.selectedIndex,
      'dark': colors.brightness == Brightness.dark,
      'accent': colors.accent.base.toARGB32(),
      'background': colors.surface.toARGB32(),
      'text': colors.textMuted.toARGB32(),
    };
    // Maps of lists don't compare by value, so compare their text.
    if (message.toString() == _sent.toString()) return;
    _sent = message;
    _channel.invokeMethod<void>('show', message);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
    // The bar covers the bottom system inset too, so drop it from the page.
    return Padding(
      padding: EdgeInsets.only(bottom: _inset),
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: _inset > 0,
        child: widget.child,
      ),
    );
  }
}

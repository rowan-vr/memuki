import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../components/icons.dart';
import '../components/screen_action.dart';
import '../theme/app_theme.dart';
import 'native_tab_bar.dart';

/// What a page puts in the phone's own top bar.
@immutable
class TopBarSpec {
  const TopBarSpec({
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.close = false,
  });

  final String title;

  /// A line under the title, such as "Unsaved changes".
  final String? subtitle;
  final List<ScreenAction> actions;

  /// Goes back, or closes with [close]; no back button when null.
  final VoidCallback? onBack;
  final bool close;
}

/// The phone's own top bar (a UINavigationBar on iOS, a Compose TopAppBar
/// on Android) over [child], showing [spec] while this page is the one on
/// screen. Elsewhere [child] alone.
///
/// Pages register while their ticker mode is on: the shell keeps the other
/// tabs' pages offstage, and the navigator those under an opaque page.
/// The last page registered is shown; when it goes, the one before it is
/// again. Over the "memuki/topbar" channel Flutter sends "show" with the
/// page and an id native uses to push or pop its title, or "hide"; native
/// sends "back", "action" and "menu" for taps, and "inset" with the bar's
/// height, which pages get as their top padding from [NativeTopBarInset]. "scrolled" tells native
/// whether the page has content under the bar.
class NativeTopBar extends StatefulWidget {
  const NativeTopBar({
    super.key,
    required this.spec,
    required this.child,
    this.scrollsUnder = false,
  });

  final TopBarSpec spec;
  final Widget child;

  /// Whether [child] scrolls under the bar, which then changes once content
  /// is under it. A page below the bar, or one whose header stays put (such
  /// as Browse's), leaves it as it is.
  final bool scrollsUnder;

  @override
  State<NativeTopBar> createState() => _NativeTopBarState();
}

class _NativeTopBarState extends State<NativeTopBar> {
  static var _ids = 0;
  final int _id = _ids++;
  bool _active = false;

  /// Whether this page has content scrolled under the bar.
  bool _scrolled = false;

  @override
  void dispose() {
    _TopBars.instance.remove(this);
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    final active = TickerMode.valuesOf(context).enabled;
    if (active != _active) {
      _active = active;
      active
          ? _TopBars.instance.activate(this)
          : _TopBars.instance.remove(this);
    } else if (active) {
      _TopBars.instance.update(this);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!NativeTabBar.isPhone(context)) return widget.child;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    if (!widget.scrollsUnder) return widget.child;
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) {
        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
          _TopBars.instance.scrolled(this, n.metrics.extentBefore > 0);
        }
        return false;
      },
      child: widget.child,
    );
  }
}

/// Gives the pages under [child] the top bar's height as their top padding:
/// the bar is their top edge now, covering the status bar, so they keep
/// clear of it or scroll under it (see pagePadding). Above the navigator,
/// so a page's own context sees it.
class NativeTopBarInset extends ConsumerWidget {
  const NativeTopBarInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _TopBars.instance.dimWith(ref.watch(coveringPagesProvider));
    return ValueListenableBuilder(
      valueListenable: _TopBars.instance.inset,
      builder: (context, inset, child) {
        if (inset == 0) return child!;
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(top: inset),
            viewPadding: media.viewPadding.copyWith(top: inset),
          ),
          child: child!,
        );
      },
      child: child,
    );
  }
}

/// The pages wanting the top bar, the one shown last, and the channel.
class _TopBars {
  _TopBars._() {
    _channel.setMethodCallHandler(_handle);
  }

  static final instance = _TopBars._();
  static const _channel = MethodChannel('memuki/topbar');

  final inset = ValueNotifier<double>(0);
  final _pages = <_NativeTopBarState>[];
  Map<String, Object?>? _sent;

  _NativeTopBarState? get _top => _pages.lastOrNull;

  void activate(_NativeTopBarState page) {
    _pages
      ..remove(page)
      ..add(page);
    _send();
    // Native keeps the last page's state: tell it this one's.
    _channel.invokeMethod<void>('scrolled', page._scrolled);
  }

  void update(_NativeTopBarState page) {
    if (page == _top) _send();
  }

  /// Whether [page] has content scrolled under the bar: iOS fades in a
  /// blur behind it, Android takes the surface colour.
  void scrolled(_NativeTopBarState page, bool scrolled) {
    if (scrolled == page._scrolled) return;
    page._scrolled = scrolled;
    if (page == _top) _channel.invokeMethod<void>('scrolled', scrolled);
  }

  CoveringPages? _covering;

  /// Dims the bar under a dialog's barrier, as the tab bar.
  void dimWith(CoveringPages covering) {
    if (covering == _covering) return;
    _covering?.scrim.removeListener(_sendScrim);
    _covering = covering..scrim.addListener(_sendScrim);
  }

  void _sendScrim() {
    // Desktop has no native bar to dim, nor a channel to answer.
    if (!NativeTabBar.supported) return;
    final covering = _covering!;
    _channel.invokeMethod<void>('scrim', {
      'color': covering.scrim.value?.toARGB32() ?? 0,
      'ms': covering.scrimDuration.inMilliseconds,
    });
  }

  void remove(_NativeTopBarState page) {
    if (!_pages.remove(page)) return;
    _send();
    if (_top case final top?) {
      _channel.invokeMethod<void>('scrolled', top._scrolled);
    }
  }

  void _send() {
    final page = _top;
    if (page == null || !page.mounted) {
      if (_sent != null) _channel.invokeMethod<void>('hide');
      _sent = null;
      return;
    }
    final spec = page.widget.spec;
    final colors = page.context.colors;
    final message = <String, Object?>{
      'id': page._id,
      'title': spec.title,
      'subtitle': ?spec.subtitle,
      'back': spec.onBack != null,
      'close': spec.close,
      'actions': [
        for (final (i, a) in spec.actions.indexed)
          {
            'id': i,
            'label': a.label,
            'icon': ?nativeIconName(a.menu != null ? MemukiIcons.more : a.icon),
            'enabled': a.onPressed != null || a.menu != null,
            'prominent': a.prominent,
            if (a.menu case final menu?)
              'menu': [
                for (final (j, item) in menu.indexed)
                  if (item.isSeparator)
                    {'separator': true}
                  else if (!item.isHeading)
                    {
                      'id': j,
                      'label': item.label,
                      'icon': ?nativeIconName(item.icon),
                      'enabled': item.onPressed != null,
                      'destructive': item.destructive,
                    },
              ],
          },
      ],
      'dark': colors.brightness == Brightness.dark,
      'accent': colors.accent.base.toARGB32(),
      'background': colors.background.toARGB32(),
      'surface': colors.surface.toARGB32(),
      'text': colors.text.toARGB32(),
    };
    // Maps of lists don't compare by value, so compare their text.
    if (message.toString() == _sent.toString()) return;
    _sent = message;
    _channel.invokeMethod<void>('show', message);
  }

  Future<void> _handle(MethodCall call) async {
    final spec = _top?.widget.spec;
    if (spec == null) {
      if (call.method == 'inset') inset.value = (call.arguments as num) * 1.0;
      return;
    }
    switch (call.method) {
      case 'back':
        spec.onBack?.call();
      case 'action':
        spec.actions[call.arguments as int].onPressed?.call();
      case 'menu':
        final [action, item] = (call.arguments as List).cast<int>();
        spec.actions[action].menu?[item].onPressed?.call();
      case 'inset':
        inset.value = (call.arguments as num) * 1.0;
    }
  }
}

/// The name native knows [icon] by, or null to show the label instead
/// (in a menu, no icon).
String? nativeIconName(IconData? icon) =>
    icon == null ? null : _iconNames[icon];

final _iconNames = {
  MemukiIcons.add: 'add',
  MemukiIcons.delete: 'delete',
  MemukiIcons.edit: 'edit',
  MemukiIcons.more: 'more',
  MemukiIcons.close: 'close',
  MemukiIcons.search: 'search',
  MemukiIcons.burned: 'burned',
  MemukiIcons.settings: 'settings',
  MemukiIcons.stats: 'stats',
  MemukiIcons.undo: 'undo',
  MemukiIcons.study: 'study',
  MemukiIcons.history: 'history',
  MemukiIcons.decks: 'decks',
  MemukiIcons.suspend: 'suspend',
  MemukiIcons.bury: 'bury',
  MemukiIcons.moveToDeck: 'move',
  MemukiIcons.drag: 'move',
  MemukiIcons.tag: 'tag',
};

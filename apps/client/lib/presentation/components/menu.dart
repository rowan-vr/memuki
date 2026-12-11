import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../shell/native_dialogs.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'icons.dart';
import 'panel.dart';
import 'pressable.dart';
import 'segmented_choice.dart';

/// Opens a menu of [items] at [position], in global coordinates, as a
/// right-click does. It opens towards the room there is, and closes as a
/// [Menu] does.
void showMenuAt(BuildContext context, Offset position, List<MenuItem> items) {
  if (NativeDialogs.use(context)) {
    return NativeDialogs.menu(context, position & Size.zero, items);
  }
  final overlay = Overlay.of(context);
  final scope = FocusScopeNode(debugLabel: 'Context menu');
  late final OverlayEntry entry;
  void close() {
    if (!entry.mounted) return;
    scope.unfocus();
    entry.remove();
    entry.dispose();
    scope.dispose();
  }

  final box = overlay.context.findRenderObject()! as RenderBox;
  entry = OverlayEntry(
    // The overlay sits above any text style, so it gets one: without it
    // text falls back to the yellow-underlined debug style.
    builder: (context) => DefaultTextStyle(
      style: context.type.body.copyWith(color: context.colors.text),
      child: CustomSingleChildLayout(
        delegate: _AtPoint(box.globalToLocal(position)),
        child: _MenuPanel(
          items: items,
          scope: scope,
          onClose: close,
          maxWidth: _MenuState._maxWidth,
          // Room for every action rather than a scroll, within the window.
          maxHeight: box.size.height - 2 * Spacing.sm,
        ),
      ),
    ),
  );
  overlay.insert(entry);
}

/// Places a menu with its corner at [point], flipped to the other side of
/// it where it would run off the overlay.
class _AtPoint extends SingleChildLayoutDelegate {
  _AtPoint(this.point);

  final Offset point;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = point.dx + child.width > size.width
        ? point.dx - child.width
        : point.dx;
    final y = point.dy + child.height > size.height
        ? point.dy - child.height
        : point.dy;
    return Offset(
      x.clamp(0, (size.width - child.width).clamp(0, size.width)),
      y.clamp(0, (size.height - child.height).clamp(0, size.height)),
    );
  }

  @override
  bool shouldRelayout(_AtPoint old) => old.point != point;
}

/// An entry of a [Menu]. Disabled when [onPressed] is null.
@immutable
class MenuItem {
  const MenuItem({
    required this.label,
    required this.onPressed,
    this.icon,
    this.description,
    this.selected = false,
    this.destructive = false,
    this.shortcut,
  }) : _kind = _MenuItemKind.entry;

  /// A thin line between groups of entries.
  const MenuItem.separator()
    : label = '',
      onPressed = null,
      icon = null,
      description = null,
      selected = false,
      destructive = false,
      shortcut = null,
      _kind = _MenuItemKind.separator;

  /// A caption over the entries, such as what they act on.
  const MenuItem.heading(this.label)
    : onPressed = null,
      icon = null,
      description = null,
      selected = false,
      destructive = false,
      shortcut = null,
      _kind = _MenuItemKind.heading;

  final _MenuItemKind _kind;

  /// Whether this is a [MenuItem.separator].
  bool get isSeparator => _kind == _MenuItemKind.separator;

  /// Whether this is a [MenuItem.heading].
  bool get isHeading => _kind == _MenuItemKind.heading;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// A line under the label saying what the entry does.
  final String? description;

  /// The key that does the same, shown at the end, such as "E".
  final String? shortcut;

  /// Marked with a check, for the current choice of a [MenuChip].
  final bool selected;

  /// In the danger colour, for an entry that deletes something.
  final bool destructive;
}

enum _MenuItemKind { entry, separator, heading }

/// A menu of [items] that opens under the control [builder] draws, when the
/// control calls the toggle it is given. It closes when an item is picked,
/// on a tap outside it, and with Escape.
class Menu extends StatefulWidget {
  const Menu({super.key, required this.items, required this.builder});

  final List<MenuItem> items;
  final Widget Function(BuildContext context, VoidCallback toggle) builder;

  @override
  State<Menu> createState() => _MenuState();
}

class _MenuState extends State<Menu> {
  final _menu = OverlayPortalController();
  final _link = LayerLink();

  /// Unfocused before the menu hides: a focused node that just leaves the
  /// tree never tells its ancestors, so the control's row kept its focus ring.
  final _scope = FocusScopeNode(debugLabel: 'Menu');

  static const _maxWidth = 300.0;

  /// Whether the menu lines up with the control's end rather than its
  /// start, because it would run off the screen.
  var _alignEnd = false;

  /// Whether the menu opens above the control, because there is not room
  /// for it below and there is more above.
  var _above = false;

  void _toggle() {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && NativeDialogs.use(context)) {
      return NativeDialogs.menu(
        context,
        box.localToGlobal(Offset.zero) & box.size,
        widget.items,
      );
    }
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box != null && overlay != null) {
      final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
      final scaler = MediaQuery.textScalerOf(context);
      _alignEnd = topLeft.dx + scaler.scale(_maxWidth) > overlay.size.width;
      // shortcut: estimates the menu's height from its items; measure it if
      // menus with tall entries open on the wrong side.
      final height = math.min(
        scaler.scale(360),
        widget.items.length * scaler.scale(40) + 16,
      );
      final below = overlay.size.height - topLeft.dy - box.size.height;
      _above = below < height && topLeft.dy > below;
    }
    _menu.isShowing ? _hide() : _menu.show();
  }

  void _hide() {
    _scope.unfocus();
    _menu.hide();
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: _link,
    child: OverlayPortal(
      controller: _menu,
      overlayChildBuilder: _buildMenu,
      child: widget.builder(context, _toggle),
    ),
  );

  Widget _buildMenu(BuildContext context) => Positioned(
    left: 0,
    top: 0,
    child: CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: switch ((_above, _alignEnd)) {
        (false, false) => Alignment.bottomLeft,
        (false, true) => Alignment.bottomRight,
        (true, false) => Alignment.topLeft,
        (true, true) => Alignment.topRight,
      },
      followerAnchor: switch ((_above, _alignEnd)) {
        (false, false) => Alignment.topLeft,
        (false, true) => Alignment.topRight,
        (true, false) => Alignment.bottomLeft,
        (true, true) => Alignment.bottomRight,
      },
      offset: Offset(0, _above ? -Spacing.xs : Spacing.xs),
      child: _MenuPanel(
        items: widget.items,
        scope: _scope,
        onClose: _hide,
        maxWidth: _maxWidth,
      ),
    ),
  );
}

/// A menu's list of [items], closed with [onClose] when one is picked, on a
/// tap outside it, and with Escape.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({
    required this.items,
    required this.scope,
    required this.onClose,
    required this.maxWidth,
    this.maxHeight,
  });

  final List<MenuItem> items;

  /// Unfocused before the menu hides: a focused node that just leaves the
  /// tree never tells its ancestors.
  final FocusScopeNode scope;
  final VoidCallback onClose;
  final double maxWidth;

  /// 360 at the normal text size when not given.
  final double? maxHeight;

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) => onClose(),
    child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: FocusScope(
        node: scope,
        autofocus: true,
        child: ConstrainedBox(
          // Wider and taller at a large text size, so labels stay on a line.
          constraints: BoxConstraints(
            minWidth: MediaQuery.textScalerOf(context).scale(160),
            maxWidth: MediaQuery.textScalerOf(context).scale(maxWidth),
            maxHeight: maxHeight ?? MediaQuery.textScalerOf(context).scale(360),
          ),
          child: Panel(
            padding: const EdgeInsets.all(Spacing.xs),
            child: SingleChildScrollView(
              child: IntrinsicWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in items)
                      switch (item._kind) {
                        _MenuItemKind.separator => const MenuSeparator(),
                        _MenuItemKind.heading => MenuHeading(item.label),
                        _MenuItemKind.entry => MenuEntry(
                          item: item,
                          onPressed: item.onPressed == null
                              ? null
                              : () {
                                  onClose();
                                  item.onPressed!();
                                },
                        ),
                      },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A thin line between groups of a menu's entries.
class MenuSeparator extends StatelessWidget {
  const MenuSeparator({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
    child: SizedBox(height: 1, child: ColoredBox(color: context.colors.border)),
  );
}

/// A muted caption over a group of a menu's entries.
class MenuHeading extends StatelessWidget {
  const MenuHeading(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Spacing.sm,
      Spacing.xs,
      Spacing.sm,
      Spacing.xs,
    ),
    child: Text(
      label,
      style: context.type.caption.copyWith(color: context.colors.textMuted),
    ),
  );
}

/// One entry of a menu, or of a list of actions styled as one: its icon,
/// label, and description, tinted on hover and ringed on keyboard focus.
class MenuEntry extends StatelessWidget {
  const MenuEntry({super.key, required this.item, required this.onPressed});

  final MenuItem item;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    final radius = BorderRadius.circular(Radii.sm - 2);
    final enabled = onPressed != null;
    return Pressable(
      onPressed: onPressed,
      selected: item.selected,
      borderRadius: radius,
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        padding: EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: context.layout.dense(Spacing.sm),
        ),
        decoration: BoxDecoration(
          color: state.hovered || state.pressed ? colors.surfaceSunken : null,
          borderRadius: radius,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.icon case final icon?) ...[
              Padding(
                // Centred on the label's first line.
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  icon,
                  size: 18,
                  color: !enabled
                      ? colors.textFaint
                      : item.destructive
                      ? colors.danger
                      : colors.textMuted,
                ),
              ),
              const SizedBox(width: Spacing.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    style: type.label.copyWith(
                      color: !enabled
                          ? colors.textFaint
                          : item.destructive
                          ? colors.danger
                          : colors.text,
                    ),
                  ),
                  if (item.description case final description?)
                    Text(
                      description,
                      style: type.caption.copyWith(color: colors.textMuted),
                    ),
                ],
              ),
            ),
            if (item.shortcut case final shortcut?) ...[
              const SizedBox(width: Spacing.md),
              Text(
                shortcut,
                style: type.caption.copyWith(color: colors.textFaint),
              ),
            ],
            if (item.selected) ...[
              const SizedBox(width: Spacing.sm),
              Icon(MemukiIcons.check, size: 16, color: colors.accent.base),
            ],
          ],
        ),
      ),
    );
  }
}

/// Picks one of a list of options from a [Menu] that opens under it. Shows
/// the selected option's label, or [placeholder] when none of [choices] is
/// selected. Tinted with [tone] when given.
class MenuChip<T> extends StatelessWidget {
  const MenuChip({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    required this.semanticLabel,
    this.placeholder,
    this.tone,
    this.height,
    this.expand = false,
  });

  /// A fixed height, to match the controls beside it in a toolbar.
  final double? height;

  /// Fills the available width, with the arrow at the end.
  final bool expand;

  final List<Choice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// What is picked, for screen readers, such as "Field".
  final String semanticLabel;

  /// Shown when [selected] is not one of [choices]; the selected value as
  /// text when null.
  final String? placeholder;

  final ToneColors? tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final current = choices.where((c) => c.value == selected).firstOrNull;
    final label =
        current?.shortLabel ?? current?.label ?? placeholder ?? '$selected';
    final radius = BorderRadius.circular(Radii.sm);
    final fg =
        tone?.onSoft ?? (current == null ? colors.textMuted : colors.text);
    return Menu(
      items: [
        for (final choice in choices)
          MenuItem(
            label: choice.label,
            icon: choice.icon,
            selected: choice.value == selected,
            onPressed: () => onSelected(choice.value),
          ),
      ],
      builder: (context, toggle) => Pressable(
        onPressed: toggle,
        semanticLabel: '$semanticLabel: $label',
        borderRadius: radius,
        builder: (context, state) => AnimatedContainer(
          duration: Motion.quick,
          // Height only: the Row centres its contents within it, and the
          // chip stays as wide as they are.
          height: height,
          padding: EdgeInsets.symmetric(
            horizontal: Spacing.sm + 2,
            vertical: height == null ? context.layout.dense(Spacing.xs + 2) : 0,
          ),
          decoration: BoxDecoration(
            color: state.hovered || state.pressed
                ? Color.lerp(tone?.soft ?? colors.surfaceSunken, fg, 0.12)
                : tone?.soft ?? colors.surfaceSunken,
            borderRadius: radius,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Flexible(
                fit: expand ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: (expand ? context.type.body : context.type.label)
                      .copyWith(color: fg),
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Icon(MemukiIcons.expand, size: expand ? 18 : 16, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

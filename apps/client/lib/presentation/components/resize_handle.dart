import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';

/// A thin vertical line that resizes what is beside it when dragged
/// sideways. [onResize] gets the horizontal distance moved; [onResized]
/// is called when a drag or key press ends, to save the size.
///
/// Dragging is not the only way: with focus, ← and → resize in steps, and
/// screen readers get increase and decrease actions.
class ResizeHandle extends StatefulWidget {
  const ResizeHandle({
    super.key,
    required this.semanticLabel,
    required this.onResize,
    this.onResized,
    this.line = true,
    this.color,
  });

  /// The line's colour at rest; the border colour by default.
  final Color? color;

  final String semanticLabel;
  final ValueChanged<double> onResize;
  final VoidCallback? onResized;

  /// Whether to draw the line, or only take the space around it, as between
  /// table columns that draw their own.
  final bool line;

  /// How far a key press or screen reader action resizes.
  static const step = 16.0;

  /// The width the handle takes, wider than its line to be easy to hit.
  static const width = 9.0;

  @override
  State<ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<ResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;
  bool _focused = false;

  void _stepBy(double delta) {
    widget.onResize(delta);
    widget.onResized?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = _hovered || _dragging || _focused;
    return Semantics(
      label: widget.semanticLabel,
      onIncrease: () => _stepBy(ResizeHandle.step),
      onDecrease: () => _stepBy(-ResizeHandle.step),
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.resizeColumn,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): _ResizeIntent(-1),
          SingleActivator(LogicalKeyboardKey.arrowRight): _ResizeIntent(1),
        },
        actions: {
          _ResizeIntent: CallbackAction<_ResizeIntent>(
            onInvoke: (intent) => _stepBy(intent.direction * ResizeHandle.step),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (d) => widget.onResize(d.delta.dx),
          onHorizontalDragEnd: (_) {
            setState(() => _dragging = false);
            widget.onResized?.call();
          },
          child: SizedBox(
            width: ResizeHandle.width,
            child: Center(
              child: Container(
                width: active ? 2 : 1,
                color: active
                    ? colors.accent.base
                    : widget.line
                    ? widget.color ?? colors.border
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResizeIntent extends Intent {
  const _ResizeIntent(this.direction);

  final int direction;
}

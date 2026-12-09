import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'icons.dart';
import 'screen.dart';

/// A one-line text field in the look of the app's inputs.
class TextInput extends StatelessWidget {
  const TextInput({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.error,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.icon,
    this.onClear,
    this.clearLabel,
    this.shortcut,
    this.inputFormatters,
    this.style,
  });

  /// Rewrites the text as it is typed, such as a code's capitals and dashes.
  final List<TextInputFormatter>? inputFormatters;

  /// The text's style; the body style when null.
  final TextStyle? style;

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? error;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Shown at the start. With an icon, [label] is shown inside the empty
  /// field instead of above it and the field is shorter, for a compact field
  /// such as a search box in a toolbar.
  final IconData? icon;

  /// Shows a button at the end that clears the field, named [clearLabel]
  /// for screen readers. Hidden when null, such as when the field is empty.
  final VoidCallback? onClear;
  final String? clearLabel;

  /// The keys that focus the field, such as "Ctrl+F", shown at its end as a
  /// key cap while there is no clear button.
  final String? shortcut;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    inputFormatters: inputFormatters,
    style: style ?? context.type.body,
    decoration: InputDecoration(
      labelText: icon == null ? label : null,
      hintText: icon == null ? hint : label,
      prefixIcon: icon == null
          ? null
          : Icon(icon, size: 18, color: context.colors.textMuted),
      prefixIconConstraints: icon == null
          ? null
          : const BoxConstraints(minWidth: 38, minHeight: 36),
      suffixIconConstraints: icon == null
          ? null
          : const BoxConstraints(minHeight: 36, maxHeight: 40),
      // 40 high, the height of the toolbar controls beside it.
      contentPadding: icon == null
          ? null
          : const EdgeInsets.symmetric(vertical: Spacing.sm),
      suffixIcon: onClear != null
          ? IconAction(
              icon: MemukiIcons.close,
              semanticLabel: clearLabel ?? '',
              onPressed: onClear,
            )
          : shortcut == null
          ? null
          : _KeyCap(shortcut!),
      errorText: error,
      isDense: true,
      filled: true,
      fillColor: context.colors.surfaceSunken,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.sm),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// A shortcut shown as a small key, for screen readers left out: the field's
/// action is reachable without it.
class _KeyCap extends StatelessWidget {
  const _KeyCap(this.keys);

  final String keys;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: Spacing.sm),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(Radii.xs),
            ),
            child: Text(
              keys,
              style: context.type.caption.copyWith(color: colors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

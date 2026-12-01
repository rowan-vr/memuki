import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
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
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? error;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Shown at the start. With an icon, [label] is shown inside the empty
  /// field instead of above it, for a compact field such as a search box.
  final IconData? icon;

  /// Shows a button at the end that clears the field, named [clearLabel]
  /// for screen readers. Hidden when null, such as when the field is empty.
  final VoidCallback? onClear;
  final String? clearLabel;

  /// The keys that focus the field, such as "Ctrl+F", shown at its end
  /// while there is no clear button.
  final String? shortcut;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    style: context.type.body,
    decoration: InputDecoration(
      labelText: icon == null ? label : null,
      hintText: icon == null ? hint : label,
      prefixIcon: icon == null
          ? null
          : Icon(icon, size: 18, color: context.colors.textMuted),
      suffixText: onClear == null ? shortcut : null,
      suffixStyle: context.type.caption.copyWith(
        color: context.colors.textFaint,
      ),
      suffixIcon: onClear == null
          ? null
          : IconAction(
              icon: MemukiIcons.close,
              semanticLabel: clearLabel ?? '',
              onPressed: onClear,
            ),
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

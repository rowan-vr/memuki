import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';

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

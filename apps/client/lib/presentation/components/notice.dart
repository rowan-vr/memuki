import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

/// Shows a short [message] about what was just done along the bottom of
/// the screen, with an Undo button when [onUndo] is given. A new notice
/// replaces the one showing. [messenger] shows it, when held from before
/// [context] could go away; it is found from [context] by default.
void showNotice(
  BuildContext context,
  String message, {
  VoidCallback? onUndo,
  ScaffoldMessengerState? messenger,
}) {
  final colors = context.colors;
  messenger = (messenger ?? ScaffoldMessenger.of(context))
    ..hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: context.type.body.copyWith(color: colors.text),
      ),
      action: onUndo == null
          ? null
          : SnackBarAction(
              label: AppLocalizations.of(context).commonUndo,
              textColor: colors.accent.base,
              onPressed: onUndo,
            ),
      behavior: SnackBarBehavior.floating,
      width: 420,
      duration: const Duration(seconds: 6),
      backgroundColor: colors.surfaceRaised,
      elevation: 4,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.xs,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
    ),
  );
}

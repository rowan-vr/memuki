import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'buttons.dart';
import 'icons.dart';
import 'screen.dart';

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
      content: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: context.type.body.copyWith(color: colors.text),
            ),
          ),
          if (onUndo != null)
            QuietButton(
              label: AppLocalizations.of(context).commonUndo,
              onPressed: () {
                messenger!.hideCurrentSnackBar();
                onUndo();
              },
            ),
          // Our own close button: the snack bar's built-in one uses a
          // Material icon, which rendered as the wrong glyph here.
          IconAction(
            icon: MemukiIcons.close,
            semanticLabel: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: messenger.hideCurrentSnackBar,
          ),
        ],
      ),
      behavior: SnackBarBehavior.floating,
      width: 420,
      duration: const Duration(seconds: 6),
      backgroundColor: colors.surfaceRaised,
      elevation: 4,
      padding: const EdgeInsetsDirectional.only(
        start: Spacing.md,
        top: Spacing.xs,
        bottom: Spacing.xs,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
    ),
    // A snack bar fades out over only the first 28% of its exit, so a long
    // exit gives a fade of about a quarter of a second rather than a blink.
    // Both durations given: Flutter replaces its controller, cutting off a
    // notice that is leaving, whenever they differ from the current one's.
    snackBarAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 250),
      reverseDuration: Duration(milliseconds: 900),
    ),
  );
}

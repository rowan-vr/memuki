import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import 'animations.dart';
import 'buttons.dart';
import 'icons.dart';

/// Stands in for content there is none of, such as a deck with nothing left
/// to study or a search with no matches: an [icon], a [title], a line of
/// [body], and [actions] below, centred.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon,
    required this.title,
    this.body,
    this.actions = const [],
  });

  final IconData? icon;
  final String title;
  final String? body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final body = this.body;
    return Center(
      // Scrolls when a large text size makes it taller than its space.
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Entrance(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 32, color: colors.textFaint),
                  const SizedBox(height: Spacing.md),
                ],
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: context.type.title,
                ),
                if (body != null) ...[
                  const SizedBox(height: Spacing.sm),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: context.type.body.copyWith(color: colors.textMuted),
                  ),
                ],
                for (final (i, action) in actions.indexed) ...[
                  SizedBox(height: i == 0 ? Spacing.lg : Spacing.sm),
                  action,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says that something could not be loaded, with a button to [onRetry].
class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      liveRegion: true,
      child: EmptyState(
        icon: MemukiIcons.warning,
        title: l10n.loadErrorTitle,
        body: l10n.loadErrorBody,
        actions: [Button(label: l10n.loadErrorRetry, onPressed: onRetry)],
      ),
    );
  }
}

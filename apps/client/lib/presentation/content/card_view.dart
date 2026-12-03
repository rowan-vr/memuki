import 'package:flutter/material.dart';

import '../../domain/content/card_renderer.dart';
import '../../domain/content/content_node.dart';
import '../../domain/content/mark_kinds.dart';
import '../../domain/content/typed_answer.dart';
import '../../l10n/generated/app_localizations.dart';
import '../components/animations.dart';
import '../components/card_frame.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'content_view.dart';

/// A rendered card in its frame: the front, and when [revealed] the back
/// under it. Each field is styled by its role, and shown as its placement's
/// `display` asks: `badges` shows each `label: value` line as a badge.
///
/// A typed answer is a box on the front, holding [typed], and on the back
/// what was typed compared with the answer. Without [typed], as in a
/// preview, the box is disabled and the back shows the answer.
class CardView extends StatelessWidget {
  const CardView({
    super.key,
    required this.card,
    this.revealed = false,
    this.rendering,
    this.typed,
    this.typedFocus,
    this.onTyped,
  });

  final RenderedCard card;
  final bool revealed;

  /// What is typed in the answer box.
  final TextEditingController? typed;
  final FocusNode? typedFocus;

  /// Called when the typed answer is submitted, such as with Enter.
  final VoidCallback? onTyped;

  /// How marks in the fields are shown; [MarkRendering.builtIn] by default.
  final Map<String, MarkRendering>? rendering;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final marks = {
      ...(rendering ?? MarkRendering.builtIn),
      // The renderer leaves only the card's own deletions as marks: hidden
      // on the front, showing the hint, and shown on the back.
      'cloze': MarkRendering(
        style: (context, _, base) => base.copyWith(
          color: colors.accent.base,
          fontWeight: FontWeight.w700,
          fontVariations: const [FontVariation.weight(700)],
        ),
        span: (context, mark, style, content) => mark.named['hidden'] == 'true'
            ? TextSpan(text: '[${mark.named['hint'] ?? '…'}]', style: style)
            : content,
      ),
      'field': MarkRendering(
        style: (context, mark, base) =>
            roleStyle(context, mark.named['role'], base),
        block: (context, block) => switch (block.mark.named['display']) {
          'badges' => _Badges(
            MarkKinds.builtIn.plainText(block.mark.content ?? const []),
          ),
          _ => null,
        },
      ),
    };
    final typed = this.typed;
    Widget side(List<ContentNode> nodes, {required bool front}) => ContentView(
      nodes,
      textAlign: TextAlign.center,
      rendering: {
        ...marks,
        'type': MarkRendering(
          // Once revealed, the back compares what was typed instead.
          block: (context, block) => front && revealed
              ? const SizedBox.shrink()
              : front
              ? _TypeBox(
                  controller: typed,
                  focusNode: typedFocus,
                  enabled: typed != null,
                  onSubmitted: onTyped,
                )
              : typed == null || typed.text.trim().isEmpty
              ? null
              : _TypedComparison(
                  typed: typed.text,
                  answer: MarkKinds.builtIn.plainText(
                    block.mark.content ?? const [],
                  ),
                ),
        ),
      },
    );
    return CardFrame(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          // Clear of the notecard's ruled header.
          Spacing.xxl + Spacing.lg,
          Spacing.lg,
          Spacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            side(card.front, front: true),
            if (revealed)
              Entrance(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.border,
                      ),
                    ),
                    side(card.back, front: false),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// How a field placed in [role] looks on a card, from the text around it.
/// A role without its own styling, or none, keeps [base].
TextStyle roleStyle(BuildContext context, String? role, TextStyle base) {
  final colors = context.colors;
  return switch (role) {
    'prompt' => base.copyWith(fontSize: 44, height: 1.3),
    'reading' => base.copyWith(fontSize: 18, color: colors.textMuted),
    'answer' => context.type.title,
    'example' => base.copyWith(color: colors.textMuted),
    _ => base,
  };
}

/// The box a typed answer goes in.
class _TypeBox extends StatelessWidget {
  const _TypeBox({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSubmitted,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool enabled;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // A ruled line on the card to write on, in the accent while focused.
    UnderlineInputBorder line(Color color, double width) =>
        UnderlineInputBorder(
          borderSide: BorderSide(color: color, width: width),
        );
    // Its own section of the card, under a rule like the back's.
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Spacing.md, bottom: Spacing.lg),
          child: Divider(height: 1, thickness: 1, color: colors.border),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            children: [
              TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                textAlign: TextAlign.center,
                onSubmitted: (_) => onSubmitted?.call(),
                // The leading split evenly and a cursor the size of the
                // type keep the cursor level with the text, clear of the line.
                style: context.type.title.copyWith(
                  color: colors.text,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
                cursorHeight: context.type.title.fontSize,
                cursorColor: colors.accent.base,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.only(
                    top: Spacing.xs,
                    bottom: Spacing.sm + Spacing.xs,
                  ),
                  enabledBorder: line(colors.border, 1),
                  disabledBorder: line(colors.border, 1),
                  focusedBorder: line(colors.accent.base, 2),
                ),
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                AppLocalizations.of(context).studyTypeHint,
                style: context.type.caption.copyWith(color: colors.textFaint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What was [typed] over the [answer]: typed characters that are right in
/// the colour of a good grade and wrong ones struck through, and the
/// answer's characters that were missed in the colour of again.
class _TypedComparison extends StatelessWidget {
  const _TypedComparison({required this.typed, required this.answer});

  final String typed;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = context.type.title;
    final parts = compareTyped(typed, answer);
    TextSpan span(String text, TypedPart part, {required bool answerLine}) =>
        TextSpan(
          text: text,
          style: switch (part) {
            TypedPart.right when answerLine => null,
            TypedPart.right => TextStyle(color: colors.good.base),
            TypedPart.wrong => TextStyle(
              color: colors.again.base,
              decoration: TextDecoration.lineThrough,
            ),
            TypedPart.missing => TextStyle(
              color: colors.again.base,
              decoration: TextDecoration.underline,
            ),
          },
        );
    final allRight = parts.every((p) => p.$2 == TypedPart.right);
    return Column(
      children: [
        Text.rich(
          TextSpan(
            children: [
              for (final (text, part) in parts)
                if (part != TypedPart.missing)
                  span(text, part, answerLine: false),
            ],
          ),
          textAlign: TextAlign.center,
          style: base,
        ),
        if (!allRight)
          Text.rich(
            TextSpan(
              children: [
                for (final (text, part) in parts)
                  if (part != TypedPart.wrong)
                    span(text, part, answerLine: true),
              ],
            ),
            textAlign: TextAlign.center,
            style: base,
          ),
      ],
    );
  }
}

/// Each line of [text] as a badge: a `label: value` line as its label and
/// value side by side, and any other line as it is.
class _Badges extends StatelessWidget {
  const _Badges(this.text);

  final String text;

  static final _pair = RegExp(r'^([^:：]+)[:：]\s*(.+)$');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    final tone = colors.swatches[MemukiAccent.green]!;
    final radius = BorderRadius.circular(Radii.xs);
    Widget part(String text, Color background, Color foreground, bool bold) =>
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.xs + 2,
            vertical: 2,
          ),
          color: background,
          child: Text(
            text,
            style: type.caption.copyWith(
              color: foreground,
              fontWeight: bold ? FontWeight.w700 : null,
              fontVariations: bold ? const [FontVariation.weight(700)] : null,
            ),
          ),
        );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Spacing.xs,
      runSpacing: Spacing.xs,
      children: [
        for (final line in text.split('\n').map((l) => l.trim()))
          if (line.isNotEmpty)
            ClipRRect(
              borderRadius: radius,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: switch (_pair.firstMatch(line)) {
                  final m? => [
                    part(m[1]!.trim(), tone.base, tone.onBase, true),
                    part(m[2]!.trim(), tone.soft, tone.onSoft, false),
                  ],
                  null => [part(line, tone.soft, tone.onSoft, false)],
                },
              ),
            ),
      ],
    );
  }
}

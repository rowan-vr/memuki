import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/generated/app_localizations.dart';
import '../settings/review_shortcuts.dart' show KeyChord;
import '../shell/native_dialogs.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'buttons.dart';
import 'rows.dart';
import 'segmented_choice.dart';

/// Asks to confirm an action, such as removing something, with [title],
/// [message], and a button labelled [confirm] beside Cancel. Completes with
/// whether it was confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
}) async {
  if (NativeDialogs.use(context)) {
    final (action, _) = await NativeDialogs.alert(
      context,
      title: title,
      message: message,
      actions: [
        _cancel(context),
        (label: confirm, style: AlertStyle.preferred, enabled: true),
      ],
    );
    return action == 1;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _DialogFrame(
      title: title,
      body: Text(
        message,
        style: context.type.body.copyWith(color: context.colors.textMuted),
      ),
      confirm: confirm,
      onConfirm: () => Navigator.of(context).pop(true),
    ),
  );
  return confirmed ?? false;
}

/// Like [confirm], with a second action labelled [alternative] between a
/// grey Cancel and [confirm], in the danger colour when
/// [alternativeDestructive]. [warning], if any, stands apart under
/// [message]. Completes with true for [confirm], false for [alternative],
/// and null when cancelled.
Future<bool?> confirmOr(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  required String alternative,
  bool alternativeDestructive = false,
  String? warning,
}) async {
  if (NativeDialogs.use(context)) {
    final (action, _) = await NativeDialogs.alert(
      context,
      title: title,
      message: [message, ?warning].join('\n\n'),
      actions: [
        _cancel(context),
        (
          label: alternative,
          style: alternativeDestructive
              ? AlertStyle.destructive
              : AlertStyle.normal,
          enabled: true,
        ),
        (label: confirm, style: AlertStyle.preferred, enabled: true),
      ],
    );
    return switch (action) {
      1 => false,
      2 => true,
      _ => null,
    };
  }
  return showDialog<bool>(
    context: context,
    builder: (context) => _DialogFrame(
      title: title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: context.type.body.copyWith(color: context.colors.textMuted),
          ),
          if (warning != null) ...[
            const SizedBox(height: Spacing.md),
            Text(
              warning,
              style: context.type.bodyStrong.copyWith(
                color: context.colors.text,
              ),
            ),
          ],
        ],
      ),
      confirm: confirm,
      onConfirm: () => Navigator.of(context).pop(true),
      alternative: alternative,
      alternativeDestructive: alternativeDestructive,
      onAlternative: () => Navigator.of(context).pop(false),
    ),
  );
}

AlertAction _cancel(BuildContext context) => (
  label: AppLocalizations.of(context).commonCancel,
  style: AlertStyle.cancel,
  enabled: true,
);

/// Asks for a name, such as of a new deck, in a field labelled [label] that
/// starts with [initial]. Completes with the name, trimmed, or null when
/// cancelled. [confirm] waits until the name is not empty.
Future<String?> promptName(
  BuildContext context, {
  required String title,
  required String label,
  required String confirm,
  String initial = '',
}) async {
  if (NativeDialogs.use(context)) {
    final (action, name) = await NativeDialogs.alert(
      context,
      title: title,
      field: (label, initial),
      actions: [
        _cancel(context),
        (label: confirm, style: AlertStyle.preferred, enabled: true),
      ],
    );
    return action == 1 && name.isNotEmpty ? name : null;
  }
  return showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(
      title: title,
      label: label,
      confirm: confirm,
      initial: initial,
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.label,
    required this.confirm,
    required this.initial,
  });

  final String title;
  final String label;
  final String confirm;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _DialogFrame(
      title: widget.title,
      body: TextField(
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
        style: context.type.body,
        decoration: InputDecoration(
          labelText: widget.label,
          isDense: true,
          filled: true,
          fillColor: context.colors.surfaceSunken,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      confirm: widget.confirm,
      onConfirm: _controller.text.trim().isEmpty ? null : _submit,
    ),
  );
}

/// Asks to pick one of [choices], each a row to tap. Completes with the
/// choice picked, or null when cancelled.
Future<Choice<T>?> choose<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
}) async {
  if (NativeDialogs.use(context)) {
    // shortcut: an action sheet has no second line, so iOS drops each
    // choice's detail; give them a list of their own if one is needed.
    final (action, _) = await NativeDialogs.alert(
      context,
      title: title,
      sheet: true,
      actions: [
        for (final c in choices)
          (label: c.label, style: AlertStyle.normal, enabled: c.enabled),
        _cancel(context),
      ],
    );
    return action != null && action < choices.length ? choices[action] : null;
  }
  return showDialog<Choice<T>>(
    context: context,
    builder: (context) => _DialogFrame(
      title: title,
      body: Flexible(
        child: SingleChildScrollView(
          child: RowGroup(
            children: [
              for (final choice in choices)
                Opacity(
                  opacity: choice.enabled ? 1 : 0.5,
                  child: ListRow(
                    title: choice.label,
                    subtitle: choice.detail,
                    leading: choice.icon == null
                        ? null
                        : Icon(choice.icon, color: context.colors.textMuted),
                    trailing: const SizedBox.shrink(),
                    onTap: choice.enabled
                        ? () => Navigator.of(context).pop(choice)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A dialog with [title] over [body], and Cancel beside a button labelled
/// [confirm] when there is one.
/// Shows [body] under [title], with a button labelled [close], Close by
/// default, and optionally a quiet [alternative] and a main [action] beside
/// it, in one row.
Future<void> showDetails(
  BuildContext context, {
  required String title,
  required Widget body,
  String? close,
  String? alternative,
  VoidCallback? onAlternative,
  String? action,
  VoidCallback? onAction,
}) => showDialog<void>(
  context: context,
  builder: (context) => _DialogFrame(
    title: title,
    body: body,
    cancel: close ?? AppLocalizations.of(context).commonClose,
    alternative: alternative,
    onAlternative: onAlternative,
    confirm: action,
    onConfirm: onAction,
  ),
);

/// Waits for a key press, with [title] and [message], and completes with the
/// key and the modifiers held. Modifier keys alone are ignored; Esc cancels,
/// and Tab is left to move focus.
Future<KeyChord?> captureKey(
  BuildContext context, {
  required String title,
  required String message,
}) => showDialog<KeyChord>(
  context: context,
  builder: (context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) {
      final key = event.logicalKey;
      if (event is! KeyDownEvent ||
          key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.tab) {
        return KeyEventResult.ignored;
      }
      if (LogicalKeyboardKey.collapseSynonyms({key}).any(_modifiers.contains)) {
        return KeyEventResult.handled;
      }
      final keyboard = HardwareKeyboard.instance;
      Navigator.of(context).pop((
        key: key,
        control: keyboard.isControlPressed,
        shift: keyboard.isShiftPressed,
        alt: keyboard.isAltPressed,
        meta: keyboard.isMetaPressed,
      ));
      return KeyEventResult.handled;
    },
    child: _DialogFrame(
      title: title,
      body: Text(message, style: context.type.body),
    ),
  ),
);

final _modifiers = {
  LogicalKeyboardKey.control,
  LogicalKeyboardKey.shift,
  LogicalKeyboardKey.alt,
  LogicalKeyboardKey.meta,
};

class _DialogFrame extends StatelessWidget {
  const _DialogFrame({
    required this.title,
    required this.body,
    this.confirm,
    this.onConfirm,
    this.cancel,
    this.alternative,
    this.alternativeDestructive = false,
    this.onAlternative,
  });

  final String title;
  final Widget body;

  /// The dismiss button's label; Cancel by default.
  final String? cancel;
  final String? confirm;
  final VoidCallback? onConfirm;

  /// A second action, as a quiet button before [confirm].
  final String? alternative;
  final bool alternativeDestructive;
  final VoidCallback? onAlternative;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(color: colors.border),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          // Wider with a second action, so the three buttons fit one line.
          maxWidth: MediaQuery.textScalerOf(context)
              .scale(alternative == null ? 420 : 520),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: context.type.title.copyWith(color: colors.text),
              ),
              const SizedBox(height: Spacing.sm),
              body,
              const SizedBox(height: Spacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                // More room between three buttons.
                spacing: alternative == null ? Spacing.sm : Spacing.md,
                runSpacing: Spacing.sm,
                children: [
                  QuietButton(
                    label: cancel ?? l10n.commonCancel,
                    onPressed: () => Navigator.of(context).pop(),
                    // Grey beside two weightier choices.
                    tone: alternative == null
                        ? QuietTone.accent
                        : QuietTone.neutral,
                  ),
                  if (alternative case final alternative?)
                    QuietButton(
                      label: alternative,
                      onPressed: onAlternative,
                      tone: alternativeDestructive
                          ? QuietTone.danger
                          : QuietTone.accent,
                    ),
                  if (confirm case final confirm?)
                    Button(label: confirm, onPressed: onConfirm),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

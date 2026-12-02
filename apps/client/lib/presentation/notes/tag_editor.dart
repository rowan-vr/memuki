import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/providers.dart';
import '../components/icons.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

final tagsProvider = StreamProvider.family<List<Tag>, CollectionId>(
  (ref, collection) => ref.watch(tagRepositoryProvider).watchTags(collection),
);

/// [tag]'s name after those of the tags above it, e.g. "verbs › godan".
String tagPath(Tag tag, Map<TagId, Tag> byId) {
  final names = [tag.name];
  var parent = tag.parentId;
  // A cycle in corrupt data stops at the depth the tree does.
  for (var depth = 0; parent != null && depth < 64; depth++) {
    final above = byId[parent];
    if (above == null) break;
    names.insert(0, above.name);
    parent = above.parentId;
  }
  return names.join(' › ');
}

/// What a suggestion under the tag input adds: a tag of the collection, or
/// a new one at the [path] typed, [name] being how it reads.
typedef _Option = ({Tag? tag, String name, List<String> path});

/// What separates a tag from the one below it where a path is typed.
final _levels = RegExp(r'\s*(?:::|/|>|›)\s*');

/// The names of a typed path, e.g. "verbs/godan" or "verbs > godan".
List<String> tagSegments(String text) => [
  for (final s in text.split(_levels))
    if (s.trim().isNotEmpty) s.trim(),
];

/// Whether every word of [query] appears in [path], in order, so "verbs
/// godan" finds "verbs › godan".
bool _matches(String path, List<String> words) {
  var at = 0;
  for (final word in words) {
    final i = path.indexOf(word, at);
    if (i < 0) return false;
    at = i + word.length;
  }
  return true;
}

/// The note's [tags] as chips in a bar styled as a field, each removed with
/// its ×, and an input after them that suggests the collection's [all]
/// tags as it is typed, matching each word typed along their paths. Enter
/// adds the suggestion highlighted, which is a new tag when the path typed
/// matches none exactly: "verbs/godan", "verbs > godan", or "verbs::godan"
/// makes godan below verbs. Backspace in the empty input removes the last
/// chip.
class TagEditor extends StatefulWidget {
  const TagEditor({
    super.key,
    required this.tags,
    required this.all,
    required this.onAdd,
    required this.onAddNew,
    required this.onRemove,
  });

  final List<Tag> tags;
  final List<Tag> all;
  final ValueChanged<Tag> onAdd;

  /// Called with the path of a tag to make, from the root: the tags along
  /// it that do not exist are made too.
  final ValueChanged<List<String>> onAddNew;
  final ValueChanged<Tag> onRemove;

  @override
  State<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<TagEditor> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  static const _suggestions = 8;

  /// Picks the highlighted suggestion, as the autocomplete gives it.
  VoidCallback? _submit;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Map<TagId, Tag> get _byId => {for (final t in widget.all) t.id: t};

  Iterable<_Option> _options(String text) {
    final words = [
      for (final w in text.toLowerCase().split(RegExp(r'[\s/>›:]+')))
        if (w.isNotEmpty) w,
    ];
    if (words.isEmpty) return const [];
    final byId = _byId;
    final present = {for (final t in widget.tags) t.id};
    final path = tagSegments(text);
    final typed = path.join(' › ');
    final matches = [
      for (final tag in widget.all)
        if (!present.contains(tag.id))
          if (tagPath(tag, byId) case final p
              when _matches(p.toLowerCase(), words))
            (tag: tag, name: p, path: const <String>[]),
    ]..sort((a, b) => a.name.length.compareTo(b.name.length));
    final exists = [
      ...widget.all,
      ...widget.tags,
    ].any((t) => tagPath(t, byId).toLowerCase() == typed.toLowerCase());
    return [
      ...matches.take(_suggestions),
      if (!exists) (tag: null, name: typed, path: path),
    ];
  }

  void _pick(_Option option) {
    if (option.tag case final tag?) {
      widget.onAdd(tag);
    } else {
      widget.onAddNew(option.path);
    }
    // Autocomplete puts the option's text in the input once picked.
    WidgetsBinding.instance.addPostFrameCallback((_) => _input.clear());
    _focus.requestFocus();
  }

  /// Enter is taken here, before the screens around the input see it: the
  /// browser opens the selected note with it.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (enter) {
      if (event is! KeyUpEvent && _input.text.trim().isNotEmpty) {
        _submit?.call();
      }
      return KeyEventResult.handled;
    }
    if (event is! KeyUpEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _input.text.isEmpty &&
        widget.tags.isNotEmpty) {
      widget.onRemove(widget.tags.last);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final byId = _byId;
    return GestureDetector(
      // A tap on the bar's free space goes to the input.
      onTap: _focus.requestFocus,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Wrap(
          spacing: Spacing.xs,
          runSpacing: Spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final tag in widget.tags)
              _Chip(
                label: tagPath(tag, byId),
                removeLabel: l10n.noteEditorRemoveTag(tag.name),
                onRemove: () => widget.onRemove(tag),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 140, maxWidth: 260),
              child: IntrinsicWidth(
                child: RawAutocomplete<_Option>(
                  textEditingController: _input,
                  focusNode: _focus,
                  displayStringForOption: (o) => o.name,
                  optionsBuilder: (value) => _options(value.text),
                  onSelected: _pick,
                  fieldViewBuilder: (context, controller, focus, submit) {
                    _submit = submit;
                    return Focus(
                      onKeyEvent: _key,
                      skipTraversal: true,
                      child: TextField(
                        controller: controller,
                        focusNode: focus,
                        onSubmitted: (_) => submit(),
                        style: context.type.body,
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: Spacing.xs,
                            vertical: Spacing.xs,
                          ),
                          hintText: widget.tags.isEmpty
                              ? l10n.noteEditorAddTags
                              : l10n.noteEditorAddTag,
                          hintStyle: context.type.body.copyWith(
                            color: colors.textFaint,
                          ),
                        ),
                      ),
                    );
                  },
                  optionsViewBuilder: (context, select, options) =>
                      _Suggestions(
                        options: options.toList(),
                        onSelected: select,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tag on the note: its path, and × to remove it.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.removeLabel,
    required this.onRemove,
  });

  final String label;
  final String removeLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsetsDirectional.only(
        start: Spacing.sm + 2,
        end: 2,
        top: 2,
        bottom: 2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(MemukiIcons.tag, size: 14, color: colors.textMuted),
          const SizedBox(width: Spacing.xs),
          Text(label, style: context.type.label),
          const SizedBox(width: 2),
          Pressable(
            onPressed: onRemove,
            semanticLabel: removeLabel,
            borderRadius: BorderRadius.circular(Radii.pill),
            builder: (context, state) => AnimatedContainer(
              duration: Motion.quick,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: state.hovered ? colors.surfaceSunken : null,
                shape: BoxShape.circle,
              ),
              child: Icon(
                MemukiIcons.close,
                size: 14,
                color: state.hovered ? colors.text : colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The suggestions under the tag input, the highlighted one tinted.
class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.options, required this.onSelected});

  final List<_Option> options;
  final ValueChanged<_Option> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final highlighted = AutocompleteHighlightedOption.of(context);
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
        child: Panel(
          padding: const EdgeInsets.all(Spacing.xs),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, option) in options.indexed)
                  Pressable(
                    onPressed: () => onSelected(option),
                    borderRadius: BorderRadius.circular(Radii.sm - 2),
                    builder: (context, state) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.sm,
                        vertical: Spacing.xs + 2,
                      ),
                      decoration: BoxDecoration(
                        color: i == highlighted || state.hovered
                            ? colors.surfaceSunken
                            : null,
                        borderRadius: BorderRadius.circular(Radii.sm - 2),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            option.tag == null
                                ? MemukiIcons.add
                                : MemukiIcons.tag,
                            size: 16,
                            color: colors.textMuted,
                          ),
                          const SizedBox(width: Spacing.sm),
                          Flexible(
                            child: Text(
                              option.tag == null
                                  ? l10n.noteEditorNewTag(option.name)
                                  : option.name,
                              style: context.type.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

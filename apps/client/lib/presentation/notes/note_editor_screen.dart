import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/card_generation.dart';
import '../../domain/collection.dart';
import '../../domain/content/card_renderer.dart';
import '../../domain/content/content_node.dart';
import '../../domain/content/content_parser.dart';
import '../../domain/content/content_writer.dart';
import '../../domain/content/mark_kinds.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/buttons.dart';
import '../components/card_frame.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../content/card_view.dart';
import '../content/field_controller.dart';
import '../content/field_editor.dart';
import '../content/mark_editing.dart';
import '../note_types/note_types_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'tag_editor.dart';

/// The decks of a collection, by name, as they change.
final decksProvider = StreamProvider.family<List<Deck>, CollectionId>(
  (ref, collection) =>
      ref.watch(collectionRepositoryProvider).watchDecks(collection),
);

/// The device preference holding the note type last added to.
const lastNoteTypeKey = 'notes.lastNoteType';

/// The device preference holding the deck last added to.
const lastDeckKey = 'notes.lastDeck';

/// The fields whose text stays for the next note after adding one, by ID,
/// comma-separated.
const pinnedFieldsKey = 'notes.pinnedFields';

/// Whether a new note's tags stay for the next one: 'false' or not.
const pinnedTagsKey = 'notes.pinnedTags';

/// The notes of a collection changed most recently, newest first.
final _recentNotesProvider = StreamProvider.autoDispose
    .family<List<Note>, CollectionId>(
      (ref, collection) =>
          ref.watch(noteRepositoryProvider).watchRecentNotes(collection, 10),
    );

/// Adds a note, or edits the one with [id]: a field editor for each of its
/// note type's fields, and a preview of the cards it makes.
///
/// A new note is added to the note type and deck picked, which are
/// remembered for the next; the fields are then cleared for it. Saving
/// waits until every required field is filled and the note makes a card.
/// A duplicate, and marks a field does not allow, only warn.
class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({
    super.key,
    this.id,
    this.dirty,
    this.onDeleted,
    this.onClose,
    this.card,
    this.deckId,
  });

  final NoteId? id;

  /// For a new note, the deck it starts in, instead of the last one used.
  final DeckId? deckId;

  /// The card whose preview shows first, by template and cloze number, as
  /// when the note was opened from that card.
  final (StudyCardTemplateId, int)? card;

  /// Set to whether there are unsaved changes, for an editor shown beside
  /// other content, where leaving does not go through a pop.
  final ValueNotifier<bool>? dirty;

  /// Called after the note is deleted; goes Home when null.
  final VoidCallback? onDeleted;

  /// Shows a close button that calls this in place of the back button, for
  /// an editor shown beside other content.
  final VoidCallback? onClose;

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  CollectionId? _collection;
  NoteTypeId? _typeId;
  DeckId? _deckId;

  /// The note as last saved, when editing one.
  Note? _saved;

  /// The note type the note was loaded with, until the stream of note
  /// types has one.
  NoteType? _loadedType;

  final _controllers = <FieldDefinitionId, FieldController>{};

  /// The note's tags as edited, and as last saved. Tags made here, and the
  /// tags above them made with them, are [_newTags] until saving makes
  /// them, parents first. A new note's tags stay for the next one after it
  /// is added.
  List<Tag> _tags = [];
  Set<TagId> _savedTags = {};
  final _newTags = <TagId, Tag>{};
  bool _started = false;
  bool _loaded = false;
  bool _busy = false;
  bool _duplicate = false;

  /// The fields kept for the next note after adding (see [pinnedFieldsKey]).
  late Set<String> _pinned = {
    ...?ref
        .read(devicePreferencesProvider)
        .getString(pinnedFieldsKey)
        ?.split(',')
        .where((id) => id.isNotEmpty),
  };

  /// Whether the tags stay for the next note after adding.
  late bool _pinTags =
      ref.read(devicePreferencesProvider).getString(pinnedTagsKey) != 'false';

  void _togglePinTags() {
    setState(() => _pinTags = !_pinTags);
    unawaited(
      ref.read(devicePreferencesProvider).setString(pinnedTagsKey, '$_pinTags'),
    );
  }

  void _togglePin(FieldDefinitionId id) {
    setState(() {
      if (!_pinned.remove(id.value)) _pinned = {..._pinned, id.value};
    });
    unawaited(
      ref
          .read(devicePreferencesProvider)
          .setString(pinnedFieldsKey, _pinned.join(',')),
    );
  }

  /// The value the duplicate check last ran on.
  String? _checked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load(AppLocalizations.of(context));
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load(AppLocalizations l10n) async {
    final collection = await ref.read(activeCollectionProvider(l10n).future);
    final id = widget.id;
    if (id != null) {
      final note = await ref.read(noteRepositoryProvider).note(id);
      final type = note == null
          ? null
          : await ref
                .read(noteTypeRepositoryProvider)
                .noteType(note.noteTypeId);
      if (!mounted || note == null || type == null) return;
      final tagIds = await ref.read(noteRepositoryProvider).tagIds(note.id);
      final all = await ref.read(tagRepositoryProvider).tags(collection);
      if (!mounted) return;
      setState(() {
        _tags = [
          for (final t in all)
            if (tagIds.contains(t.id)) t,
        ];
        _savedTags = tagIds;
        _collection = collection;
        _saved = note;
        _loadedType = type;
        _typeId = type.id;
        _fill(note.fields);
        _loaded = true;
      });
      await _checkDuplicate();
      return;
    }
    final prefs = ref.read(devicePreferencesProvider);
    final types = await ref
        .read(noteTypeRepositoryProvider)
        .noteTypes(collection);
    final decks = await ref
        .read(collectionRepositoryProvider)
        .decks(collection);
    final lastType = prefs.getString(lastNoteTypeKey);
    final lastDeck = prefs.getString(lastDeckKey);
    final type =
        types.where((t) => t.id.value == lastType).firstOrNull ??
        types.firstOrNull;
    final deck =
        decks.where((d) => d.id == widget.deckId).firstOrNull?.id ??
        decks.where((d) => d.id.value == lastDeck).firstOrNull?.id ??
        (type == null
            ? null
            : await ref
                  .read(noteServiceProvider)
                  .defaultDeck(collection, l10n.deckDefaultName));
    if (!mounted) return;
    setState(() {
      _collection = collection;
      _loadedType = type;
      _typeId = type?.id;
      _deckId = deck;
      _loaded = true;
    });
  }

  /// The note type being edited, as it is now. In build, changes to it
  /// rebuild the editor.
  NoteType? _currentType({bool watch = false}) {
    final collection = _collection;
    if (collection == null) return _loadedType;
    final provider = noteTypesProvider(collection);
    final types = (watch ? ref.watch(provider) : ref.read(provider)).value;
    return types?.where((t) => t.id == _typeId).firstOrNull ?? _loadedType;
  }

  /// Puts [values] in the field editors, making those that are missing.
  void _fill(Map<FieldDefinitionId, String> values) {
    // The editors let go of the old controllers when they rebuild.
    final old = [..._controllers.values];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
    _controllers.clear();
    for (final MapEntry(:key, :value) in values.entries) {
      _controllers[key] = _newController(parseContent(value).nodes);
    }
  }

  FieldController _newController(List<ContentNode> nodes) =>
      FieldController(nodes)..addListener(_changed);

  FieldController _controller(FieldDefinitionId id) =>
      _controllers[id] ??= _newController(const []);

  void _changed() {
    setState(() {});
    _checkDuplicate();
  }

  /// The note's values as written, leaving out empty fields.
  Map<FieldDefinitionId, String> _values(NoteType type) => {
    for (final field in type.fields)
      if (_controllers[field.id]?.nodes case final nodes?
          when !isEmptyContent(nodes))
        field.id: writeContent(nodes),
  };

  Note _note(NoteType type) => Note(
    id: _saved?.id ?? NoteId.generate(),
    collectionId: type.collectionId,
    noteTypeId: type.id,
    fields: _values(type),
    source: _saved?.source ?? SourceAttribution(kind: SourceKind.manual),
  );

  bool _dirty(NoteType type) {
    final values = _values(type);
    final saved = _saved;
    if (saved == null) return values.isNotEmpty;
    return !mapEquals(values, saved.fields) ||
        !setEquals({for (final t in _tags) t.id}, _savedTags);
  }

  void _addTag(Tag tag) => setState(() {
    if (!_tags.any((t) => t.id == tag.id)) _tags = [..._tags, tag];
  });

  /// Adds the tag at [path] from the root, making the tags along it that
  /// do not exist yet on save.
  void _addNewTag(List<String> path, List<Tag> all) {
    final known = [...all, ..._newTags.values];
    TagId? parent;
    Tag? tag;
    for (final name in path) {
      final lower = name.toLowerCase();
      tag = known
          .where((t) => t.parentId == parent && t.name.toLowerCase() == lower)
          .firstOrNull;
      if (tag == null) {
        tag = Tag(
          id: TagId.generate(),
          collectionId: _collection!,
          parentId: parent,
          name: name,
        );
        _newTags[tag.id] = tag;
        known.add(tag);
      }
      parent = tag.id;
    }
    if (tag != null) _addTag(tag);
  }

  void _removeTag(Tag tag) => setState(() {
    _tags = [
      for (final t in _tags)
        if (t.id != tag.id) t,
    ];
  });

  /// Makes the tags new here, then attaches and detaches the note's tags
  /// to match [_tags].
  Future<void> _saveTags(NoteId noteId) async {
    final tagRepo = ref.read(tagRepositoryProvider);
    final notes = ref.read(noteRepositoryProvider);
    // Only the new tags still on the note, and those above them.
    final needed = <TagId>{};
    for (final tag in _tags) {
      for (TagId? id = tag.id; id != null && _newTags.containsKey(id);) {
        needed.add(id);
        id = _newTags[id]!.parentId;
      }
    }
    for (final tag in _newTags.values) {
      if (needed.contains(tag.id)) await tagRepo.createTag(tag);
    }
    _newTags.clear();
    final ids = {for (final t in _tags) t.id};
    for (final id in ids.difference(_savedTags)) {
      await notes.addTag(noteId, id);
    }
    for (final id in _savedTags.difference(ids)) {
      await notes.removeTag(noteId, id);
    }
  }

  Future<void> _checkDuplicate() async {
    final type = _currentType();
    final fieldId = type?.duplicateCheck;
    if (type == null || fieldId == null) return;
    final value = _values(type)[fieldId] ?? '';
    if (value == _checked) return;
    _checked = value;
    final duplicate = await ref
        .read(noteServiceProvider)
        .isDuplicate(_note(type), type);
    if (mounted && _checked == value) setState(() => _duplicate = duplicate);
  }

  Future<void> _save(NoteType type) async {
    final note = _note(type);
    final service = ref.read(noteServiceProvider);
    setState(() => _busy = true);
    try {
      if (_saved == null) {
        await service.createNote(note, _deckId!);
        await _saveTags(note.id);
        final prefs = ref.read(devicePreferencesProvider);
        await prefs.setString(lastNoteTypeKey, type.id.value);
        await prefs.setString(lastDeckKey, _deckId!.value);
        if (!mounted) return;
        setState(() {
          _fill({
            for (final MapEntry(:key, :value) in note.fields.entries)
              if (_pinned.contains(key.value)) key: value,
          });
          if (!_pinTags) {
            _tags = [];
            _savedTags = {};
          }
          _duplicate = false;
          _checked = null;
        });
        final notes = ref.read(noteRepositoryProvider);
        showNotice(
          context,
          AppLocalizations.of(context).noteEditorAdded,
          onUndo: () => unawaited(notes.deleteNote(note.id)),
        );
      } else {
        await service.updateNote(note);
        await _saveTags(note.id);
        if (mounted) {
          setState(() {
            _saved = note;
            _savedTags = {for (final t in _tags) t.id};
          });
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final ok = await confirm(
      context,
      title: l10n.noteEditorDeleteTitle,
      message: l10n.noteEditorDeleteBody,
      confirm: l10n.noteTypeDeleteConfirm,
    );
    if (!ok || !mounted) return;
    await ref.read(noteRepositoryProvider).deleteNote(_saved!.id);
    widget.dirty?.value = false;
    if (!mounted) return;
    if (widget.onDeleted case final onDeleted?) {
      onDeleted();
    } else {
      const HomeRoute().go(context);
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final discard = await confirm(
      context,
      title: l10n.noteTypeDiscardTitle,
      message: l10n.noteEditorDiscardBody,
      confirm: l10n.noteTypeDiscard,
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  void _pickType(NoteType type) => setState(() {
    // Values carry over to fields of the same name.
    final old = _currentType();
    final byName = {
      if (old != null)
        for (final f in old.fields)
          if (_controllers[f.id] case final c?) f.name: c.nodes,
    };
    final values = {
      for (final f in type.fields)
        if (byName[f.name] case final nodes?) f.id: writeContent(nodes),
    };
    _typeId = type.id;
    _fill(values);
    _checked = null;
    _duplicate = false;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = widget.id == null
        ? l10n.noteEditorNewTitle
        : l10n.noteEditorEditTitle;
    final type = _currentType(watch: true);
    if (!_loaded) {
      return Screen(
        title: title,
        onClose: widget.onClose,
        body: const SizedBox.shrink(),
      );
    }
    if (type == null) {
      return Screen(
        title: title,
        onClose: widget.onClose,
        body: ListView(
          padding: const EdgeInsets.all(Spacing.lg),
          children: [
            Text(l10n.noteEditorNoNoteTypes, style: context.type.body),
            const SizedBox(height: Spacing.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Button(
                label: l10n.settingsNoteTypes,
                onPressed: () => const NoteTypesRoute().go(context),
              ),
            ),
          ],
        ),
      );
    }
    final values = _values(type);
    final cards = cardsMade(type, values);
    final missing = [
      for (final field in type.fields)
        if (field.isMissing(_controller(field.id).nodes)) field.id,
    ];
    final allTags =
        ref.watch(tagsProvider(_collection!)).value ?? const <Tag>[];
    final dirty = _dirty(type);
    widget.dirty?.value = dirty;
    final canSave =
        dirty &&
        !_busy &&
        missing.isEmpty &&
        cards.isNotEmpty &&
        (_saved != null || _deckId != null);
    return CallbackShortcuts(
      bindings: {
        for (final activator in _saveKeys)
          activator: () {
            if (canSave) _save(type);
          },
      },
      child: PopScope(
        canPop: !dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: Screen(
          title: title,
          onClose: widget.onClose,
          // Tab follows the widget order, not positions: a field's toolbar
          // appearing on focus moves the fields below it.
          body: FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final form = [
                  if (_saved == null) ...[
                    _Pickers(
                      collection: _collection!,
                      type: type,
                      deckId: _deckId,
                      onType: _pickType,
                      onDeck: (deck) => setState(() => _deckId = deck),
                    ),
                    const SizedBox(height: Spacing.lg),
                  ],
                  for (final (i, field) in type.fields.indexed) ...[
                    if (i > 0) const SizedBox(height: Spacing.lg),
                    _Field(
                      key: ValueKey(field.id),
                      field: field,
                      pinned: _saved == null
                          ? _pinned.contains(field.id.value)
                          : null,
                      onPin: () => _togglePin(field.id),
                      controller: _controller(field.id),
                      missing: missing.contains(field.id),
                      duplicate: _duplicate && type.duplicateCheck == field.id,
                    ),
                  ],
                  const SizedBox(height: Spacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.noteEditorTags,
                          style: context.type.label,
                        ),
                      ),
                      if (_saved == null)
                        _PinButton(
                          pinned: _pinTags,
                          label: _pinTags
                              ? l10n.noteEditorUnpin(l10n.noteEditorTags)
                              : l10n.noteEditorPin(l10n.noteEditorTags),
                          onPressed: _togglePinTags,
                        ),
                    ],
                  ),
                  const SizedBox(height: Spacing.xs),
                  TagEditor(
                    tags: _tags,
                    all: [...allTags, ..._newTags.values],
                    onAdd: _addTag,
                    onAddNew: (name) => _addNewTag(name, allTags),
                    onRemove: _removeTag,
                  ),
                  const SizedBox(height: Spacing.xl),
                  // Wraps rather than overflows at a large text size; the
                  // trailing action keeps to the right while it fits.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: Spacing.sm,
                    children: [
                      Wrap(
                        spacing: Spacing.md,
                        runSpacing: Spacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Button(
                            label: _saved == null
                                ? l10n.noteEditorAdd
                                : l10n.commonSave,
                            icon: _saved == null
                                ? MemukiIcons.add
                                : MemukiIcons.check,
                            onPressed: canSave ? () => _save(type) : null,
                          ),
                          Text(
                            _saved == null
                                ? l10n.noteEditorAddKey(_saveKeyLabel)
                                : l10n.noteEditorSaveKey(_saveKeyLabel),
                            style: context.type.caption.copyWith(
                              color: context.colors.textFaint,
                            ),
                          ),
                        ],
                      ),
                      if (_saved == null)
                        _RecentNotes(collection: _collection!)
                      else
                        QuietButton(
                          label: l10n.noteEditorDelete,
                          icon: MemukiIcons.delete,
                          onPressed: _busy ? null : _delete,
                        ),
                    ],
                  ),
                ];
                final preview = [
                  SectionHeader(title: l10n.noteEditorCards),
                  _Preview(
                    cards: cards,
                    fields: fieldsByName(type, values),
                    initial: widget.card,
                  ),
                ];
                Widget column(List<Widget> children, double maxWidth) =>
                    ListView(
                      padding: const EdgeInsets.all(Spacing.lg),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.topStart,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                          ),
                        ),
                      ],
                    );
                // Widths grow with the text size, keeping the line lengths.
                final grow = MediaQuery.textScalerOf(context).scale(1);
                // Side by side, the preview stays in view while the fields scroll.
                if (constraints.maxWidth < (_sideBySideWidth * grow)) {
                  return column([
                    ...form,
                    const SizedBox(height: Spacing.xl),
                    ...preview,
                  ], _formWidth * grow);
                }
                // The preview sits right beside the fields, not at the far edge.
                return Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: math.min(
                      constraints.maxWidth,
                      (_formWidth * grow) +
                          (_previewWidth * grow) +
                          Spacing.lg * 3,
                    ),
                    height: constraints.maxHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: column(form, _formWidth * grow)),
                        SizedBox(
                          width: (_previewWidth * grow) + Spacing.lg * 2,
                          child: column(preview, _previewWidth * grow),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The keys that add or save the note.
const _saveKeys = [
  SingleActivator(LogicalKeyboardKey.enter, control: true),
  SingleActivator(LogicalKeyboardKey.enter, meta: true),
];

/// The first of [_saveKeys] as the platform names it.
String get _saveKeyLabel =>
    defaultTargetPlatform == TargetPlatform.macOS ? '⌘↩' : 'Ctrl+Enter';

/// A button listing the notes added or changed most recently, each opening
/// in the editor.
class _RecentNotes extends ConsumerWidget {
  const _RecentNotes({required this.collection});

  final CollectionId collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notes = ref.watch(_recentNotesProvider(collection)).value;
    if (notes == null || notes.isEmpty) return const SizedBox.shrink();
    final types = ref.watch(noteTypesProvider(collection)).value ?? const [];
    String label(Note note, NoteType? type) =>
        [
          for (final field in type?.fields ?? const <FieldDefinition>[])
            MarkKinds.builtIn
                .plainText(parseContent(note.fields[field.id] ?? '').nodes)
                .trim()
                .replaceAll(RegExp(r'\s+'), ' '),
        ].where((t) => t.isNotEmpty).firstOrNull ??
        l10n.noteEmpty;
    return Menu(
      items: [
        MenuItem.heading(l10n.noteEditorRecent),
        for (final note in notes)
          if (types.where((t) => t.id == note.noteTypeId).firstOrNull
              case final type)
            MenuItem(
              label: label(note, type),
              description: type?.name,
              onPressed: () => editNoteInDialog(context, note.id),
            ),
      ],
      builder: (context, toggle) => QuietButton(
        label: l10n.noteEditorRecent,
        icon: MemukiIcons.history,
        onPressed: toggle,
      ),
    );
  }
}

/// Opens the note [id] in an editor over the page, so that closing it comes
/// back to where it was opened from. Unsaved changes ask before closing, as
/// on a page of its own.
Future<void> editNoteInDialog(BuildContext context, NoteId id) {
  final colors = context.colors;
  return showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      backgroundColor: colors.background,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(Spacing.xl),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(color: colors.border),
      ),
      child: SizedBox(
        width: 1100,
        height: 760,
        // Its own messenger, so the page's notices don't show in here too.
        child: ScaffoldMessenger(
          child: NoteEditorScreen(
            id: id,
            onClose: () => Navigator.maybePop(dialog),
            onDeleted: () => Navigator.pop(dialog),
          ),
        ),
      ),
    ),
  );
}

/// Keeps something for the next note when [pinned]; [label] says what
/// pressing it does.
class _PinButton extends StatelessWidget {
  const _PinButton({
    required this.pinned,
    required this.label,
    required this.onPressed,
  });

  final bool pinned;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      selected: pinned,
      borderRadius: BorderRadius.circular(Radii.xs),
      builder: (context, state) => Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xs),
          child: Icon(
            MemukiIcons.pin,
            size: 16,
            color: pinned
                ? colors.accent.base
                : state.hovered
                ? colors.textMuted
                : colors.textFaint,
          ),
        ),
      ),
    );
  }
}

/// The widest the fields get.
const _formWidth = 760.0;

/// The width of the card preview beside the fields.
const _previewWidth = 400.0;

/// The narrowest the screen is with the preview beside the fields rather
/// than below them.
const _sideBySideWidth = 900.0;

/// The note type and deck a new note is added to.
class _Pickers extends ConsumerWidget {
  const _Pickers({
    required this.collection,
    required this.type,
    required this.deckId,
    required this.onType,
    required this.onDeck,
  });

  final CollectionId collection;
  final NoteType type;
  final DeckId? deckId;
  final ValueChanged<NoteType> onType;
  final ValueChanged<DeckId> onDeck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final types = ref.watch(noteTypesProvider(collection)).value ?? [type];
    final decks = ref.watch(decksProvider(collection)).value ?? const [];
    Widget labelled(String label, Widget picker) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: context.type.label.copyWith(color: context.colors.textMuted),
        ),
        const SizedBox(width: Spacing.sm),
        Flexible(child: picker),
      ],
    );
    return Wrap(
      spacing: Spacing.lg,
      runSpacing: Spacing.sm,
      children: [
        labelled(
          l10n.noteEditorNoteType,
          MenuChip(
            choices: [for (final t in types) Choice(t.id, t.name)],
            selected: type.id,
            onSelected: (id) => onType(types.firstWhere((t) => t.id == id)),
            semanticLabel: l10n.noteEditorNoteType,
          ),
        ),
        labelled(
          l10n.noteEditorDeck,
          MenuChip<DeckId?>(
            choices: [for (final d in decks) Choice(d.id, d.name)],
            selected: deckId,
            // Until the decks load, rather than the deck's ID.
            placeholder: '',
            onSelected: (id) => onDeck(id!),
            semanticLabel: l10n.noteEditorDeck,
          ),
        ),
      ],
    );
  }
}

/// One field: its name, its editor, and what is wrong with its value.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.field,
    required this.controller,
    required this.missing,
    required this.duplicate,
    this.pinned,
    this.onPin,
  });

  final FieldDefinition field;

  /// Whether the field's text stays for the next note; null where there is
  /// no next note, when editing one.
  final bool? pinned;
  final VoidCallback? onPin;
  final FieldController controller;
  final bool missing;
  final bool duplicate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final disallowed = field.disallowedMarks(controller.nodes);
    final notes = [
      if (missing) (l10n.noteEditorRequired(field.name), colors.danger),
      if (duplicate) (l10n.noteEditorDuplicate(field.name), colors.textMuted),
      if (disallowed.isNotEmpty)
        (
          l10n.noteEditorDisallowed(field.name, disallowed.join(', ')),
          colors.textMuted,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                field.isRequired ? '${field.name} *' : field.name,
                style: context.type.label,
              ),
            ),
            if (pinned case final pinned?)
              _PinButton(
                pinned: pinned,
                label: pinned
                    ? l10n.noteEditorUnpin(field.name)
                    : l10n.noteEditorPin(field.name),
                onPressed: onPin,
              ),
          ],
        ),
        const SizedBox(height: Spacing.xs),
        FieldEditor(
          hint: l10n.noteEditorFieldHint(field.name),
          controller: controller,
          allowedMarks: field.allowedMarks,
          locale: localeOf(field.language),
          toolsOnFocus: true,
        ),
        for (final (text, color) in notes) ...[
          const SizedBox(height: Spacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(MemukiIcons.warning, size: 16, color: color),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  text,
                  style: context.type.caption.copyWith(color: color),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The cards the note makes, one at a time, front or back.
class _Preview extends StatefulWidget {
  const _Preview({required this.cards, required this.fields, this.initial});

  final List<CardMade> cards;
  final Map<String, List<ContentNode>> fields;
  final (StudyCardTemplateId, int)? initial;

  @override
  State<_Preview> createState() => _PreviewState();
}

enum _Side { front, back }

class _PreviewState extends State<_Preview> {
  late (StudyCardTemplateId, int)? _picked = widget.initial;
  _Side _side = _Side.front;

  @override
  void didUpdateWidget(_Preview old) {
    super.didUpdateWidget(old);
    // Another card of the same note was opened.
    if (widget.initial != old.initial && widget.initial != null) {
      _picked = widget.initial;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cards = widget.cards;
    if (cards.isEmpty) {
      return CardFrame(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.xxl + Spacing.lg,
            Spacing.lg,
            Spacing.xxl,
          ),
          child: Text(
            l10n.noteEditorPreviewEmpty,
            textAlign: TextAlign.center,
            style: context.type.body.copyWith(color: context.colors.textFaint),
          ),
        ),
      );
    }
    (StudyCardTemplateId, int) key(CardMade card) =>
        (card.template.id, card.cloze);
    final current =
        cards.where((c) => key(c) == _picked).firstOrNull ?? cards.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          alignment: WrapAlignment.spaceBetween,
          children: [
            SegmentedChoice(
              choices: [
                for (final card in cards)
                  Choice(
                    key(card),
                    card.cloze == 0
                        ? card.template.name
                        : l10n.noteEditorClozeCard(
                            card.template.name,
                            card.cloze,
                          ),
                  ),
              ],
              selected: key(current),
              onSelected: (picked) => setState(() => _picked = picked),
            ),
            SegmentedChoice(
              choices: [
                Choice(_Side.front, l10n.templateFront),
                Choice(_Side.back, l10n.templateBack),
              ],
              selected: _side,
              onSelected: (side) => setState(() => _side = side),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        CardView(
          card: renderCard(
            parseContent(current.template.source).nodes,
            widget.fields,
            cloze: current.cloze,
          ),
          revealed: _side == _Side.back,
        ),
      ],
    );
  }
}

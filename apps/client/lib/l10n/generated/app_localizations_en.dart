// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Memuki';

  @override
  String get navHome => 'Home';

  @override
  String get navDecks => 'Decks';

  @override
  String get navSettings => 'Settings';

  @override
  String get homeToday => 'Today';

  @override
  String homeReviewedToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews today',
      one: '1 review today',
      zero: 'No reviews yet today',
    );
    return '$_temp0';
  }

  @override
  String get homeAllDone => 'Nothing left to study today.';

  @override
  String get decksEmptyTitle => 'No decks yet';

  @override
  String get decksEmpty => 'Decks hold your cards. Add one to start.';

  @override
  String get loadErrorTitle => 'Something went wrong';

  @override
  String get loadErrorBody =>
      'Memuki could not load this. Try again, or restart the app if it keeps happening.';

  @override
  String get loadErrorRetry => 'Try again';

  @override
  String get startupErrorTitle => 'Memuki could not open your data';

  @override
  String get startupErrorTooNew =>
      'Your data was saved by a newer version of Memuki. Update Memuki to open it. Your data has not been changed.';

  @override
  String get startupErrorMigration =>
      'Memuki could not update your data for this version. Your data has been left as it was.';

  @override
  String get startupErrorUnknown =>
      'Something went wrong while opening your data.';

  @override
  String get startupErrorDetails => 'Details';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsPreview => 'Preview';

  @override
  String get settingsMode => 'Mode';

  @override
  String get settingsModeSystem => 'System';

  @override
  String get settingsModeLight => 'Light';

  @override
  String get settingsModeDark => 'Dark';

  @override
  String get settingsModeSepia => 'Sepia';

  @override
  String get settingsModeContrast => 'High contrast';

  @override
  String get settingsHighContrastShade => 'High contrast in light or dark';

  @override
  String get settingsAccent => 'Accent colour';

  @override
  String get accentCoral => 'Coral';

  @override
  String get accentOrange => 'Orange';

  @override
  String get accentMustard => 'Mustard';

  @override
  String get accentGreen => 'Green';

  @override
  String get accentBlue => 'Blue';

  @override
  String get accentPurple => 'Purple';

  @override
  String get accentGrey => 'Grey';

  @override
  String get settingsCardStyle => 'Card style';

  @override
  String get cardStyleStandard => 'Standard';

  @override
  String get cardStyleNotecard => 'Notecard';

  @override
  String get cardStyleMinimal => 'Minimal';

  @override
  String get settingsDensity => 'Density';

  @override
  String get densityComfortable => 'Comfortable';

  @override
  String get densityCompact => 'Compact';

  @override
  String get settingsContrast => 'Contrast';

  @override
  String get contrastStandard => 'Standard';

  @override
  String get contrastIncreased => 'Increased';

  @override
  String get settingsPreviewMeaning => 'cat';

  @override
  String get gradeAgain => 'Again';

  @override
  String get gradeHard => 'Hard';

  @override
  String get gradeGood => 'Good';

  @override
  String get gradeEasy => 'Easy';

  @override
  String durationMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min',
      one: '1 min',
    );
    return '$_temp0';
  }

  @override
  String durationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get editorRuby => 'Ruby';

  @override
  String get editorEmphasis => 'Emphasis';

  @override
  String get editorSubscript => 'Subscript';

  @override
  String get editorSuperscript => 'Superscript';

  @override
  String get editorLanguage => 'Language';

  @override
  String get editorReading => 'Reading';

  @override
  String get editorLanguageTag => 'Language tag';

  @override
  String get editorRemoveMark => 'Remove';

  @override
  String get editorUndo => 'Undo';

  @override
  String get editorRedo => 'Redo';

  @override
  String get templateFront => 'Front';

  @override
  String get templateBack => 'Back';

  @override
  String get templateEmptySide => 'Nothing here yet.';

  @override
  String get templateAddField => 'Field';

  @override
  String get templateAddText => 'Text';

  @override
  String get templateAddCondition => 'Condition';

  @override
  String get templateField => 'Field';

  @override
  String get templateRole => 'Role';

  @override
  String get templateNoRole => 'No role';

  @override
  String get templateRolePrompt => 'Prompt';

  @override
  String get templateRoleReading => 'Reading';

  @override
  String get templateRoleAnswer => 'Answer';

  @override
  String get templateRoleExample => 'Example';

  @override
  String get templateConditionField => 'Only when filled';

  @override
  String get templateSource => 'Source';

  @override
  String get templateRequires => 'Required fields';

  @override
  String get templateRequiresHint =>
      'A note makes this card only when all of these are filled.';

  @override
  String get templateMoveUp => 'Move up';

  @override
  String get templateMoveDown => 'Move down';

  @override
  String get templateRemove => 'Remove';

  @override
  String templateMissingField(String name) {
    return '$name (not in this note type)';
  }

  @override
  String templateFieldAs(String field, String role) {
    return '$field as $role';
  }

  @override
  String templateIfFilled(String field) {
    return 'If $field is filled';
  }

  @override
  String get templateAddLine => 'Add line';

  @override
  String get templateAddInCondition => 'Add';

  @override
  String get templateAddFieldHint => 'Shows a field, styled by its role.';

  @override
  String get templateAddTextHint => 'The same text on every card.';

  @override
  String get templateAddConditionHint =>
      'Lines shown only when a field is filled.';

  @override
  String get templateDrag => 'Drag to reorder';

  @override
  String get templateLineMenu => 'Line options';

  @override
  String get contentSeeAlso => 'See also';

  @override
  String get contentAntonym => 'Antonym';

  @override
  String get contentForms => 'Forms';

  @override
  String mediaPlay(String name) {
    return 'Play $name';
  }

  @override
  String mediaStop(String name) {
    return 'Stop $name';
  }

  @override
  String mediaPause(String name) {
    return 'Pause $name';
  }

  @override
  String get mediaMute => 'Mute';

  @override
  String get mediaUnmute => 'Unmute';

  @override
  String get mediaMissing => 'missing';

  @override
  String get mediaUnplayable => 'can\'t play';

  @override
  String get mediaUnreadable => 'can\'t show';

  @override
  String get presetAudio => 'Audio';

  @override
  String get presetAutoplayHelp =>
      'Sounds on the front play when a card is shown, and sounds on the back when it\'s revealed. Press R to play them again.';

  @override
  String get presetAutoplayAudio => 'Play audio automatically';

  @override
  String get editorAddMedia => 'Add picture, sound, or video';

  @override
  String editorAddMediaFailed(String name) {
    return 'Couldn\'t add $name';
  }

  @override
  String get editorSource => 'Source';

  @override
  String get editorSense => 'Sense';

  @override
  String get editorList => 'List';

  @override
  String get editorExample => 'Example';

  @override
  String get editorTag => 'Tag';

  @override
  String get editorItem => 'Item';

  @override
  String get editorTranslation => 'Translation';

  @override
  String get editorSentence => 'Sentence';

  @override
  String get editorAddItem => 'Add item';

  @override
  String get editorRemoveItem => 'Remove item';

  @override
  String get editorTagCategory => 'Category';

  @override
  String get editorTagLabel => 'Label';

  @override
  String get editorTagPos => 'Part of speech';

  @override
  String get editorTagMisc => 'Usage';

  @override
  String get editorTagField => 'Subject';

  @override
  String get editorTagDialect => 'Dialect';

  @override
  String get editorDone => 'Done';

  @override
  String get editorToolbox => 'Blocks';

  @override
  String get editorToolboxHint =>
      'Drag into the field, or tap to put in at the cursor';

  @override
  String get editorAddTag => 'Add tag';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get collectionDefaultName => 'My collection';

  @override
  String get settingsNoteTypes => 'Note types';

  @override
  String get noteTypesEmpty => 'No note types yet.';

  @override
  String get noteTypesAdd => 'New note type';

  @override
  String get noteTypeDefaultFront => 'Front';

  @override
  String get noteTypeDefaultBack => 'Back';

  @override
  String noteTypeDefaultField(int number) {
    return 'Field $number';
  }

  @override
  String noteTypeDefaultCard(int number) {
    return 'Card $number';
  }

  @override
  String noteTypeSummary(int fieldCount, int cardCount) {
    String _temp0 = intl.Intl.pluralLogic(
      fieldCount,
      locale: localeName,
      other: '$fieldCount fields',
      one: '1 field',
    );
    String _temp1 = intl.Intl.pluralLogic(
      cardCount,
      locale: localeName,
      other: '$cardCount cards',
      one: '1 card',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get noteTypeName => 'Name';

  @override
  String get noteTypeFields => 'Fields';

  @override
  String get noteTypeCards => 'Cards';

  @override
  String get noteTypeAddField => 'Add field';

  @override
  String get noteTypeAddCard => 'Add card';

  @override
  String get noteTypeFieldName => 'Field name';

  @override
  String get noteTypeCardName => 'Card name';

  @override
  String get noteTypeFieldSettings => 'Settings';

  @override
  String get noteTypeFieldLanguage => 'Language';

  @override
  String get noteTypeFieldLanguageHint => 'A language tag, such as ja';

  @override
  String get noteTypeFieldRequired => 'Required';

  @override
  String get noteTypeFieldDuplicates => 'Check for duplicates';

  @override
  String get noteTypeFieldMarks => 'Marks';

  @override
  String get noteTypeFieldAllMarks => 'All';

  @override
  String get noteTypeRemoveField => 'Remove field';

  @override
  String noteTypeRemoveFieldTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String noteTypeRemoveFieldUsed(String cards) {
    return 'It is taken out of $cards. Notes keep its values, hidden.';
  }

  @override
  String get noteTypeRemoveFieldUnused => 'Notes keep its values, hidden.';

  @override
  String get noteTypeRemove => 'Remove';

  @override
  String get noteTypeRemoveCard => 'Remove card';

  @override
  String get noteTypeDelete => 'Delete note type';

  @override
  String noteTypeDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get noteTypeDeleteBody => 'Its fields and cards go with it.';

  @override
  String get noteTypeDeleteConfirm => 'Delete';

  @override
  String get noteTypeInUse =>
      'Notes use this note type, so it cannot be deleted.';

  @override
  String get noteTypeDiscardTitle => 'Discard changes?';

  @override
  String get noteTypeDiscardBody =>
      'Your changes to this note type are not saved.';

  @override
  String get noteTypeDiscard => 'Discard';

  @override
  String get noteTypeNameEmpty => 'A name is needed.';

  @override
  String get noteTypeNameTaken => 'Another one has this name.';

  @override
  String noteTypeMissingFields(String card, String fields) {
    return '$card shows fields this note type does not have: $fields';
  }

  @override
  String noteTypeCardProblem(String card) {
    return '$card needs a front and a back, with nothing outside them.';
  }

  @override
  String get noteTypePreview => 'Preview';

  @override
  String noteTypeRemoveCardsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count cards?',
      one: 'Remove 1 card?',
    );
    return '$_temp0';
  }

  @override
  String get noteTypeRemoveCardsBody =>
      'Notes of this type no longer make them. Their review history is kept, and they come back when notes make them again.';

  @override
  String get deckDefaultName => 'Default';

  @override
  String noteEditorFieldHint(String field) {
    return '$field…';
  }

  @override
  String noteEditorAddKey(String key) {
    return '$key to add';
  }

  @override
  String noteEditorSaveKey(String key) {
    return '$key to save';
  }

  @override
  String noteEditorPin(String field) {
    return 'Keep $field for the next note';
  }

  @override
  String noteEditorUnpin(String field) {
    return 'Clear $field after adding';
  }

  @override
  String get noteEditorRecent => 'Recently added';

  @override
  String get noteEditorPreviewEmpty => 'Your cards show here as you type.';

  @override
  String get homeAddNote => 'Add note';

  @override
  String get homeRecentSessions => 'Recent study sessions';

  @override
  String homeSessionToday(String time) {
    return 'Today $time';
  }

  @override
  String homeSessionYesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String homeSessionDetail(String when, int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews',
      one: '1 review',
    );
    return '$when · $_temp0 · $time';
  }

  @override
  String homeSessionRecalled(int percent) {
    return '$percent%';
  }

  @override
  String get noteEmpty => '(empty)';

  @override
  String get noteEditorNewTitle => 'Add note';

  @override
  String get noteEditorEditTitle => 'Edit note';

  @override
  String get noteEditorNoteType => 'Note type';

  @override
  String get noteEditorDeck => 'Deck';

  @override
  String get noteEditorNoNoteTypes =>
      'Notes are made from a note type. Make one first.';

  @override
  String get noteEditorAdd => 'Add';

  @override
  String get noteEditorAdded => 'Added.';

  @override
  String noteEditorRequired(String field) {
    return '$field must be filled.';
  }

  @override
  String noteEditorDuplicate(String field) {
    return 'Another note has this $field.';
  }

  @override
  String noteEditorDisallowed(String field, String marks) {
    return '$field has marks it does not allow: $marks';
  }

  @override
  String get noteEditorCards => 'Cards';

  @override
  String get noteEditorDelete => 'Delete note';

  @override
  String get noteEditorDeleteTitle => 'Delete this note?';

  @override
  String get noteEditorDeleteBody =>
      'Its cards go with it. Their review history is kept.';

  @override
  String get noteEditorDiscardBody =>
      'Your changes to this note are not saved.';

  @override
  String get noteTypeVisual => 'Visual';

  @override
  String get noteTypeNotArrangeable =>
      'This card can only be arranged visually once it has one front and one back, with nothing else outside them but requires and comments.';

  @override
  String get decksCollection => 'Collection';

  @override
  String get decksCollectionActions => 'Collection actions';

  @override
  String get decksNewCollection => 'New collection';

  @override
  String get decksRenameCollection => 'Rename collection';

  @override
  String get decksDeleteCollection => 'Delete collection';

  @override
  String decksDeleteCollectionTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get decksDeleteCollectionBody =>
      'Its decks, notes, note types, and cards are deleted with it.';

  @override
  String get decksName => 'Name';

  @override
  String get decksCreate => 'Create';

  @override
  String get decksAdd => 'Add deck';

  @override
  String decksDeckActions(String name) {
    return 'Actions for $name';
  }

  @override
  String get decksAddSubdeck => 'Add subdeck';

  @override
  String get decksRename => 'Rename';

  @override
  String get decksRenameTitle => 'Rename deck';

  @override
  String get decksBrowse => 'Browse';

  @override
  String get decksMove => 'Move';

  @override
  String decksMoveTitle(String name) {
    return 'Move “$name” to';
  }

  @override
  String get decksTopLevel => 'Top level';

  @override
  String get decksDelete => 'Delete';

  @override
  String decksDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String decksDeleteBody(int cards, int subdecks) {
    String _temp0 = intl.Intl.pluralLogic(
      cards,
      locale: localeName,
      other: 'Its $cards cards are removed.',
      one: 'Its 1 card is removed.',
      zero: 'It has no cards.',
    );
    String _temp1 = intl.Intl.pluralLogic(
      subdecks,
      locale: localeName,
      other: 'So are its $subdecks subdecks.',
      one: 'So is its subdeck.',
      zero: '',
    );
    return '$_temp0 $_temp1 Review history is kept.';
  }

  @override
  String decksCounts(int newCount, int learning, int review) {
    return '$newCount new, $learning learning, $review to review';
  }

  @override
  String decksExpand(String name) {
    return 'Show subdecks of $name';
  }

  @override
  String decksCollapse(String name) {
    return 'Hide subdecks of $name';
  }

  @override
  String durationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hr',
      one: '1 hr',
    );
    return '$_temp0';
  }

  @override
  String durationMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '1 month',
    );
    return '$_temp0';
  }

  @override
  String durationYears(String years) {
    return '$years yr';
  }

  @override
  String get studyBurns => 'Burns';

  @override
  String get studyShowAnswer => 'Show answer';

  @override
  String get studyUndo => 'Undo last grade';

  @override
  String get studyCardActions => 'Card actions';

  @override
  String get studyEditNote => 'Edit note';

  @override
  String get studySuspend => 'Suspend card';

  @override
  String get studyBury => 'Bury until tomorrow';

  @override
  String get studyBurn => 'Burn card';

  @override
  String get studyDoneTitle => 'Done for now';

  @override
  String get studyDoneBody => 'No cards are left to study in this deck today.';

  @override
  String studyNextDue(String time) {
    return 'The next learning card is due at $time.';
  }

  @override
  String get studyBackToDecks => 'Back to decks';

  @override
  String studyKeyReveal(String key) {
    return '$key to reveal';
  }

  @override
  String studyKeyGrade(String keys) {
    return '$keys to grade';
  }

  @override
  String studyKeyUndo(String key) {
    return '$key to undo';
  }

  @override
  String decksStudy(String name) {
    return 'Study $name';
  }

  @override
  String get builtInBasic => 'Basic';

  @override
  String get builtInBasicDescription => 'A front and a back, one card.';

  @override
  String get builtInReverse => 'Basic + reverse';

  @override
  String get builtInReverseDescription =>
      'A front and a back, a card each way.';

  @override
  String get builtInReverseForward => 'Forward';

  @override
  String get builtInReverseBackward => 'Reverse';

  @override
  String get builtInVocabulary => 'Vocabulary';

  @override
  String get builtInVocabularyDescription =>
      'A word with its reading, meaning, and an example.';

  @override
  String get builtInWord => 'Word';

  @override
  String get builtInReading => 'Reading';

  @override
  String get builtInMeaning => 'Meaning';

  @override
  String get builtInExample => 'Example';

  @override
  String get builtInRecognition => 'Recognition';

  @override
  String get studyTypeHint => 'Type the answer, then press Enter';

  @override
  String get builtInTyped => 'Typed answer';

  @override
  String get builtInTypedDescription =>
      'A front, with the back typed in and checked.';

  @override
  String get templateAddTyped => 'Typed answer';

  @override
  String get templateAddTypedHint =>
      'A box to type a field in, checked on the back.';

  @override
  String templateTypeField(String field) {
    return 'Type $field';
  }

  @override
  String get templateTypedField => 'Field to type';

  @override
  String noteEditorClozeCard(String card, int number) {
    return '$card $number';
  }

  @override
  String get editorCloze => 'Cloze';

  @override
  String get editorClozeNumber => 'Card number';

  @override
  String get builtInCloze => 'Cloze';

  @override
  String get builtInClozeDescription =>
      'Text with parts hidden, a card for each.';

  @override
  String get builtInClozeText => 'Text';

  @override
  String get builtInClozeExtra => 'Extra';

  @override
  String get navBrowse => 'Browse';

  @override
  String get browseSearch => 'Search';

  @override
  String get browseNotes => 'Notes';

  @override
  String get browseCards => 'Cards';

  @override
  String get browseShow => 'Show';

  @override
  String get browseDeck => 'Deck';

  @override
  String get browseAllDecks => 'All decks';

  @override
  String get browseNoteType => 'Note type';

  @override
  String get browseAllNoteTypes => 'All note types';

  @override
  String get browseTag => 'Tag';

  @override
  String get browseAllTags => 'All tags';

  @override
  String get browseCardState => 'Card state';

  @override
  String get browseAnyState => 'Any state';

  @override
  String get cardStateNew => 'New';

  @override
  String get cardStateLearning => 'Learning';

  @override
  String get cardStateReview => 'Review';

  @override
  String get cardStateBurned => 'Burned';

  @override
  String get cardStateSuspended => 'Suspended';

  @override
  String get cardStateBuried => 'Buried';

  @override
  String get browseEmptyTitle => 'No notes yet';

  @override
  String get browseEmpty => 'Notes you add show up here.';

  @override
  String get browseNoMatchesTitle => 'Nothing matches';

  @override
  String get browseNoMatches => 'Try other words or filters.';

  @override
  String get browseUntitled => '(empty)';

  @override
  String get browseWholeCollection => 'Whole collection';

  @override
  String get browseSectionTags => 'Tags';

  @override
  String get browseSectionStates => 'Card states';

  @override
  String get browseColumnSortField => 'Sort field';

  @override
  String get browseColumnNoteType => 'Note type';

  @override
  String get browseColumnCards => 'Cards';

  @override
  String get browseColumnCard => 'Card';

  @override
  String get browseColumnDeck => 'Deck';

  @override
  String get browseColumnDue => 'Due';

  @override
  String get browseClearFilters => 'Clear search and filters';

  @override
  String get browseClearSearch => 'Clear search';

  @override
  String browseExpand(String name) {
    return 'Show items under $name';
  }

  @override
  String browseCollapse(String name) {
    return 'Hide items under $name';
  }

  @override
  String get browseResizeSidebar => 'Resize sidebar';

  @override
  String browseResizeColumn(String column) {
    return 'Resize $column';
  }

  @override
  String browseSortBy(String column) {
    return 'Sort by $column';
  }

  @override
  String get browseColumns => 'Columns';

  @override
  String get browseClearAll => 'Clear';

  @override
  String browseSelectedNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes selected',
      one: '1 note selected',
    );
    return '$_temp0';
  }

  @override
  String browseSelectedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards selected',
      one: '1 card selected',
    );
    return '$_temp0';
  }

  @override
  String get browseSelectionHint =>
      'Ctrl-click or Shift-click rows to change the selection. Select a single row to edit it.';

  @override
  String get browseClearSelection => 'Clear selection';

  @override
  String browseNoteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
    );
    return '$_temp0';
  }

  @override
  String browseCardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards',
      one: '1 card',
    );
    return '$_temp0';
  }

  @override
  String get browseMode => 'View';

  @override
  String get browseModeBasic => 'Basic';

  @override
  String get browseModeAdvanced => 'Advanced';

  @override
  String get browseSort => 'Sort';

  @override
  String get browseSortNewest => 'Newest first';

  @override
  String get browseSortOldest => 'Oldest first';

  @override
  String get browseSortAlphabetical => 'A to Z';

  @override
  String get browseFilters => 'Filters';

  @override
  String get browseAnyTag => 'Any tag';

  @override
  String get browseSortNextReview => 'Next review';

  @override
  String get browseSortMostReviewed => 'Most reviewed';

  @override
  String get browseSortMostForgotten => 'Most forgotten';

  @override
  String get browseNotStudied => 'Not studied yet';

  @override
  String get browseBurnedNote => 'No more reviews';

  @override
  String get browseSuspendedNote => 'Left out of reviews';

  @override
  String browseBuriedUntil(String date) {
    return 'Back $date';
  }

  @override
  String get browseDueNow => 'Due now';

  @override
  String browseOverdue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Overdue by $days days',
      one: 'Overdue since yesterday',
    );
    return '$_temp0';
  }

  @override
  String browseDueInMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Due in $minutes minutes',
      one: 'Due in a minute',
    );
    return '$_temp0';
  }

  @override
  String browseDueInHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Due in $hours hours',
      one: 'Due in an hour',
    );
    return '$_temp0';
  }

  @override
  String get browseDueTomorrow => 'Due tomorrow';

  @override
  String browseDueInDays(int days) {
    return 'Due in $days days';
  }

  @override
  String browseDueOn(String date) {
    return 'Due $date';
  }

  @override
  String browseRecalled(int percent) {
    return '$percent% remembered';
  }

  @override
  String browseForgotten(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Forgotten $count times',
      two: 'Forgotten twice',
      one: 'Forgotten once',
    );
    return '$_temp0';
  }

  @override
  String browseMoveTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count cards to',
      one: 'Move 1 card to',
    );
    return '$_temp0';
  }

  @override
  String browseAddTagTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add a tag to $count notes',
      one: 'Add a tag to 1 note',
    );
    return '$_temp0';
  }

  @override
  String get browseNewTag => 'New tag…';

  @override
  String get browseNewTagTitle => 'New tag';

  @override
  String get browseNewTagLabel => 'Tag name';

  @override
  String get browseAddTagConfirm => 'Add';

  @override
  String browseRemoveTagTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove a tag from $count notes',
      one: 'Remove a tag from 1 note',
    );
    return '$_temp0';
  }

  @override
  String browseDeleteNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count notes…',
      one: 'Delete note…',
    );
    return '$_temp0';
  }

  @override
  String browseDeleteNotesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count notes?',
      one: 'Delete 1 note?',
    );
    return '$_temp0';
  }

  @override
  String browseDeleteNotesBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Their cards are removed with them.',
      one: 'Its cards are removed with it.',
    );
    return '$_temp0 Review history is kept.';
  }

  @override
  String get browseDelete => 'Delete';

  @override
  String get commonUndo => 'Undo';

  @override
  String get browseGroupStudy => 'Study';

  @override
  String get browseGroupStudyAll => 'Study · every card of these notes';

  @override
  String get browseGroupOrganise => 'Organise';

  @override
  String browseSuspendCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Suspend $count cards',
      one: 'Suspend 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseUnsuspendCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unsuspend $count cards',
      one: 'Unsuspend 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseBuryCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Bury $count cards',
      one: 'Bury 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseUnburyCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unbury $count cards',
      one: 'Unbury 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseBurnCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Burn $count cards',
      one: 'Burn 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseUnburnCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unburn $count cards',
      one: 'Unburn 1 card',
    );
    return '$_temp0';
  }

  @override
  String get browseSuspendHint => 'Left out of study until you unsuspend them.';

  @override
  String get browseUnsuspendHint => 'Back into study as they were.';

  @override
  String get browseBuryHint => 'Left out of study until tomorrow.';

  @override
  String get browseUnburyHint => 'Back into study today.';

  @override
  String get browseBurnHint =>
      'Retired from reviews as known. History is kept.';

  @override
  String get browseUnburnHint => 'Back into reviews, due today.';

  @override
  String get browseDeleteHint =>
      'With all their cards. Review history is kept.';

  @override
  String browseMoveCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count cards to deck…',
      one: 'Move 1 card to deck…',
    );
    return '$_temp0';
  }

  @override
  String browseAddTagNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add tag to $count notes…',
      one: 'Add tag to 1 note…',
    );
    return '$_temp0';
  }

  @override
  String browseRemoveTagNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove tag from $count notes…',
      one: 'Remove tag from 1 note…',
    );
    return '$_temp0';
  }

  @override
  String browseSuspendedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Suspended $count cards',
      one: 'Suspended 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseUnsuspendedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unsuspended $count cards',
      one: 'Unsuspended 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseBuriedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Buried $count cards until tomorrow',
      one: 'Buried 1 card until tomorrow',
    );
    return '$_temp0';
  }

  @override
  String browseUnburiedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unburied $count cards',
      one: 'Unburied 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseBurnedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Burned $count cards',
      one: 'Burned 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseUnburnedCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unburned $count cards',
      one: 'Unburned 1 card',
    );
    return '$_temp0';
  }

  @override
  String browseMovedCards(int count, String deck) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count cards to $deck',
      one: 'Moved 1 card to $deck',
    );
    return '$_temp0';
  }

  @override
  String browseTagAdded(int count, String tag) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added “$tag” to $count notes',
      one: 'Added “$tag” to 1 note',
    );
    return '$_temp0';
  }

  @override
  String browseTagRemoved(int count, String tag) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Removed “$tag” from $count notes',
      one: 'Removed “$tag” from 1 note',
    );
    return '$_temp0';
  }

  @override
  String browseDeletedNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted $count notes',
      one: 'Deleted 1 note',
    );
    return '$_temp0';
  }

  @override
  String get browseUndone => 'Undone';

  @override
  String browseBurnTitle(int count) {
    return 'Burn $count cards?';
  }

  @override
  String get browseBurnBody =>
      'They leave reviews as known. Their history is kept, and you can unburn them later.';

  @override
  String get browseBurnConfirm => 'Burn';

  @override
  String browseFromNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'From $count notes',
      one: 'From 1 note',
    );
    return '$_temp0';
  }

  @override
  String get noteEditorTags => 'Tags';

  @override
  String get noteEditorAddTags => 'Add tags';

  @override
  String get noteEditorAddTag => 'Add tag';

  @override
  String noteEditorRemoveTag(String name) {
    return 'Remove tag $name';
  }

  @override
  String noteEditorNewTag(String name) {
    return 'Create “$name”';
  }

  @override
  String studyBurnedTitle(String deck) {
    return 'Burned · $deck';
  }

  @override
  String studyBurnedLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count burned cards left',
      one: '1 burned card left',
    );
    return '$_temp0';
  }

  @override
  String get studyStaysBurned => 'Stays burned';

  @override
  String get studyBurnedDoneTitle => 'Burned cards reviewed';

  @override
  String get studyBurnedDoneBody =>
      'Every burned card in this deck has been reviewed this session.';

  @override
  String studyReviewBurned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Review $count burned cards',
      one: 'Review 1 burned card',
    );
    return '$_temp0';
  }

  @override
  String get settingsPresets => 'Study presets';

  @override
  String get settingsDayStart => 'Next day starts at';

  @override
  String get settingsThisDevice => 'This device';

  @override
  String settingsCollectionGroup(String collection) {
    return 'Collection · $collection';
  }

  @override
  String get settingsShortcutsDetail => 'Keys for the review screen';

  @override
  String settingsNoteTypesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count note types',
      one: '1 note type',
    );
    return '$_temp0';
  }

  @override
  String settingsPresetsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count presets',
      one: '1 preset',
    );
    return '$_temp0';
  }

  @override
  String get decksStudyOptions => 'Study options';

  @override
  String deckOptionsTitle(String name) {
    return 'Study options: $name';
  }

  @override
  String get deckOptionsPreset => 'Preset';

  @override
  String get deckOptionsInherit => 'Same as parent';

  @override
  String deckOptionsInherited(String name) {
    return 'Same as parent ($name)';
  }

  @override
  String get presetsIntro =>
      'Decks share their scheduling settings through presets. A deck uses its parent\'s preset unless it picks its own; top-level decks fall back to the default.';

  @override
  String get presetsNew => 'New preset';

  @override
  String get presetName => 'Name';

  @override
  String get presetDefault => 'Default';

  @override
  String presetDeckCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Picked by $count decks',
      one: 'Picked by 1 deck',
      zero: 'Not picked by any deck',
    );
    return '$_temp0';
  }

  @override
  String get presetRename => 'Rename preset';

  @override
  String get presetDelete => 'Delete preset';

  @override
  String presetActions(String name) {
    return 'Actions for “$name”';
  }

  @override
  String presetDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get presetDeleteBody =>
      'Decks that picked it will use their parent\'s preset instead. Past reviews keep the settings they were made with.';

  @override
  String get presetDiscardBody => 'Your changes to this preset are not saved.';

  @override
  String presetNumberRange(int min, int max) {
    return '$min–$max';
  }

  @override
  String get presetStepsInvalid => 'Use steps like 10m, 1h, 2d';

  @override
  String get presetStepsEmpty => 'Add at least one step';

  @override
  String get presetDailyLimits => 'Daily limits';

  @override
  String get presetNewPerDay => 'New cards per day';

  @override
  String get presetReviewsPerDay => 'Reviews per day';

  @override
  String get presetReviewsPerDayHelp => 'Learning cards are not limited.';

  @override
  String get presetNewCards => 'New cards';

  @override
  String get presetNewMix => 'Show new cards';

  @override
  String get presetMixMixed => 'Mixed in';

  @override
  String get presetMixReviewsFirst => 'After reviews';

  @override
  String get presetMixNewFirst => 'Before reviews';

  @override
  String get presetNewOrder => 'Order';

  @override
  String get presetOrderCreated => 'Oldest first';

  @override
  String get presetOrderRandom => 'Random';

  @override
  String get presetBurying => 'Burying siblings';

  @override
  String get presetBuryingHelp =>
      'Studying a card can hide its note\'s other cards, so you don\'t see the same note twice in a row.';

  @override
  String get presetBuryAfterStudy =>
      'After a new or review card, hide until tomorrow';

  @override
  String get presetBuryNew => 'New siblings';

  @override
  String get presetBuryReview => 'Review siblings';

  @override
  String get presetBuryLearning => 'After a learning card, hide siblings';

  @override
  String get presetBuryLearningDay => 'Until tomorrow';

  @override
  String get presetBuryLearningSession => 'For this session';

  @override
  String get presetBuryLearningNever => 'Don\'t hide';

  @override
  String get presetBurnLeech => 'Burning and leeches';

  @override
  String get presetBurn => 'Burning';

  @override
  String get presetBurnEnabled => 'Burn well-known cards';

  @override
  String get presetBurnDays => 'Burn at an interval of (days)';

  @override
  String get presetBurnHelp =>
      'Burned cards leave daily study; review them from the deck menu.';

  @override
  String get presetLeech => 'Leeches';

  @override
  String get presetLeechEnabled => 'Mark cards forgotten often';

  @override
  String get presetLeechLapses => 'Leech after lapses';

  @override
  String get presetSteps => 'Learning steps';

  @override
  String get presetLearningSteps => 'New cards';

  @override
  String get presetRelearningSteps => 'Forgotten cards';

  @override
  String get presetStepsLabel => 'Steps';

  @override
  String get presetStepsHelp =>
      'Separate steps with spaces: m for minutes, h for hours, d for days. Steps of a day or more are whole days. Forgotten cards may have no steps.';

  @override
  String get presetIntervals => 'Intervals';

  @override
  String get presetGraduatingInterval => 'Graduating interval (days)';

  @override
  String get presetEasyInterval => 'Easy interval (days)';

  @override
  String get presetMinimumInterval => 'Minimum interval after a lapse (days)';

  @override
  String get presetLapseInterval => 'Interval kept after a lapse (%)';

  @override
  String get presetLapseIntervalHelp => '0 starts over from the minimum.';

  @override
  String get presetMaximumInterval => 'Maximum interval (days)';

  @override
  String get presetFuzz => 'Spread';

  @override
  String get presetFuzzEnabled => 'Vary intervals slightly';

  @override
  String get presetLateness => 'Late reviews';

  @override
  String get presetLatenessAdded => 'Add late days';

  @override
  String get presetLatenessMultiplied => 'Multiply (Anki)';

  @override
  String get presetLatenessIgnored => 'Ignore';

  @override
  String get presetLatenessHelp =>
      'Remembering a card you reviewed late lengthens its next Good or Easy interval. Adding counts the extra days once. Multiplying grows them by the ease, so a very overdue card can jump straight to burned.';

  @override
  String get presetEase => 'Ease';

  @override
  String get presetStartingEase => 'Starting ease (%)';

  @override
  String get presetMinimumEase => 'Minimum ease (%)';

  @override
  String get presetAgainPenalty => 'Again lowers ease by';

  @override
  String get presetHardPenalty => 'Hard lowers ease by';

  @override
  String get presetGoodRecovery => 'Good raises low ease by';

  @override
  String get presetEasyBonus => 'Easy raises ease by';

  @override
  String get presetHardMultiplier => 'Hard interval (%)';

  @override
  String get presetEasyMultiplier => 'Easy bonus (%)';

  @override
  String presetUsers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count decks use this preset, and changes apply to all of them.',
      one: '1 deck uses this preset.',
      zero: 'No decks use this preset.',
    );
    return '$_temp0';
  }

  @override
  String get presetDefaultNote =>
      'It\'s the default for top-level decks without their own.';

  @override
  String get presetUnsaved => 'Unsaved changes';

  @override
  String get presetStudySettings => 'Study settings';

  @override
  String get presetShowAdvancedToggle => 'Show advanced';

  @override
  String get presetHiddenErrors =>
      'Some advanced settings need fixing before you can save.';

  @override
  String get presetShowAdvanced => 'Show';

  @override
  String get presetSections => 'Sections';

  @override
  String get settingsShortcuts => 'Keyboard shortcuts';

  @override
  String get shortcutsIntro => 'Keys used on the review screen on this device.';

  @override
  String get shortcutPrimary => 'Reveal, then Good';

  @override
  String get shortcutReplay => 'Play sounds again';

  @override
  String get shortcutAdd => 'Add key';

  @override
  String shortcutRemove(String key) {
    return 'Remove $key';
  }

  @override
  String get shortcutNone => 'No key';

  @override
  String get shortcutReset => 'Reset to defaults';

  @override
  String shortcutCaptureTitle(String action) {
    return 'Press a key for $action';
  }

  @override
  String get shortcutCaptureBody =>
      'Hold Ctrl, Alt, or Shift with it if you like. Esc cancels.';

  @override
  String shortcutMoved(String key, String action) {
    return '$key moved from $action';
  }

  @override
  String get navStats => 'Stats';

  @override
  String get statsTitle => 'Statistics';

  @override
  String get statsDeck => 'Deck';

  @override
  String get statsPeriod => 'Period';

  @override
  String get statsPeriodMonth => '1 month';

  @override
  String get statsPeriodQuarter => '3 months';

  @override
  String get statsPeriodYear => '1 year';

  @override
  String get statsPeriodAll => 'All time';

  @override
  String get statsReviewedToday => 'Reviewed today';

  @override
  String statsTimeSpent(String time) {
    return '$time spent';
  }

  @override
  String get statsDueToday => 'Due today';

  @override
  String get statsDueBody => 'Learning and review cards';

  @override
  String get statsRetention => 'Retention';

  @override
  String statsRetentionBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Of $count reviews',
      one: 'Of 1 review',
    );
    return '$_temp0';
  }

  @override
  String get statsRetentionNone => 'No reviews of review cards yet';

  @override
  String get statsStreak => 'Streak';

  @override
  String statsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String statsLongest(String days) {
    return 'Longest: $days';
  }

  @override
  String get statsCards => 'Cards';

  @override
  String statsCardsTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards',
      one: '1 card',
    );
    return '$_temp0';
  }

  @override
  String get statsActivity => 'Reviews';

  @override
  String get statsActivityPerDay => 'Per day';

  @override
  String get statsActivityPerWeek => 'Per week';

  @override
  String get statsActivityPerMonth => 'Per month';

  @override
  String get statsActivityEmpty => 'No reviews in this period';

  @override
  String get statsCalendar => 'Daily activity';

  @override
  String statsCalendarCell(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews',
      one: '1 review',
      zero: 'No reviews',
    );
    return '$_temp0 · $date';
  }

  @override
  String get statsCalendarLess => 'Less';

  @override
  String get statsCalendarMore => 'More';

  @override
  String get decksStats => 'Statistics';

  @override
  String get commonClose => 'Close';

  @override
  String get browseReviewHistory => 'Review history';

  @override
  String get historyEmpty => 'This card has not been reviewed yet.';

  @override
  String get historyBurn => 'Burned';

  @override
  String get historyUnburn => 'Unburned';

  @override
  String get historyReschedule => 'Rescheduled';

  @override
  String historyUndone(String event) {
    return '$event, undone';
  }

  @override
  String historyNext(String interval) {
    return 'Next in $interval';
  }

  @override
  String historySeconds(String seconds) {
    return '$seconds s';
  }

  @override
  String get statsRangeMonth => 'Last 30 days';

  @override
  String get statsRangeQuarter => 'Last 3 months';

  @override
  String get statsRangeYear => 'Last 12 months';

  @override
  String get statsRangeAll => 'All time';

  @override
  String get statsRangeHint => 'Follows the selected period';

  @override
  String get statsCardsEmpty => 'No cards yet';

  @override
  String statsShare(String percent) {
    return '$percent%';
  }

  @override
  String get statsUnderMinute => '< 1 min';

  @override
  String get importAnki => 'Import from Anki';

  @override
  String get importAnkiDetail => 'An .apkg or .colpkg, with its progress';

  @override
  String get importStepFile => 'File';

  @override
  String get importStepDecks => 'Decks';

  @override
  String get importStepNoteTypes => 'Note types';

  @override
  String get importStepFields => 'Fields';

  @override
  String get importStepSummary => 'Summary';

  @override
  String importStep(int step, int count, String title) {
    return 'Step $step of $count · $title';
  }

  @override
  String get importFileHint =>
      'In Anki, use File › Export and pick “Anki Collection Package”, or “Anki Deck Package” with scheduling information and media included.';

  @override
  String get importChooseFile => 'Choose file…';

  @override
  String importReading(String name) {
    return 'Reading $name…';
  }

  @override
  String importReadFailed(String error) {
    return 'Could not read this file: $error';
  }

  @override
  String get importNext => 'Next';

  @override
  String get importPrevious => 'Back';

  @override
  String get importStart => 'Import';

  @override
  String get importInto => 'Import into';

  @override
  String get importNewCollection => 'New collection';

  @override
  String get importCollectionName => 'Name of the new collection';

  @override
  String importCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards',
      one: '1 card',
    );
    return '$_temp0';
  }

  @override
  String importNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
    );
    return '$_temp0';
  }

  @override
  String get importInclude => 'Import';

  @override
  String get importStepMapping => 'Mapping';

  @override
  String get importIntroMapping =>
      'Choose where each note type\'s notes go: a new type, or one you already have.';

  @override
  String importFieldCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fields',
      one: '1 field',
    );
    return '$_temp0';
  }

  @override
  String get importMapHint =>
      'Tap a field, then the one it goes to. Tap it again to leave it out.';

  @override
  String importMapAllMatch(int fields, int cards) {
    String _temp0 = intl.Intl.pluralLogic(
      fields,
      locale: localeName,
      other: 'All $fields fields',
      one: 'The field',
    );
    String _temp1 = intl.Intl.pluralLogic(
      cards,
      locale: localeName,
      other: '$cards cards',
      one: '1 card',
    );
    return '$_temp0 and $_temp1 match';
  }

  @override
  String get importMapEdit => 'Edit';

  @override
  String get importMapKeepNew => 'New type';

  @override
  String importMapLinked(String field, String target) {
    return '$field, goes to $target';
  }

  @override
  String importMapUnlinked(String field) {
    return '$field, not imported';
  }

  @override
  String get importMapTarget => 'Note type';

  @override
  String importMapBuiltIn(String name) {
    return '$name (built-in)';
  }

  @override
  String get importMapFields => 'Fields';

  @override
  String get importMapCards => 'Cards';

  @override
  String get importFront => 'Front';

  @override
  String get importBack => 'Back';

  @override
  String get importLabelCollection => 'Collection';

  @override
  String get importLabelDecks => 'Decks';

  @override
  String get importLabelNoteTypes => 'Note types';

  @override
  String get importLabelNewNotes => 'New notes';

  @override
  String get importLabelNewCards => 'New cards';

  @override
  String get importLabelNewReviews => 'New reviews';

  @override
  String get importLabelUpdatedNotes => 'Updated notes';

  @override
  String get importLabelUnchangedNotes => 'Unchanged notes';

  @override
  String importAlreadyHere(int count, String collection) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes are',
      one: '1 note is',
    );
    return '$_temp0 already in $collection. They\'re updated where they changed in Anki; nothing is duplicated.';
  }

  @override
  String importPhaseMediaCheck(String done, String total) {
    return 'Checking media files: $done of $total';
  }

  @override
  String importPhaseNotesCheck(String done, String total) {
    return 'Checking notes, cards and history: $done of $total notes';
  }

  @override
  String get importLabelNotes => 'Notes';

  @override
  String get importLabelCards => 'Cards';

  @override
  String get importLabelReviews => 'Reviews';

  @override
  String get importLabelMedia => 'Media files';

  @override
  String get importLabelMissingMedia => 'Missing media files';

  @override
  String importRunning(int percent) {
    return 'Importing… $percent%';
  }

  @override
  String get importDone => 'Import finished';

  @override
  String importFailed(String error) {
    return 'The import failed: $error';
  }

  @override
  String get importClose => 'Done';

  @override
  String get importReadingDetail => 'Reading decks, notes and review history';

  @override
  String get importStarting => 'Getting ready…';

  @override
  String importPhaseMedia(String done, String total) {
    return 'Adding media files: $done of $total';
  }

  @override
  String importPhaseNotes(String done, String total) {
    return 'Adding notes, cards and history: $done of $total notes';
  }

  @override
  String get importPhaseTags => 'Tagging notes…';

  @override
  String importKeepOpen(int percent) {
    return '$percent% · Keep this page open until the import finishes';
  }

  @override
  String get importOpenDecks => 'Open decks';

  @override
  String get importIntroFile =>
      'Choose the Anki export to bring in. Nothing is changed until the last step.';

  @override
  String get importIntroDecks =>
      'These decks are created, with the cards shown. Choose the collection they go into.';

  @override
  String get importIntroNoteTypes =>
      'Tick the note types to import. Skipped ones bring none of their notes or cards.';

  @override
  String get importIntroFields =>
      'Pick the fields each card shows on its front and back. They start as your Anki templates show them.';

  @override
  String get importIntroSummary =>
      'Check what will be imported, then start. Your Anki progress comes along.';

  @override
  String get importIntroDone =>
      'Your Anki collection is in Memuki, with its progress.';

  @override
  String importFileSize(double size) {
    final intl.NumberFormat sizeNumberFormat =
        intl.NumberFormat.decimalPatternDigits(
          locale: localeName,
          decimalDigits: 1,
        );
    final String sizeString = sizeNumberFormat.format(size);

    return '$sizeString MB';
  }

  @override
  String get importChooseOther => 'Choose another file';

  @override
  String get settingsBackupGroup => 'Backup';

  @override
  String get backupAction => 'Back up';

  @override
  String get backupActionDetail =>
      'Everything in one file: notes, progress, review history and media';

  @override
  String get restoreAction => 'Restore from backup';

  @override
  String get restoreActionDetail =>
      'Replaces everything with a backup; your current data is kept aside';

  @override
  String get backupChooseFolder => 'Choose a folder for the backup';

  @override
  String get backupWorking => 'Backing up and checking the backup…';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String backupContents(int notes, int reviews, int media, int collections) {
    final intl.NumberFormat notesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String notesString = notesNumberFormat.format(notes);
    final intl.NumberFormat reviewsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String reviewsString = reviewsNumberFormat.format(reviews);
    final intl.NumberFormat mediaNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String mediaString = mediaNumberFormat.format(media);

    String _temp0 = intl.Intl.pluralLogic(
      collections,
      locale: localeName,
      other: '$collections collections',
      one: '1 collection',
    );
    return '$notesString notes with $reviewsString reviews and $mediaString media over $_temp0.';
  }

  @override
  String backupMissingMedia(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count media files were already missing, so they are not in the backup.',
      one: '1 media file was already missing, so it is not in the backup.',
    );
    return '$_temp0';
  }

  @override
  String get backupFailed => 'That didn\'t work';

  @override
  String get restoreChecking => 'Checking the backup…';

  @override
  String get restoreConfirmTitle => 'Restore this backup?';

  @override
  String restoreMadeOn(String when) {
    return 'Made $when:';
  }

  @override
  String get restoreConfirmMessage =>
      'Memuki restarts with the backup in place of everything it has now. Your current data is moved to a safety folder, not deleted.';

  @override
  String get restoreConfirm => 'Restore';

  @override
  String get backupPhaseSnapshot => 'Copying the database';

  @override
  String backupPhaseMedia(int done, int total) {
    final intl.NumberFormat doneNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String doneString = doneNumberFormat.format(done);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Packing media files: $doneString of $totalString';
  }

  @override
  String backupPhaseVerify(int done, int total) {
    final intl.NumberFormat doneNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String doneString = doneNumberFormat.format(done);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Checking files: $doneString of $totalString';
  }

  @override
  String get backupPhaseDatabase => 'Checking the database';

  @override
  String get backupFinish => 'Finish';

  @override
  String get backupShowFile => 'Show the backup in the file manager';

  @override
  String get settingsAboutGroup => 'About';

  @override
  String get settingsPrivacy => 'Privacy policy';

  @override
  String get settingsTerms => 'Terms of service';

  @override
  String get settingsSupport => 'Contact support';

  @override
  String get syncAgreement =>
      'By signing in, you agree to the terms of service and privacy policy of Memuki\'s online services.';

  @override
  String get settingsDangerGroup => 'Danger zone';

  @override
  String get deleteAllAction => 'Delete all data';

  @override
  String get deleteAllDetail =>
      'Every collection, note, review and media file on this device';

  @override
  String get deleteAllTitle => 'Delete all local data?';

  @override
  String get deleteAllMessage =>
      'All collections, notes, review history and media will be permanently deleted. Your appearance and device settings will be kept.';

  @override
  String get deleteAllConfirm => 'Delete without backup';

  @override
  String get deleteAllBackUpFirst => 'Back up first';

  @override
  String get deleteAllWarning => 'This action cannot be undone.';

  @override
  String settingsVersion(String version) {
    return 'Memuki $version';
  }

  @override
  String get settingsSyncGroup => 'Sync';

  @override
  String get settingsSync => 'Sync account';

  @override
  String get settingsSyncSignedOut => 'Not signed in';

  @override
  String settingsSyncSignedIn(String server) {
    return 'Signed in to $server';
  }

  @override
  String get syncIntro =>
      'Sign in to sync your collections between your devices. They are encrypted on this device, so the server cannot read them.';

  @override
  String get syncServer => 'Server';

  @override
  String get syncServerLoad => 'Connect';

  @override
  String syncContinueWith(String provider) {
    return 'Continue with $provider';
  }

  @override
  String get syncWaitingForBrowser => 'Finish signing in in your browser.';

  @override
  String get syncNoMethods =>
      'This server has no sign-in methods the app can use.';

  @override
  String get syncServerUnreachable =>
      'Couldn\'t reach the server. Check the address and your connection.';

  @override
  String get syncSignInFailed => 'Signing in didn\'t work. Please try again.';

  @override
  String syncSignedInTo(String server) {
    return 'Syncing with your $server account';
  }

  @override
  String syncSignInTitle(String server) {
    return 'Sign in to your $server account';
  }

  @override
  String get syncChangeServer => 'Change server';

  @override
  String syncSignedInWith(String method) {
    return 'Signed in with $method';
  }

  @override
  String syncSignedInWithOn(String method, String date) {
    return 'Signed in with $method on $date';
  }

  @override
  String get syncManageAccount => 'Account page';

  @override
  String get syncSignOut => 'Sign out';

  @override
  String get syncSignedOut => 'Signed out. Your data stays on this device.';

  @override
  String get syncLockedTitle => 'Unlock sync on this device';

  @override
  String get syncLockedBody =>
      'Your data is end-to-end encrypted. Enter the 24-word recovery key from one of your other devices (Settings → Sync → Recovery key).';

  @override
  String get syncRecoveryKeyField => 'Recovery key';

  @override
  String get syncUnlock => 'Unlock';

  @override
  String get syncWrongRecoveryKey =>
      'That isn\'t this account\'s recovery key. Check the words and their order.';

  @override
  String get syncRecoveryKey => 'Recovery key';

  @override
  String get syncRecoveryKeyDetail =>
      'The only way to unlock sync on a new device for now. Keep a copy somewhere safe.';

  @override
  String get syncReplaceRecoveryKey => 'Replace recovery key';

  @override
  String get syncReplaceRecoveryKeyDetail => 'The old words stop working.';

  @override
  String get syncReplaceRecoveryTitle => 'Replace the recovery key?';

  @override
  String get syncReplaceRecoveryBody =>
      'You get 24 new words. The old ones stop working, so update any copy you kept. Devices already unlocked stay unlocked.';

  @override
  String get syncReplace => 'Replace';

  @override
  String get syncRecoveryWordsTitle => 'Your recovery key';

  @override
  String get syncRecoveryWordsBody =>
      'Write these words down, in order, and keep them somewhere safe. Anyone with them and access to your account can read your synced data.';

  @override
  String get syncRecoveryKeyBackupDetail =>
      'Unlocks sync on a new device if you lose your passkeys. Keep a copy somewhere safe.';

  @override
  String get syncPasskeyUnlockDetail =>
      'Pick one of your passkeys in the browser to unlock new devices with it.';

  @override
  String get syncPasskeySlotAdded =>
      'This passkey now unlocks sync on new devices';

  @override
  String get syncPasskeyCantUnlock =>
      'This passkey or browser can\'t unlock sync. Your recovery key still works.';

  @override
  String get syncLockedChoose =>
      'Your data is end-to-end encrypted. Unlock it with one of these:';

  @override
  String get syncUseYourPasskey => 'Use your passkey';

  @override
  String get syncEnterRecoveryKey => 'Enter recovery key';

  @override
  String get syncBack => 'Back';

  @override
  String get syncSaveToFile => 'Save to file';

  @override
  String get syncRecoverySaved => 'Recovery key saved';

  @override
  String syncRecoveryFileTitle(String server) {
    return 'Memuki recovery key for $server';
  }

  @override
  String get syncRecoveryMethods => 'Recovery methods';

  @override
  String get syncIsSetUp => 'Available';

  @override
  String get syncNotSetUp => 'Not set up';

  @override
  String get syncSetUp => 'Set up';

  @override
  String get syncPasskeyNeedsSignIn =>
      'Add a passkey under Sign-in methods first.';

  @override
  String get syncPasskeyUnlockAnother => 'Add another passkey';

  @override
  String get syncRecoveryKeyNotHere =>
      'Its words are on the device that made it. Tap to make a new one here.';

  @override
  String get syncManage => 'Manage';

  @override
  String get syncOtherDevice => 'Another device';

  @override
  String get syncOtherDeviceDetail =>
      'Show a code here to unlock sync on a new device.';

  @override
  String get syncEnroll => 'Enroll';

  @override
  String get syncEnrollTitle => 'Enroll other device';

  @override
  String get syncEnrollBody =>
      'On the new device, sign in, choose Use another device, and type this code. Keep this open until it\'s unlocked.';

  @override
  String get syncEnrollDone => 'The other device is unlocked';

  @override
  String get syncEnrollExpired =>
      'This code expired. Close and enroll again for a new one.';

  @override
  String get syncUseOtherDevice => 'Use another device';

  @override
  String get syncLockedCodeBody =>
      'On a device that\'s already unlocked, open Settings → Sync and choose Enroll under Recovery methods. Type the code it shows.';

  @override
  String get syncEnrollmentCodeField => 'Code from your other device';

  @override
  String get syncWrongEnrollmentCode =>
      'That isn\'t the code your other device shows. Check it and try again.';

  @override
  String get syncNoEnrollment =>
      'No device is showing a code right now. Choose Enroll on your other device first; a code works for five minutes.';

  @override
  String syncEnrollExpiresIn(String time) {
    return 'Expires in $time';
  }

  @override
  String get settingsStorage => 'Storage';

  @override
  String get settingsStorageDetail => 'What uses space on this device';

  @override
  String get storageDatabase => 'Notes and reviews';

  @override
  String get storageDatabaseDetail => 'The database';

  @override
  String get storageMedia => 'Media files';

  @override
  String get storageLeftovers => 'Old copies';

  @override
  String storageLeftoversDetail(String size) {
    return '$size kept from app updates and restores';
  }

  @override
  String get storageRemove => 'Remove';

  @override
  String get storageRemoveLeftoversTitle => 'Remove old copies?';

  @override
  String get storageRemoveLeftoversBody =>
      'These are safety copies of your data from before an app update or a restore. Your current data isn\'t affected.';

  @override
  String get storageAllMedia => 'All media';

  @override
  String storageFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String storageFilesShared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files, some shared with other decks',
      one: '1 file, some shared with other decks',
    );
    return '$_temp0';
  }

  @override
  String get storageUnused => 'Media from deleted notes';

  @override
  String storageUnusedDetail(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files no note uses any more, $size',
      one: '1 file no note uses any more, $size',
    );
    return '$_temp0';
  }

  @override
  String get storageCleanUp => 'Clean up';

  @override
  String storageDeleteUnusedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clean up $count files?',
      one: 'Clean up 1 file?',
    );
    return '$_temp0';
  }

  @override
  String get storageDeleteUnusedBody =>
      'No note or card template uses them any more. They\'re removed from this device now, and from your other devices when they sync.';

  @override
  String storageDeletedUnused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cleaned up $count files',
      one: 'Cleaned up 1 file',
    );
    return '$_temp0';
  }

  @override
  String get storageActionFailed => 'Couldn\'t free the space. Try again.';

  @override
  String get syncStorage => 'Storage';

  @override
  String syncStorageUsed(String used) {
    return '$used used';
  }

  @override
  String get syncStorageOtherCollection => 'A collection not on this device';

  @override
  String get syncNotSynced => 'Collections not synced';

  @override
  String get syncNotSyncedDetail =>
      'Only on this device. Not synced to the server.';

  @override
  String get syncResumeCollection => 'Sync';

  @override
  String get syncDeleteFromServer => 'Delete from server';

  @override
  String syncDeleteCollectionTitle(String name) {
    return 'Delete $name from the server?';
  }

  @override
  String get syncDeleteCollectionBody =>
      'Its notes, review history, and media are removed from the server. Your devices keep their copy but stop syncing it, until you choose Sync for it on a device.';

  @override
  String syncStorageUsedOf(String used, String quota) {
    return '$used of $quota used';
  }

  @override
  String syncSizeMB(String size) {
    return '$size MB';
  }

  @override
  String syncSizeGB(String size) {
    return '$size GB';
  }

  @override
  String get syncMethods => 'Sign-in methods';

  @override
  String syncMethodSince(String date) {
    return 'Added $date';
  }

  @override
  String get syncAddMethod => 'Add sign-in method';

  @override
  String syncMethodAdded(String method) {
    return '$method added';
  }

  @override
  String get syncRemove => 'Remove';

  @override
  String syncRemoveMethodTitle(String method) {
    return 'Remove $method?';
  }

  @override
  String get syncRemoveMethodBody =>
      'You won\'t be able to sign in with it any more.';

  @override
  String get syncMethodTaken =>
      'That sign-in is already used by another Memuki account.';

  @override
  String get syncMethodLast =>
      'This is your only sign-in method. Add another one before removing it.';

  @override
  String get syncDevices => 'Devices';

  @override
  String get syncThisDevice => 'This device';

  @override
  String get syncDeviceApp => 'Memuki app';

  @override
  String get syncDeviceWeb => 'Browser';

  @override
  String syncDeviceLastSeen(String date) {
    return 'Last seen $date';
  }

  @override
  String get syncRemoveDeviceTitle => 'Sign out this device?';

  @override
  String get syncRemoveDeviceBody => 'It stops syncing. Its data stays on it.';

  @override
  String get syncConfirmTitle => 'Confirm it\'s you';

  @override
  String get syncNotYours =>
      'That sign-in isn\'t one of this account\'s sign-in methods.';

  @override
  String get syncDeleteAccount => 'Delete account';

  @override
  String get syncDeleteAccountDetail =>
      'Removes your account and everything synced from the server';

  @override
  String get syncDeleteTitle => 'Delete your account?';

  @override
  String get syncDeleteBody =>
      'Your account, its sign-in methods, and everything synced are removed from the server right away. Your data stays on this device and your other devices.';

  @override
  String get syncDeleted => 'Account deleted. Your data stays on this device.';

  @override
  String get syncActionFailed => 'That didn\'t work. Please try again.';

  @override
  String get syncInBrowser => 'Sign in with it in your browser';

  @override
  String get syncAlreadyAdded => 'Already added';

  @override
  String get syncPasskey => 'Passkey';

  @override
  String get syncContinueWithPasskey => 'Continue with a passkey';

  @override
  String get syncCreateWithPasskey => 'Create an account with a passkey';

  @override
  String get syncUsePasskey => 'Use a passkey';

  @override
  String get syncAddPasskeyDetail => 'Create a new passkey in your browser';

  @override
  String get syncStatus => 'Sync';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncSyncing => 'Syncing…';

  @override
  String get syncSyncingMedia => 'Syncing media…';

  @override
  String get syncNotYet => 'Not synced yet';

  @override
  String syncLastSynced(String time) {
    return 'Last synced at $time';
  }

  @override
  String get syncChecking => 'Checking for changes';

  @override
  String syncDownloading(int done, int total) {
    return 'Downloading $done / $total';
  }

  @override
  String syncUploading(int done, int total) {
    return 'Uploading $done / $total';
  }

  @override
  String syncMediaRemoving(int count) {
    return 'Removing $count';
  }

  @override
  String get syncScheduling => 'Updating schedules';

  @override
  String get syncFailed => 'Couldn\'t sync. Memuki tries again shortly.';

  @override
  String get syncFailedOffline =>
      'Can\'t reach the sync server. Memuki tries again shortly.';

  @override
  String get syncFailedLocked => 'Unlock this device below to sync.';

  @override
  String get syncAppOutdated =>
      'This version of Memuki can\'t sync with the server anymore.';

  @override
  String get syncServerOutdated =>
      'The server is older than this version of Memuki. Syncing resumes once it\'s updated.';

  @override
  String get syncAppOutdatedTitle => 'Update Memuki to keep syncing';

  @override
  String get syncServerOutdatedTitle => 'The sync server needs an update';

  @override
  String get syncRefresh => 'Refresh';

  @override
  String get syncCantSync => 'Sync unavailable';

  @override
  String get syncAppOutdatedShort => 'Update Memuki';

  @override
  String get syncServerOutdatedShort => 'Server needs an update';

  @override
  String syncClockOffHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return 'Your device\'s clock is off by about $_temp0';
  }

  @override
  String syncClockOffMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return 'Your device\'s clock is off by about $_temp0';
  }

  @override
  String get syncClockOffDetail =>
      'Sync corrects for it, but times Memuki shows may be off. Set the time in your system settings.';

  @override
  String get syncClockOffTimeZone =>
      'Sync corrects for it, but times Memuki shows may be off. Check the time zone in your system settings.';

  @override
  String get syncUnreliable => 'Sync unreliable';

  @override
  String syncClockOffShortHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return 'Clock is off by about $_temp0';
  }

  @override
  String syncClockOffShortMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return 'Clock is off by about $_temp0';
  }
}

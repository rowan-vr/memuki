import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Application name, shown in the window title and task switcher.
  ///
  /// In en, this message translates to:
  /// **'Memuki'**
  String get appTitle;

  /// Navigation destination for the home screen.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Navigation destination for the list of decks.
  ///
  /// In en, this message translates to:
  /// **'Decks'**
  String get navDecks;

  /// Navigation destination for application settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// Home: heading of the panel with what there is to study today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get homeToday;

  /// Home: how many reviews were done today.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No reviews yet today} =1{1 review today} other{{count} reviews today}}'**
  String homeReviewedToday(int count);

  /// Home: shown in the Today panel when no deck has cards to study.
  ///
  /// In en, this message translates to:
  /// **'Nothing left to study today.'**
  String get homeAllDone;

  /// Heading on the decks screen when the collection has no decks.
  ///
  /// In en, this message translates to:
  /// **'No decks yet'**
  String get decksEmptyTitle;

  /// Shown below the heading on the decks screen when the collection has no decks.
  ///
  /// In en, this message translates to:
  /// **'Decks hold your cards. Add one to start.'**
  String get decksEmpty;

  /// Heading shown in place of content that could not be loaded.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get loadErrorTitle;

  /// Shown below the heading when content could not be loaded.
  ///
  /// In en, this message translates to:
  /// **'Memuki could not load this. Try again, or restart the app if it keeps happening.'**
  String get loadErrorBody;

  /// Button that loads content again after it failed to load.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get loadErrorRetry;

  /// Heading shown instead of the app when the database cannot be opened at startup.
  ///
  /// In en, this message translates to:
  /// **'Memuki could not open your data'**
  String get startupErrorTitle;

  /// Startup error when the database was written by a newer app version.
  ///
  /// In en, this message translates to:
  /// **'Your data was saved by a newer version of Memuki. Update Memuki to open it. Your data has not been changed.'**
  String get startupErrorTooNew;

  /// Startup error when upgrading the database to the current version failed.
  ///
  /// In en, this message translates to:
  /// **'Memuki could not update your data for this version. Your data has been left as it was.'**
  String get startupErrorMigration;

  /// Startup error for any other failure to open the database.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while opening your data.'**
  String get startupErrorUnknown;

  /// Label above the technical error details on the startup error screen.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get startupErrorDetails;

  /// Settings page for mode, accent colour, card style, and density, and its heading.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// Heading above the sample card that shows the chosen appearance.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get settingsPreview;

  /// Label for the colour mode setting (system, light, dark, sepia).
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get settingsMode;

  /// Colour mode that follows the operating system between light and dark.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsModeSystem;

  /// Light colour mode.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsModeLight;

  /// Dark colour mode.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsModeDark;

  /// Colour mode with warm, aged-paper colours.
  ///
  /// In en, this message translates to:
  /// **'Sepia'**
  String get settingsModeSepia;

  /// Colour mode with black and white, strong borders, and strong colours; light or dark.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get settingsModeContrast;

  /// Accessibility label for the light/dark choice shown under the mode when high contrast is chosen.
  ///
  /// In en, this message translates to:
  /// **'High contrast in light or dark'**
  String get settingsHighContrastShade;

  /// Label for the accent colour setting.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get settingsAccent;

  /// Name of the coral accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Coral'**
  String get accentCoral;

  /// Name of the orange accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get accentOrange;

  /// Name of the mustard accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Mustard'**
  String get accentMustard;

  /// Name of the green accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// Name of the blue accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get accentBlue;

  /// Name of the purple accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get accentPurple;

  /// Name of the grey accent colour, read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'Grey'**
  String get accentGrey;

  /// Label for the setting for how study cards are drawn.
  ///
  /// In en, this message translates to:
  /// **'Card style'**
  String get settingsCardStyle;

  /// Card style: a plain rounded card.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get cardStyleStandard;

  /// Card style: a ruled notecard with a folded corner.
  ///
  /// In en, this message translates to:
  /// **'Notecard'**
  String get cardStyleNotecard;

  /// Card style: no card frame, content directly on the page.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get cardStyleMinimal;

  /// Label for the setting for how much space the interface uses.
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get settingsDensity;

  /// Density option with more space.
  ///
  /// In en, this message translates to:
  /// **'Comfortable'**
  String get densityComfortable;

  /// Density option with less space, fitting more on screen.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get densityCompact;

  /// Label for the setting that strengthens faint text and borders in every colour mode.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get settingsContrast;

  /// Contrast option: the colour mode as designed.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get contrastStandard;

  /// Contrast option: faint and muted text and borders made easier to read.
  ///
  /// In en, this message translates to:
  /// **'Increased'**
  String get contrastIncreased;

  /// Meaning of 猫 (ねこ) on the sample card in the appearance preview.
  ///
  /// In en, this message translates to:
  /// **'cat'**
  String get settingsPreviewMeaning;

  /// Grade: the answer was forgotten.
  ///
  /// In en, this message translates to:
  /// **'Again'**
  String get gradeAgain;

  /// Grade: recalled with difficulty.
  ///
  /// In en, this message translates to:
  /// **'Hard'**
  String get gradeHard;

  /// Grade: recalled correctly.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get gradeGood;

  /// Grade: recalled easily.
  ///
  /// In en, this message translates to:
  /// **'Easy'**
  String get gradeEasy;

  /// A duration in minutes, such as the interval shown on a grade button.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 min} other{{count} min}}'**
  String durationMinutes(int count);

  /// A duration in days, such as the interval shown on a grade button.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String durationDays(int count);

  /// Field editor: marks the selection as base text with a reading above it.
  ///
  /// In en, this message translates to:
  /// **'Ruby'**
  String get editorRuby;

  /// Field editor: marks the selection as emphasised.
  ///
  /// In en, this message translates to:
  /// **'Emphasis'**
  String get editorEmphasis;

  /// Field editor: marks the selection as subscript.
  ///
  /// In en, this message translates to:
  /// **'Subscript'**
  String get editorSubscript;

  /// Field editor: marks the selection as superscript.
  ///
  /// In en, this message translates to:
  /// **'Superscript'**
  String get editorSuperscript;

  /// Field editor: marks the selection as text in another language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get editorLanguage;

  /// Field editor: label of the field for a ruby's reading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get editorReading;

  /// Field editor: label of the field for a language tag such as zh-Hans.
  ///
  /// In en, this message translates to:
  /// **'Language tag'**
  String get editorLanguageTag;

  /// Field editor: removes the mark the cursor is in, keeping its text.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get editorRemoveMark;

  /// Field editor: undoes the last change.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get editorUndo;

  /// Field editor: redoes the last undone change.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get editorRedo;

  /// Template editor: heading of the front of the card, what is asked.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get templateFront;

  /// Template editor: heading of the back of the card, the answer.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get templateBack;

  /// Template editor: shown in a side of the card that has no lines.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get templateEmptySide;

  /// Template editor: adds a line that shows a field.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get templateAddField;

  /// Template editor: adds a line of text.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get templateAddText;

  /// Template editor: adds lines shown only when a field is filled.
  ///
  /// In en, this message translates to:
  /// **'Condition'**
  String get templateAddCondition;

  /// Template editor: label of the picker for which field a line shows.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get templateField;

  /// Template editor: label of the picker for what a field is on the card, which decides its styling.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get templateRole;

  /// Template editor: the role choice for a field without a role, shown as body text.
  ///
  /// In en, this message translates to:
  /// **'No role'**
  String get templateNoRole;

  /// Template editor: the role of a field that asks the question, shown large.
  ///
  /// In en, this message translates to:
  /// **'Prompt'**
  String get templateRolePrompt;

  /// Template editor: the role of a field that gives a reading, such as kana for a word.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get templateRoleReading;

  /// Template editor: the role of a field that answers the prompt.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get templateRoleAnswer;

  /// Template editor: the role of a field with an example, such as a sentence.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get templateRoleExample;

  /// Template editor: label of the picker for the field that must be filled for the lines under it to show.
  ///
  /// In en, this message translates to:
  /// **'Only when filled'**
  String get templateConditionField;

  /// Template editor: label of a line that is edited as source, because it does not fit the other kinds of line.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get templateSource;

  /// Template editor: heading of the fields a note must fill for this template to make a card.
  ///
  /// In en, this message translates to:
  /// **'Required fields'**
  String get templateRequires;

  /// Template editor: explains the required fields.
  ///
  /// In en, this message translates to:
  /// **'A note makes this card only when all of these are filled.'**
  String get templateRequiresHint;

  /// Template editor: moves a line up.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get templateMoveUp;

  /// Template editor: moves a line down.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get templateMoveDown;

  /// Template editor: removes a line.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get templateRemove;

  /// Template editor: a field the template names that the note type does not have.
  ///
  /// In en, this message translates to:
  /// **'{name} (not in this note type)'**
  String templateMissingField(String name);

  /// Template editor: a line that shows a field. {field} and {role} are pickers for the field and its role, so keep both, in the order the language needs.
  ///
  /// In en, this message translates to:
  /// **'{field} as {role}'**
  String templateFieldAs(String field, String role);

  /// Template editor: a condition; the lines under it show only when the field is filled. {field} is a picker for the field.
  ///
  /// In en, this message translates to:
  /// **'If {field} is filled'**
  String templateIfFilled(String field);

  /// Template editor: opens a menu of the kinds of line to add to a side of the card.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get templateAddLine;

  /// Template editor: opens a menu of the kinds of line to add inside a condition.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get templateAddInCondition;

  /// Template editor: explains the Field entry of the Add line menu.
  ///
  /// In en, this message translates to:
  /// **'Shows a field, styled by its role.'**
  String get templateAddFieldHint;

  /// Template editor: explains the Text entry of the Add line menu.
  ///
  /// In en, this message translates to:
  /// **'The same text on every card.'**
  String get templateAddTextHint;

  /// Template editor: explains the Condition entry of the Add line menu.
  ///
  /// In en, this message translates to:
  /// **'Lines shown only when a field is filled.'**
  String get templateAddConditionHint;

  /// Template editor: the handle that reorders a line by dragging.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get templateDrag;

  /// Template editor: opens the menu to move or remove a line.
  ///
  /// In en, this message translates to:
  /// **'Line options'**
  String get templateLineMenu;

  /// Card: label before a reference to another word, from a dictionary.
  ///
  /// In en, this message translates to:
  /// **'See also'**
  String get contentSeeAlso;

  /// Card: label before a word of opposite meaning, from a dictionary.
  ///
  /// In en, this message translates to:
  /// **'Antonym'**
  String get contentAntonym;

  /// Card: label before a word's spellings and readings, from a dictionary.
  ///
  /// In en, this message translates to:
  /// **'Forms'**
  String get contentForms;

  /// Card: button that plays a sound file, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Play {name}'**
  String mediaPlay(String name);

  /// Card: button that stops a playing sound file, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Stop {name}'**
  String mediaStop(String name);

  /// Card: button that pauses a playing video, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Pause {name}'**
  String mediaPause(String name);

  /// Card: button that turns a video's sound off, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mediaMute;

  /// Card: button that turns a video's sound on, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get mediaUnmute;

  /// Card: shown after a media file's name when the collection has no such file.
  ///
  /// In en, this message translates to:
  /// **'missing'**
  String get mediaMissing;

  /// Card: shown after a sound file's name when it could not be played.
  ///
  /// In en, this message translates to:
  /// **'can\'t play'**
  String get mediaUnplayable;

  /// Card: shown after a picture's name when it is not an image that can be shown.
  ///
  /// In en, this message translates to:
  /// **'can\'t show'**
  String get mediaUnreadable;

  /// Preset editor: section, and the label of its setting.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get presetAudio;

  /// Preset editor: help under the autoplay setting.
  ///
  /// In en, this message translates to:
  /// **'Sounds on the front play when a card is shown, and sounds on the back when it\'s revealed. Press R to play them again.'**
  String get presetAutoplayHelp;

  /// Preset editor: chip. A card's sounds play when its front, then its back, is shown.
  ///
  /// In en, this message translates to:
  /// **'Play audio automatically'**
  String get presetAutoplayAudio;

  /// Note editor: button that picks a file and puts it in the field at the cursor.
  ///
  /// In en, this message translates to:
  /// **'Add picture, sound, or video'**
  String get editorAddMedia;

  /// Note editor: message when a picked file could not be added.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add {name}'**
  String editorAddMediaFailed(String name);

  /// Field editor: label of the field that edits a block, such as a dictionary sense, as source.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get editorSource;

  /// Field editor: toolbox item that adds one meaning of a word, with its tags, glosses, and examples.
  ///
  /// In en, this message translates to:
  /// **'Sense'**
  String get editorSense;

  /// Field editor: toolbox item that adds a list, such as the glosses of a sense.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get editorList;

  /// Field editor: toolbox item that adds an example sentence with its translation.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get editorExample;

  /// Field editor: toolbox item that adds a dictionary label, such as a part of speech, to a sense.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get editorTag;

  /// Field editor: name of an item of a list.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get editorItem;

  /// Field editor: name of, and placeholder in, the translation of an example sentence.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get editorTranslation;

  /// Field editor: placeholder in the sentence of an example.
  ///
  /// In en, this message translates to:
  /// **'Sentence'**
  String get editorSentence;

  /// Field editor: adds an item to the end of a list.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get editorAddItem;

  /// Field editor: removes an item from a list.
  ///
  /// In en, this message translates to:
  /// **'Remove item'**
  String get editorRemoveItem;

  /// Field editor: label of what a tag labels, such as a part of speech.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get editorTagCategory;

  /// Field editor: label of the text a tag shows, such as adverb.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get editorTagLabel;

  /// Field editor: tag category for parts of speech.
  ///
  /// In en, this message translates to:
  /// **'Part of speech'**
  String get editorTagPos;

  /// Field editor: tag category for other labels, such as how formal a word is.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get editorTagMisc;

  /// Field editor: tag category for subjects, such as computing.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get editorTagField;

  /// Field editor: tag category for dialects.
  ///
  /// In en, this message translates to:
  /// **'Dialect'**
  String get editorTagDialect;

  /// Field editor: finishes editing a tag.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get editorDone;

  /// Field editor: heading of the blocks that can be dragged into the field.
  ///
  /// In en, this message translates to:
  /// **'Blocks'**
  String get editorToolbox;

  /// Field editor: tooltip of a block in the toolbox.
  ///
  /// In en, this message translates to:
  /// **'Drag into the field, or tap to put in at the cursor'**
  String get editorToolboxHint;

  /// Field editor: adds a dictionary label, such as a part of speech, to a sense; shown in place of the tags while there are none.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get editorAddTag;

  /// A button that closes a dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// A button that saves changes.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// Name of the collection made the first time one is needed.
  ///
  /// In en, this message translates to:
  /// **'My collection'**
  String get collectionDefaultName;

  /// Settings: opens the note types, which define the fields of notes and the cards made from them.
  ///
  /// In en, this message translates to:
  /// **'Note types'**
  String get settingsNoteTypes;

  /// Note types: shown when the collection has none.
  ///
  /// In en, this message translates to:
  /// **'No note types yet.'**
  String get noteTypesEmpty;

  /// Note types: creates a note type.
  ///
  /// In en, this message translates to:
  /// **'New note type'**
  String get noteTypesAdd;

  /// Name of the first field of a new note type.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get noteTypeDefaultFront;

  /// Name of the second field of a new note type.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get noteTypeDefaultBack;

  /// Name of a field added to a note type.
  ///
  /// In en, this message translates to:
  /// **'Field {number}'**
  String noteTypeDefaultField(int number);

  /// Name of a card added to a note type.
  ///
  /// In en, this message translates to:
  /// **'Card {number}'**
  String noteTypeDefaultCard(int number);

  /// Note types: how many fields and cards a note type has.
  ///
  /// In en, this message translates to:
  /// **'{fieldCount, plural, =1{1 field} other{{fieldCount} fields}} · {cardCount, plural, =1{1 card} other{{cardCount} cards}}'**
  String noteTypeSummary(int fieldCount, int cardCount);

  /// Note type editor: label of the note type's name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get noteTypeName;

  /// Note type editor: heading of the fields.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get noteTypeFields;

  /// Note type editor: heading of the cards, one for each card template.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get noteTypeCards;

  /// Note type editor: adds a field.
  ///
  /// In en, this message translates to:
  /// **'Add field'**
  String get noteTypeAddField;

  /// Note type editor: adds a card template.
  ///
  /// In en, this message translates to:
  /// **'Add card'**
  String get noteTypeAddCard;

  /// Note type editor: label of a field's name.
  ///
  /// In en, this message translates to:
  /// **'Field name'**
  String get noteTypeFieldName;

  /// Note type editor: label of a card's name.
  ///
  /// In en, this message translates to:
  /// **'Card name'**
  String get noteTypeCardName;

  /// Note type editor: shows or hides a field's settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get noteTypeFieldSettings;

  /// Note type editor: label of a field's language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get noteTypeFieldLanguage;

  /// Note type editor: placeholder of a field's language.
  ///
  /// In en, this message translates to:
  /// **'A language tag, such as ja'**
  String get noteTypeFieldLanguageHint;

  /// Note type editor: whether a note must fill the field.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get noteTypeFieldRequired;

  /// Note type editor: whether notes are compared by this field to warn of duplicates. Only one field can be.
  ///
  /// In en, this message translates to:
  /// **'Check for duplicates'**
  String get noteTypeFieldDuplicates;

  /// Note type editor: heading of the kinds of mark a field allows.
  ///
  /// In en, this message translates to:
  /// **'Marks'**
  String get noteTypeFieldMarks;

  /// Note type editor: allows every kind of mark in a field.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get noteTypeFieldAllMarks;

  /// Note type editor: removes a field.
  ///
  /// In en, this message translates to:
  /// **'Remove field'**
  String get noteTypeRemoveField;

  /// Note type editor: title of the dialog that confirms removing a field.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String noteTypeRemoveFieldTitle(String name);

  /// Note type editor: a field being removed is placed on cards, listed by name.
  ///
  /// In en, this message translates to:
  /// **'It is taken out of {cards}. Notes keep its values, hidden.'**
  String noteTypeRemoveFieldUsed(String cards);

  /// Note type editor: a field being removed is on no card.
  ///
  /// In en, this message translates to:
  /// **'Notes keep its values, hidden.'**
  String get noteTypeRemoveFieldUnused;

  /// Note type editor: confirms removing a field.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get noteTypeRemove;

  /// Note type editor: removes a card template.
  ///
  /// In en, this message translates to:
  /// **'Remove card'**
  String get noteTypeRemoveCard;

  /// Note type editor: deletes the note type.
  ///
  /// In en, this message translates to:
  /// **'Delete note type'**
  String get noteTypeDelete;

  /// Note type editor: title of the dialog that confirms deleting a note type.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String noteTypeDeleteTitle(String name);

  /// Note type editor: body of the dialog that confirms deleting a note type.
  ///
  /// In en, this message translates to:
  /// **'Its fields and cards go with it.'**
  String get noteTypeDeleteBody;

  /// Note type editor: confirms deleting a note type.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get noteTypeDeleteConfirm;

  /// Note type editor: shown when deleting a note type that notes use.
  ///
  /// In en, this message translates to:
  /// **'Notes use this note type, so it cannot be deleted.'**
  String get noteTypeInUse;

  /// Note type editor: title of the dialog shown when leaving with unsaved changes.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get noteTypeDiscardTitle;

  /// Note type editor: body of the dialog shown when leaving with unsaved changes.
  ///
  /// In en, this message translates to:
  /// **'Your changes to this note type are not saved.'**
  String get noteTypeDiscardBody;

  /// Note type editor: leaves without saving.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get noteTypeDiscard;

  /// Note type editor: a field or card name is empty.
  ///
  /// In en, this message translates to:
  /// **'A name is needed.'**
  String get noteTypeNameEmpty;

  /// Note type editor: a field or card name is used twice.
  ///
  /// In en, this message translates to:
  /// **'Another one has this name.'**
  String get noteTypeNameTaken;

  /// Note type editor: a card template places fields that do not exist.
  ///
  /// In en, this message translates to:
  /// **'{card} shows fields this note type does not have: {fields}'**
  String noteTypeMissingFields(String card, String fields);

  /// Note type editor: a card template's source does not have the structure of a card.
  ///
  /// In en, this message translates to:
  /// **'{card} needs a front and a back, with nothing outside them.'**
  String noteTypeCardProblem(String card);

  /// Heading over a card's preview, filled with sample values, in the note type editor.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get noteTypePreview;

  /// Note type editor: asks before a save removes cards, as notes no longer make them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 card?} other{Remove {count} cards?}}'**
  String noteTypeRemoveCardsTitle(int count);

  /// Note type editor: explains removing cards on save.
  ///
  /// In en, this message translates to:
  /// **'Notes of this type no longer make them. Their review history is kept, and they come back when notes make them again.'**
  String get noteTypeRemoveCardsBody;

  /// Name of the deck made the first time a note is added to a collection without decks.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get deckDefaultName;

  /// Note editor: faint text in an empty field, from its name.
  ///
  /// In en, this message translates to:
  /// **'{field}…'**
  String noteEditorFieldHint(String field);

  /// Note editor: the key that adds the note, such as 'Ctrl+Enter to add'.
  ///
  /// In en, this message translates to:
  /// **'{key} to add'**
  String noteEditorAddKey(String key);

  /// Note editor: the key that saves the note, such as 'Ctrl+Enter to save'.
  ///
  /// In en, this message translates to:
  /// **'{key} to save'**
  String noteEditorSaveKey(String key);

  /// Note editor: button that keeps a field's text after adding, for the next note.
  ///
  /// In en, this message translates to:
  /// **'Keep {field} for the next note'**
  String noteEditorPin(String field);

  /// Note editor: button that stops keeping a field's text after adding.
  ///
  /// In en, this message translates to:
  /// **'Clear {field} after adding'**
  String noteEditorUnpin(String field);

  /// Note editor: button listing the notes added or changed most recently.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get noteEditorRecent;

  /// Note editor: shown in an empty card outline while the note makes no cards.
  ///
  /// In en, this message translates to:
  /// **'Your cards show here as you type.'**
  String get noteEditorPreviewEmpty;

  /// Home: button that opens the note editor for a new note.
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get homeAddNote;

  /// Home: heading over the latest study sessions.
  ///
  /// In en, this message translates to:
  /// **'Recent study sessions'**
  String get homeRecentSessions;

  /// Home: when a study session started, today, such as 'Today 14:20'.
  ///
  /// In en, this message translates to:
  /// **'Today {time}'**
  String homeSessionToday(String time);

  /// Home: when a study session started, yesterday, such as 'Yesterday 21:05'.
  ///
  /// In en, this message translates to:
  /// **'Yesterday {time}'**
  String homeSessionYesterday(String time);

  /// Home: a study session's start, review count, and time spent, such as 'Today 14:20 · 23 reviews · 12 min'.
  ///
  /// In en, this message translates to:
  /// **'{when} · {count, plural, =1{1 review} other{{count} reviews}} · {time}'**
  String homeSessionDetail(String when, int count, String time);

  /// Home: share of a study session's reviews graded above Again.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String homeSessionRecalled(int percent);

  /// Stands in for a note's title when its first field is empty.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get noteEmpty;

  /// Title of the note editor for a new note.
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get noteEditorNewTitle;

  /// Title of the note editor for an existing note.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get noteEditorEditTitle;

  /// Note editor: label of the note type picker.
  ///
  /// In en, this message translates to:
  /// **'Note type'**
  String get noteEditorNoteType;

  /// Note editor: label of the deck picker.
  ///
  /// In en, this message translates to:
  /// **'Deck'**
  String get noteEditorDeck;

  /// Note editor: shown when the collection has no note types.
  ///
  /// In en, this message translates to:
  /// **'Notes are made from a note type. Make one first.'**
  String get noteEditorNoNoteTypes;

  /// Note editor: adds the new note, then clears the fields for the next.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get noteEditorAdd;

  /// Note editor: confirms a note was added.
  ///
  /// In en, this message translates to:
  /// **'Added.'**
  String get noteEditorAdded;

  /// Note editor: a required field is empty; blocks saving.
  ///
  /// In en, this message translates to:
  /// **'{field} must be filled.'**
  String noteEditorRequired(String field);

  /// Note editor: warns that a note with the same duplicate-check value exists.
  ///
  /// In en, this message translates to:
  /// **'Another note has this {field}.'**
  String noteEditorDuplicate(String field);

  /// Note editor: warns about marks of kinds the field does not allow.
  ///
  /// In en, this message translates to:
  /// **'{field} has marks it does not allow: {marks}'**
  String noteEditorDisallowed(String field, String marks);

  /// Note editor: heading over the preview of the cards the note makes.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get noteEditorCards;

  /// Note editor: deletes the note.
  ///
  /// In en, this message translates to:
  /// **'Delete note'**
  String get noteEditorDelete;

  /// Note editor: asks before deleting the note.
  ///
  /// In en, this message translates to:
  /// **'Delete this note?'**
  String get noteEditorDeleteTitle;

  /// Note editor: explains deleting a note.
  ///
  /// In en, this message translates to:
  /// **'Its cards go with it. Their review history is kept.'**
  String get noteEditorDeleteBody;

  /// Note editor: asks before leaving with unsaved changes.
  ///
  /// In en, this message translates to:
  /// **'Your changes to this note are not saved.'**
  String get noteEditorDiscardBody;

  /// Note type editor: edits a card template by arranging its fields.
  ///
  /// In en, this message translates to:
  /// **'Visual'**
  String get noteTypeVisual;

  /// Note type editor: shown when a card's source cannot be arranged visually.
  ///
  /// In en, this message translates to:
  /// **'This card can only be arranged visually once it has one front and one back, with nothing else outside them but requires and comments.'**
  String get noteTypeNotArrangeable;

  /// Decks: label of the picker of the collection the app works on.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get decksCollection;

  /// Decks: names the menu of actions on the collection, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Collection actions'**
  String get decksCollectionActions;

  /// Decks: menu entry, and dialog title, to make a collection.
  ///
  /// In en, this message translates to:
  /// **'New collection'**
  String get decksNewCollection;

  /// Decks: menu entry, and dialog title, to rename the collection.
  ///
  /// In en, this message translates to:
  /// **'Rename collection'**
  String get decksRenameCollection;

  /// Decks: menu entry to delete the collection.
  ///
  /// In en, this message translates to:
  /// **'Delete collection'**
  String get decksDeleteCollection;

  /// Decks: asks before deleting a collection.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String decksDeleteCollectionTitle(String name);

  /// Decks: explains deleting a collection.
  ///
  /// In en, this message translates to:
  /// **'Its decks, notes, note types, and cards are deleted with it.'**
  String get decksDeleteCollectionBody;

  /// Decks: label of the name field when naming a collection or deck.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get decksName;

  /// Decks: confirms making a collection or deck.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get decksCreate;

  /// Decks: button, and dialog title, to make a top-level deck.
  ///
  /// In en, this message translates to:
  /// **'Add deck'**
  String get decksAdd;

  /// Decks: names a deck's menu of actions, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String decksDeckActions(String name);

  /// Decks: menu entry, and dialog title, to make a deck below this one.
  ///
  /// In en, this message translates to:
  /// **'Add subdeck'**
  String get decksAddSubdeck;

  /// Decks: menu entry to rename a deck.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get decksRename;

  /// Decks: title of the dialog renaming a deck.
  ///
  /// In en, this message translates to:
  /// **'Rename deck'**
  String get decksRenameTitle;

  /// Decks: menu entry to open the browser filtered to a deck.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get decksBrowse;

  /// Decks: menu entry to move a deck below another.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get decksMove;

  /// Decks: title of the dialog picking where a deck goes.
  ///
  /// In en, this message translates to:
  /// **'Move “{name}” to'**
  String decksMoveTitle(String name);

  /// Decks: the choice to move a deck out from under any other.
  ///
  /// In en, this message translates to:
  /// **'Top level'**
  String get decksTopLevel;

  /// Decks: menu entry, and confirm button, to delete a deck or collection.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get decksDelete;

  /// Decks: asks before deleting a deck.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String decksDeleteTitle(String name);

  /// Decks: explains deleting a deck, with the cards in it and below it.
  ///
  /// In en, this message translates to:
  /// **'{cards, plural, =0{It has no cards.} =1{Its 1 card is removed.} other{Its {cards} cards are removed.}} {subdecks, plural, =0{} =1{So is its subdeck.} other{So are its {subdecks} subdecks.}} Review history is kept.'**
  String decksDeleteBody(int cards, int subdecks);

  /// Decks: what a deck has to study today, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{newCount} new, {learning} learning, {review} to review'**
  String decksCounts(int newCount, int learning, int review);

  /// Decks: expands a deck's subdecks, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Show subdecks of {name}'**
  String decksExpand(String name);

  /// Decks: collapses a deck's subdecks, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Hide subdecks of {name}'**
  String decksCollapse(String name);

  /// A duration in hours, such as the interval shown on a grade button.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hr} other{{count} hr}}'**
  String durationHours(int count);

  /// A duration in months, such as the interval shown on a grade button.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month} other{{count} months}}'**
  String durationMonths(int count);

  /// A duration in years, to one decimal place, such as the interval shown on a grade button.
  ///
  /// In en, this message translates to:
  /// **'{years} yr'**
  String durationYears(String years);

  /// Review: shown on a grade button instead of an interval when the grade would burn the card.
  ///
  /// In en, this message translates to:
  /// **'Burns'**
  String get studyBurns;

  /// Review: reveals the back of the card.
  ///
  /// In en, this message translates to:
  /// **'Show answer'**
  String get studyShowAnswer;

  /// Review: undoes the last grade of this session and shows that card again.
  ///
  /// In en, this message translates to:
  /// **'Undo last grade'**
  String get studyUndo;

  /// Review: menu with actions on the card shown, such as suspending it.
  ///
  /// In en, this message translates to:
  /// **'Card actions'**
  String get studyCardActions;

  /// Review: menu entry that opens the card's note in the editor.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get studyEditNote;

  /// Review: menu entry that leaves the card out of study until unsuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspend card'**
  String get studySuspend;

  /// Review: menu entry that leaves the card out of study until the next day.
  ///
  /// In en, this message translates to:
  /// **'Bury until tomorrow'**
  String get studyBury;

  /// Review: menu entry that retires the card from reviews as known.
  ///
  /// In en, this message translates to:
  /// **'Burn card'**
  String get studyBurn;

  /// Review: shown when no cards are left to study in the deck.
  ///
  /// In en, this message translates to:
  /// **'Done for now'**
  String get studyDoneTitle;

  /// Review: explains that nothing is left today.
  ///
  /// In en, this message translates to:
  /// **'No cards are left to study in this deck today.'**
  String get studyDoneBody;

  /// Review: when a learning card falls due later today.
  ///
  /// In en, this message translates to:
  /// **'The next learning card is due at {time}.'**
  String studyNextDue(String time);

  /// Review: leaves the review screen once done.
  ///
  /// In en, this message translates to:
  /// **'Back to decks'**
  String get studyBackToDecks;

  /// Review: key hint for revealing the answer. key is a key name such as Space.
  ///
  /// In en, this message translates to:
  /// **'{key} to reveal'**
  String studyKeyReveal(String key);

  /// Review: key hint for grading. keys lists the four grade keys, such as 1/2/3/4.
  ///
  /// In en, this message translates to:
  /// **'{keys} to grade'**
  String studyKeyGrade(String keys);

  /// Review: key hint for undoing the last grade. key is a key name such as Z.
  ///
  /// In en, this message translates to:
  /// **'{key} to undo'**
  String studyKeyUndo(String key);

  /// Decks: opens the review screen for a deck, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Study {name}'**
  String decksStudy(String name);

  /// Built-in note type: a front and a back, one card.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get builtInBasic;

  /// Built-in note type picker: what Basic is.
  ///
  /// In en, this message translates to:
  /// **'A front and a back, one card.'**
  String get builtInBasicDescription;

  /// Built-in note type: a front and a back, a card each way.
  ///
  /// In en, this message translates to:
  /// **'Basic + reverse'**
  String get builtInReverse;

  /// Built-in note type picker: what Basic + reverse is.
  ///
  /// In en, this message translates to:
  /// **'A front and a back, a card each way.'**
  String get builtInReverseDescription;

  /// Built-in Basic + reverse: the card asking with the front.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get builtInReverseForward;

  /// Built-in Basic + reverse: the card asking with the back.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get builtInReverseBackward;

  /// Built-in note type: a word, its reading, meaning, and an example.
  ///
  /// In en, this message translates to:
  /// **'Vocabulary'**
  String get builtInVocabulary;

  /// Built-in note type picker: what Vocabulary is.
  ///
  /// In en, this message translates to:
  /// **'A word with its reading, meaning, and an example.'**
  String get builtInVocabularyDescription;

  /// Built-in Vocabulary: the field holding the word.
  ///
  /// In en, this message translates to:
  /// **'Word'**
  String get builtInWord;

  /// Built-in Vocabulary: the field holding how the word is read.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get builtInReading;

  /// Built-in Vocabulary: the field holding what the word means.
  ///
  /// In en, this message translates to:
  /// **'Meaning'**
  String get builtInMeaning;

  /// Built-in Vocabulary: the field holding an example sentence.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get builtInExample;

  /// Built-in Vocabulary: the card asking with the word.
  ///
  /// In en, this message translates to:
  /// **'Recognition'**
  String get builtInRecognition;

  /// Review: shown under the line a typed answer is written on.
  ///
  /// In en, this message translates to:
  /// **'Type the answer, then press Enter'**
  String get studyTypeHint;

  /// Built-in note type: the back is typed in and compared.
  ///
  /// In en, this message translates to:
  /// **'Typed answer'**
  String get builtInTyped;

  /// Built-in note type picker: what Typed answer is.
  ///
  /// In en, this message translates to:
  /// **'A front, with the back typed in and checked.'**
  String get builtInTypedDescription;

  /// Template editor: adds a box to type a field's value in.
  ///
  /// In en, this message translates to:
  /// **'Typed answer'**
  String get templateAddTyped;

  /// Template editor: explains the Typed answer entry of the Add line menu.
  ///
  /// In en, this message translates to:
  /// **'A box to type a field in, checked on the back.'**
  String get templateAddTypedHint;

  /// Template editor: a line with a box to type a field in. {field} is a picker for the field.
  ///
  /// In en, this message translates to:
  /// **'Type {field}'**
  String templateTypeField(String field);

  /// Template editor: label of the picker for which field is typed.
  ///
  /// In en, this message translates to:
  /// **'Field to type'**
  String get templateTypedField;

  /// Note editor: names a cloze card in the preview, by its template's name and cloze number, such as "Cloze 2".
  ///
  /// In en, this message translates to:
  /// **'{card} {number}'**
  String noteEditorClozeCard(String card, int number);

  /// Field editor: hides the selection on a cloze card of its own.
  ///
  /// In en, this message translates to:
  /// **'Cloze'**
  String get editorCloze;

  /// Field editor: label of a cloze deletion's number, the card it is hidden on.
  ///
  /// In en, this message translates to:
  /// **'Card number'**
  String get editorClozeNumber;

  /// Built-in note type: text with parts hidden, a card for each.
  ///
  /// In en, this message translates to:
  /// **'Cloze'**
  String get builtInCloze;

  /// Built-in note type picker: what Cloze is.
  ///
  /// In en, this message translates to:
  /// **'Text with parts hidden, a card for each.'**
  String get builtInClozeDescription;

  /// Built-in Cloze: the field holding the text with cloze deletions.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get builtInClozeText;

  /// Built-in Cloze: the field holding more to show on the back.
  ///
  /// In en, this message translates to:
  /// **'Extra'**
  String get builtInClozeExtra;

  /// Navigation destination for the note and card browser.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get navBrowse;

  /// Browser: label of the box that searches the text of all fields.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get browseSearch;

  /// Browser: shows one row per note.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get browseNotes;

  /// Browser: shows one row per card.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get browseCards;

  /// Browser: screen reader label of the notes/cards switch.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get browseShow;

  /// Browser: screen reader label of the deck filter.
  ///
  /// In en, this message translates to:
  /// **'Deck'**
  String get browseDeck;

  /// Browser: the deck filter when it does not filter.
  ///
  /// In en, this message translates to:
  /// **'All decks'**
  String get browseAllDecks;

  /// Browser: screen reader label of the note type filter.
  ///
  /// In en, this message translates to:
  /// **'Note type'**
  String get browseNoteType;

  /// Browser: the note type filter when it does not filter.
  ///
  /// In en, this message translates to:
  /// **'All note types'**
  String get browseAllNoteTypes;

  /// Browser: screen reader label of the tag filter.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get browseTag;

  /// Browser: the tag filter when it does not filter.
  ///
  /// In en, this message translates to:
  /// **'All tags'**
  String get browseAllTags;

  /// Browser: screen reader label of the card state filter.
  ///
  /// In en, this message translates to:
  /// **'Card state'**
  String get browseCardState;

  /// Browser: the card state filter when it does not filter.
  ///
  /// In en, this message translates to:
  /// **'Any state'**
  String get browseAnyState;

  /// A card that has not been studied yet.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get cardStateNew;

  /// A card in learning or relearning steps.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get cardStateLearning;

  /// A card in regular review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get cardStateReview;

  /// A burned card: retired from reviews.
  ///
  /// In en, this message translates to:
  /// **'Burned'**
  String get cardStateBurned;

  /// A suspended card: left out of studying until unsuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get cardStateSuspended;

  /// A buried card: left out of studying until a later day.
  ///
  /// In en, this message translates to:
  /// **'Buried'**
  String get cardStateBuried;

  /// Browser: heading shown when the collection has no notes.
  ///
  /// In en, this message translates to:
  /// **'No notes yet'**
  String get browseEmptyTitle;

  /// Browser: shown below the heading when the collection has no notes.
  ///
  /// In en, this message translates to:
  /// **'Notes you add show up here.'**
  String get browseEmpty;

  /// Browser: heading shown when no notes or cards match the search and filters.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches'**
  String get browseNoMatchesTitle;

  /// Browser: shown below the heading when no notes or cards match the search and filters.
  ///
  /// In en, this message translates to:
  /// **'Try other words or filters.'**
  String get browseNoMatches;

  /// Browser: a note whose first field is empty.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get browseUntitled;

  /// Browser sidebar: shows everything, clearing the filters.
  ///
  /// In en, this message translates to:
  /// **'Whole collection'**
  String get browseWholeCollection;

  /// Browser sidebar: heading of the tag tree.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get browseSectionTags;

  /// Browser sidebar: heading of the card state filters.
  ///
  /// In en, this message translates to:
  /// **'Card states'**
  String get browseSectionStates;

  /// Browser table: column with each note's first field.
  ///
  /// In en, this message translates to:
  /// **'Sort field'**
  String get browseColumnSortField;

  /// Browser table: column with each note's note type.
  ///
  /// In en, this message translates to:
  /// **'Note type'**
  String get browseColumnNoteType;

  /// Browser table: column with how many cards each note has.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get browseColumnCards;

  /// Browser table: column with each card's template.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get browseColumnCard;

  /// Browser table: column with each card's deck.
  ///
  /// In en, this message translates to:
  /// **'Deck'**
  String get browseColumnDeck;

  /// Browser table: column with when each card is due, or its state when it has no due date.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get browseColumnDue;

  /// Browser: button shown when nothing matches; clears the search and every filter.
  ///
  /// In en, this message translates to:
  /// **'Clear search and filters'**
  String get browseClearFilters;

  /// Browser: screen reader label of the button that empties the search box.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get browseClearSearch;

  /// Browser sidebar: screen reader label of the chevron that expands a deck or tag.
  ///
  /// In en, this message translates to:
  /// **'Show items under {name}'**
  String browseExpand(String name);

  /// Browser sidebar: screen reader label of the chevron that collapses a deck or tag.
  ///
  /// In en, this message translates to:
  /// **'Hide items under {name}'**
  String browseCollapse(String name);

  /// Browser: screen reader label of the handle between the sidebar and the table.
  ///
  /// In en, this message translates to:
  /// **'Resize sidebar'**
  String get browseResizeSidebar;

  /// Browser: screen reader label of the handle that resizes a table column.
  ///
  /// In en, this message translates to:
  /// **'Resize {column}'**
  String browseResizeColumn(String column);

  /// Browser: screen reader label of a column header, which sorts by it.
  ///
  /// In en, this message translates to:
  /// **'Sort by {column}'**
  String browseSortBy(String column);

  /// Browser: button and menu for choosing which table columns are shown.
  ///
  /// In en, this message translates to:
  /// **'Columns'**
  String get browseColumns;

  /// Browser toolbar: clears the search and every filter; shown while any is active.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get browseClearAll;

  /// Browser: shown beside the table when several notes are selected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note selected} other{{count} notes selected}}'**
  String browseSelectedNotes(int count);

  /// Browser: shown beside the table when several cards are selected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card selected} other{{count} cards selected}}'**
  String browseSelectedCards(int count);

  /// Browser: hint under the count of selected notes or cards.
  ///
  /// In en, this message translates to:
  /// **'Ctrl-click or Shift-click rows to change the selection. Select a single row to edit it.'**
  String get browseSelectionHint;

  /// Browser: deselects every selected row.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get browseClearSelection;

  /// Browser: how many notes a selection covers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note} other{{count} notes}}'**
  String browseNoteCount(int count);

  /// Browser: how many cards a selection covers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card} other{{count} cards}}'**
  String browseCardCount(int count);

  /// Browser: screen reader label of the switch between the Basic and Advanced views.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get browseMode;

  /// Browser view switch: a simple list of notes with decks and tags.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get browseModeBasic;

  /// Browser view switch: the full table of notes or cards, with every filter and column.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get browseModeAdvanced;

  /// Browser (Basic view): screen reader label of the sort menu.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get browseSort;

  /// Browser (Basic view): sort order, most recently added notes first.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get browseSortNewest;

  /// Browser (Basic view): sort order, earliest added notes first.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get browseSortOldest;

  /// Browser (Basic view): sort order, alphabetical by each note's first field.
  ///
  /// In en, this message translates to:
  /// **'A to Z'**
  String get browseSortAlphabetical;

  /// Browser (Basic view): the control holding the filters other than the deck, such as tags, when none is set.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get browseFilters;

  /// Browser (Basic view): the Filters menu entry that does not filter by tag.
  ///
  /// In en, this message translates to:
  /// **'Any tag'**
  String get browseAnyTag;

  /// Browser (Basic view, cards): sort order, by when each card comes back, soonest first.
  ///
  /// In en, this message translates to:
  /// **'Next review'**
  String get browseSortNextReview;

  /// Browser (Basic view, cards): sort order, by how many times each card was reviewed.
  ///
  /// In en, this message translates to:
  /// **'Most reviewed'**
  String get browseSortMostReviewed;

  /// Browser (Basic view, cards): sort order, by how many times each card was forgotten after being learned.
  ///
  /// In en, this message translates to:
  /// **'Most forgotten'**
  String get browseSortMostForgotten;

  /// Browser (Basic view, cards): a new card, never reviewed.
  ///
  /// In en, this message translates to:
  /// **'Not studied yet'**
  String get browseNotStudied;

  /// Browser (Basic view, cards): a burned card, which is never reviewed again.
  ///
  /// In en, this message translates to:
  /// **'No more reviews'**
  String get browseBurnedNote;

  /// Browser (Basic view, cards): a suspended card.
  ///
  /// In en, this message translates to:
  /// **'Left out of reviews'**
  String get browseSuspendedNote;

  /// Browser (Basic view, cards): a buried card, and the day it returns.
  ///
  /// In en, this message translates to:
  /// **'Back {date}'**
  String browseBuriedUntil(String date);

  /// Browser (Basic view, cards): a card due for review today, or earlier today.
  ///
  /// In en, this message translates to:
  /// **'Due now'**
  String get browseDueNow;

  /// Browser (Basic view, cards): a card whose review day has passed.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Overdue since yesterday} other{Overdue by {days} days}}'**
  String browseOverdue(int days);

  /// Browser (Basic view, cards): a card due within the hour.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{Due in a minute} other{Due in {minutes} minutes}}'**
  String browseDueInMinutes(int minutes);

  /// Browser (Basic view, cards): a card due later today.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{Due in an hour} other{Due in {hours} hours}}'**
  String browseDueInHours(int hours);

  /// Browser (Basic view, cards): a card due tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Due tomorrow'**
  String get browseDueTomorrow;

  /// Browser (Basic view, cards): a card due within the month.
  ///
  /// In en, this message translates to:
  /// **'Due in {days} days'**
  String browseDueInDays(int days);

  /// Browser (Basic view, cards): a card due more than a month ahead.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String browseDueOn(String date);

  /// Browser (Basic view, cards): the share of a card's reviews in which it was remembered (graded above Again). Shown from five reviews.
  ///
  /// In en, this message translates to:
  /// **'{percent}% remembered'**
  String browseRecalled(int percent);

  /// Browser (Basic view, cards): how many times a card was forgotten after being learned.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Forgotten once} =2{Forgotten twice} other{Forgotten {count} times}}'**
  String browseForgotten(int count);

  /// Browser: title of the deck picker for moving cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 card to} other{Move {count} cards to}}'**
  String browseMoveTitle(int count);

  /// Browser: title of the tag picker for adding a tag.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add a tag to 1 note} other{Add a tag to {count} notes}}'**
  String browseAddTagTitle(int count);

  /// Browser: first choice of the add-tag picker, which asks for a new tag's name.
  ///
  /// In en, this message translates to:
  /// **'New tag…'**
  String get browseNewTag;

  /// Browser: title of the dialog naming a new tag to add.
  ///
  /// In en, this message translates to:
  /// **'New tag'**
  String get browseNewTagTitle;

  /// Browser: label of the new tag's name field.
  ///
  /// In en, this message translates to:
  /// **'Tag name'**
  String get browseNewTagLabel;

  /// Browser: button that adds the newly named tag.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get browseAddTagConfirm;

  /// Browser: title of the tag picker for removing a tag.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove a tag from 1 note} other{Remove a tag from {count} notes}}'**
  String browseRemoveTagTitle(int count);

  /// Browser: action that deletes the selected notes, or the notes of the selected cards, after asking.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete note…} other{Delete {count} notes…}}'**
  String browseDeleteNotes(int count);

  /// Browser: asks before deleting notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 note?} other{Delete {count} notes?}}'**
  String browseDeleteNotesTitle(int count);

  /// Browser: explains deleting notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Its cards are removed with it.} other{Their cards are removed with them.}} Review history is kept.'**
  String browseDeleteNotesBody(int count);

  /// Browser: button that deletes the notes asked about.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get browseDelete;

  /// A button on a notice that reverses what was just done.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get commonUndo;

  /// Browser: heading of the actions on the selected cards' study.
  ///
  /// In en, this message translates to:
  /// **'Study'**
  String get browseGroupStudy;

  /// Browser: heading of the study actions on selected notes, which act on all their cards.
  ///
  /// In en, this message translates to:
  /// **'Study · every card of these notes'**
  String get browseGroupStudyAll;

  /// Browser: heading of the actions moving and tagging the selection.
  ///
  /// In en, this message translates to:
  /// **'Organise'**
  String get browseGroupOrganise;

  /// Browser: action suspending cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Suspend 1 card} other{Suspend {count} cards}}'**
  String browseSuspendCards(int count);

  /// Browser: action unsuspending cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unsuspend 1 card} other{Unsuspend {count} cards}}'**
  String browseUnsuspendCards(int count);

  /// Browser: action burying cards until tomorrow.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Bury 1 card} other{Bury {count} cards}}'**
  String browseBuryCards(int count);

  /// Browser: action unburying cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unbury 1 card} other{Unbury {count} cards}}'**
  String browseUnburyCards(int count);

  /// Browser: action burning cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Burn 1 card} other{Burn {count} cards}}'**
  String browseBurnCards(int count);

  /// Browser: action unburning cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unburn 1 card} other{Unburn {count} cards}}'**
  String browseUnburnCards(int count);

  /// Browser: what suspending does.
  ///
  /// In en, this message translates to:
  /// **'Left out of study until you unsuspend them.'**
  String get browseSuspendHint;

  /// Browser: what unsuspending does.
  ///
  /// In en, this message translates to:
  /// **'Back into study as they were.'**
  String get browseUnsuspendHint;

  /// Browser: what burying does.
  ///
  /// In en, this message translates to:
  /// **'Left out of study until tomorrow.'**
  String get browseBuryHint;

  /// Browser: what unburying does.
  ///
  /// In en, this message translates to:
  /// **'Back into study today.'**
  String get browseUnburyHint;

  /// Browser: what burning does.
  ///
  /// In en, this message translates to:
  /// **'Retired from reviews as known. History is kept.'**
  String get browseBurnHint;

  /// Browser: what unburning does.
  ///
  /// In en, this message translates to:
  /// **'Back into reviews, due today.'**
  String get browseUnburnHint;

  /// Browser: what deleting notes does.
  ///
  /// In en, this message translates to:
  /// **'With all their cards. Review history is kept.'**
  String get browseDeleteHint;

  /// Browser: action moving cards to a deck picked next.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 card to deck…} other{Move {count} cards to deck…}}'**
  String browseMoveCards(int count);

  /// Browser: action adding a tag, picked next, to notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add tag to 1 note…} other{Add tag to {count} notes…}}'**
  String browseAddTagNotes(int count);

  /// Browser: action removing a tag, picked next, from notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove tag from 1 note…} other{Remove tag from {count} notes…}}'**
  String browseRemoveTagNotes(int count);

  /// Browser: notice after suspending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Suspended 1 card} other{Suspended {count} cards}}'**
  String browseSuspendedCards(int count);

  /// Browser: notice after unsuspending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unsuspended 1 card} other{Unsuspended {count} cards}}'**
  String browseUnsuspendedCards(int count);

  /// Browser: notice after burying.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Buried 1 card until tomorrow} other{Buried {count} cards until tomorrow}}'**
  String browseBuriedCards(int count);

  /// Browser: notice after unburying.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unburied 1 card} other{Unburied {count} cards}}'**
  String browseUnburiedCards(int count);

  /// Browser: notice after burning.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Burned 1 card} other{Burned {count} cards}}'**
  String browseBurnedCards(int count);

  /// Browser: notice after unburning.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unburned 1 card} other{Unburned {count} cards}}'**
  String browseUnburnedCards(int count);

  /// Browser: notice after moving cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moved 1 card to {deck}} other{Moved {count} cards to {deck}}}'**
  String browseMovedCards(int count, String deck);

  /// Browser: notice after adding a tag.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added “{tag}” to 1 note} other{Added “{tag}” to {count} notes}}'**
  String browseTagAdded(int count, String tag);

  /// Browser: notice after removing a tag.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Removed “{tag}” from 1 note} other{Removed “{tag}” from {count} notes}}'**
  String browseTagRemoved(int count, String tag);

  /// Browser: notice after deleting notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted 1 note} other{Deleted {count} notes}}'**
  String browseDeletedNotes(int count);

  /// Browser: notice after undoing an action.
  ///
  /// In en, this message translates to:
  /// **'Undone'**
  String get browseUndone;

  /// Browser: asks before burning several cards.
  ///
  /// In en, this message translates to:
  /// **'Burn {count} cards?'**
  String browseBurnTitle(int count);

  /// Browser: explains burning cards.
  ///
  /// In en, this message translates to:
  /// **'They leave reviews as known. Their history is kept, and you can unburn them later.'**
  String get browseBurnBody;

  /// Browser: button that burns the cards asked about.
  ///
  /// In en, this message translates to:
  /// **'Burn'**
  String get browseBurnConfirm;

  /// Browser: how many notes the selected cards belong to.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{From 1 note} other{From {count} notes}}'**
  String browseFromNotes(int count);

  /// Note editor: label over the note's tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get noteEditorTags;

  /// Note editor: hint in the tag input while the note has no tags.
  ///
  /// In en, this message translates to:
  /// **'Add tags'**
  String get noteEditorAddTags;

  /// Note editor: hint in the tag input after the note's tags.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get noteEditorAddTag;

  /// Note editor: accessible label of a tag chip's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove tag {name}'**
  String noteEditorRemoveTag(String name);

  /// Note editor: suggestion that makes a new tag of the name typed.
  ///
  /// In en, this message translates to:
  /// **'Create “{name}”'**
  String noteEditorNewTag(String name);

  /// Review screen: title of a session of a deck's burned cards.
  ///
  /// In en, this message translates to:
  /// **'Burned · {deck}'**
  String studyBurnedTitle(String deck);

  /// Review screen: how many burned cards are left in the session.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 burned card left} other{{count} burned cards left}}'**
  String studyBurnedLeft(int count);

  /// Review screen: under a grade that keeps a burned card burned.
  ///
  /// In en, this message translates to:
  /// **'Stays burned'**
  String get studyStaysBurned;

  /// Review screen: shown when a session of burned cards has none left.
  ///
  /// In en, this message translates to:
  /// **'Burned cards reviewed'**
  String get studyBurnedDoneTitle;

  /// Review screen: explains the end of a session of burned cards.
  ///
  /// In en, this message translates to:
  /// **'Every burned card in this deck has been reviewed this session.'**
  String get studyBurnedDoneBody;

  /// Review screen and deck menu: starts a session of the deck's burned cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Review 1 burned card} other{Review {count} burned cards}}'**
  String studyReviewBurned(int count);

  /// Settings: entry to the study presets, the shared scheduling settings of decks.
  ///
  /// In en, this message translates to:
  /// **'Study presets'**
  String get settingsPresets;

  /// Settings: the time of day at which a new study day begins.
  ///
  /// In en, this message translates to:
  /// **'Next day starts at'**
  String get settingsDayStart;

  /// Settings: heading over the settings kept on this device, such as appearance.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get settingsThisDevice;

  /// Settings: heading over the settings of the collection being worked on.
  ///
  /// In en, this message translates to:
  /// **'Collection · {collection}'**
  String settingsCollectionGroup(String collection);

  /// Settings: what the keyboard shortcuts page covers.
  ///
  /// In en, this message translates to:
  /// **'Keys for the review screen'**
  String get settingsShortcutsDetail;

  /// Settings: how many note types the collection has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note type} other{{count} note types}}'**
  String settingsNoteTypesCount(int count);

  /// Settings: how many study presets the collection has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 preset} other{{count} presets}}'**
  String settingsPresetsCount(int count);

  /// Decks: menu entry to a deck's preset and its settings.
  ///
  /// In en, this message translates to:
  /// **'Study options'**
  String get decksStudyOptions;

  /// Study options: title, with the deck's name.
  ///
  /// In en, this message translates to:
  /// **'Study options: {name}'**
  String deckOptionsTitle(String name);

  /// Study options: label of the preset the deck uses.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get deckOptionsPreset;

  /// Study options: the choice to use the parent deck's (or the default) preset.
  ///
  /// In en, this message translates to:
  /// **'Same as parent'**
  String get deckOptionsInherit;

  /// Study options: the inherited choice, with the preset it gives.
  ///
  /// In en, this message translates to:
  /// **'Same as parent ({name})'**
  String deckOptionsInherited(String name);

  /// Presets: explanation over the list.
  ///
  /// In en, this message translates to:
  /// **'Decks share their scheduling settings through presets. A deck uses its parent\'s preset unless it picks its own; top-level decks fall back to the default.'**
  String get presetsIntro;

  /// Presets: button making a preset.
  ///
  /// In en, this message translates to:
  /// **'New preset'**
  String get presetsNew;

  /// Presets: label of a preset's name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get presetName;

  /// Presets: marks the collection's default preset.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get presetDefault;

  /// Presets: how many decks pick the preset themselves.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Not picked by any deck} =1{Picked by 1 deck} other{Picked by {count} decks}}'**
  String presetDeckCount(int count);

  /// Preset editor: menu entry and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Rename preset'**
  String get presetRename;

  /// Preset editor: menu entry.
  ///
  /// In en, this message translates to:
  /// **'Delete preset'**
  String get presetDelete;

  /// Preset editor: screen-reader label of the menu button.
  ///
  /// In en, this message translates to:
  /// **'Actions for “{name}”'**
  String presetActions(String name);

  /// Preset editor: title of the delete confirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String presetDeleteTitle(String name);

  /// Preset editor: body of the delete confirmation.
  ///
  /// In en, this message translates to:
  /// **'Decks that picked it will use their parent\'s preset instead. Past reviews keep the settings they were made with.'**
  String get presetDeleteBody;

  /// Preset editor: body of the discard confirmation.
  ///
  /// In en, this message translates to:
  /// **'Your changes to this preset are not saved.'**
  String get presetDiscardBody;

  /// Preset editor: error under a number outside its range.
  ///
  /// In en, this message translates to:
  /// **'{min}–{max}'**
  String presetNumberRange(int min, int max);

  /// Preset editor: error under unreadable steps.
  ///
  /// In en, this message translates to:
  /// **'Use steps like 10m, 1h, 2d'**
  String get presetStepsInvalid;

  /// Preset editor: error when there are no learning steps.
  ///
  /// In en, this message translates to:
  /// **'Add at least one step'**
  String get presetStepsEmpty;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'Daily limits'**
  String get presetDailyLimits;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'New cards per day'**
  String get presetNewPerDay;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Reviews per day'**
  String get presetReviewsPerDay;

  /// Preset editor: help under the review limit.
  ///
  /// In en, this message translates to:
  /// **'Learning cards are not limited.'**
  String get presetReviewsPerDayHelp;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'New cards'**
  String get presetNewCards;

  /// Preset editor: setting, where new cards go among reviews.
  ///
  /// In en, this message translates to:
  /// **'Show new cards'**
  String get presetNewMix;

  /// Preset editor: new cards spread among reviews.
  ///
  /// In en, this message translates to:
  /// **'Mixed in'**
  String get presetMixMixed;

  /// Preset editor: new cards after reviews.
  ///
  /// In en, this message translates to:
  /// **'After reviews'**
  String get presetMixReviewsFirst;

  /// Preset editor: new cards before reviews.
  ///
  /// In en, this message translates to:
  /// **'Before reviews'**
  String get presetMixNewFirst;

  /// Preset editor: setting, the order new cards are introduced in.
  ///
  /// In en, this message translates to:
  /// **'Order'**
  String get presetNewOrder;

  /// Preset editor: new cards in the order they were added.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get presetOrderCreated;

  /// Preset editor: new cards shuffled.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get presetOrderRandom;

  /// Preset editor: section about hiding a note's other cards.
  ///
  /// In en, this message translates to:
  /// **'Burying siblings'**
  String get presetBurying;

  /// Preset editor: explanation of sibling burying.
  ///
  /// In en, this message translates to:
  /// **'Studying a card can hide its note\'s other cards, so you don\'t see the same note twice in a row.'**
  String get presetBuryingHelp;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'After a new or review card, hide until tomorrow'**
  String get presetBuryAfterStudy;

  /// Preset editor: chip.
  ///
  /// In en, this message translates to:
  /// **'New siblings'**
  String get presetBuryNew;

  /// Preset editor: chip.
  ///
  /// In en, this message translates to:
  /// **'Review siblings'**
  String get presetBuryReview;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'After a learning card, hide siblings'**
  String get presetBuryLearning;

  /// Preset editor: choice.
  ///
  /// In en, this message translates to:
  /// **'Until tomorrow'**
  String get presetBuryLearningDay;

  /// Preset editor: choice.
  ///
  /// In en, this message translates to:
  /// **'For this session'**
  String get presetBuryLearningSession;

  /// Preset editor: choice.
  ///
  /// In en, this message translates to:
  /// **'Don\'t hide'**
  String get presetBuryLearningNever;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'Burning and leeches'**
  String get presetBurnLeech;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Burning'**
  String get presetBurn;

  /// Preset editor: chip turning burning on.
  ///
  /// In en, this message translates to:
  /// **'Burn well-known cards'**
  String get presetBurnEnabled;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Burn at an interval of (days)'**
  String get presetBurnDays;

  /// Preset editor: help.
  ///
  /// In en, this message translates to:
  /// **'Burned cards leave daily study; review them from the deck menu.'**
  String get presetBurnHelp;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Leeches'**
  String get presetLeech;

  /// Preset editor: chip turning leeches on.
  ///
  /// In en, this message translates to:
  /// **'Mark cards forgotten often'**
  String get presetLeechEnabled;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Leech after lapses'**
  String get presetLeechLapses;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'Learning steps'**
  String get presetSteps;

  /// Preset editor: setting, steps of new cards.
  ///
  /// In en, this message translates to:
  /// **'New cards'**
  String get presetLearningSteps;

  /// Preset editor: setting, steps after a lapse.
  ///
  /// In en, this message translates to:
  /// **'Forgotten cards'**
  String get presetRelearningSteps;

  /// Preset editor: label of a steps field.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get presetStepsLabel;

  /// Preset editor: help for steps.
  ///
  /// In en, this message translates to:
  /// **'Separate steps with spaces: m for minutes, h for hours, d for days. Steps of a day or more are whole days. Forgotten cards may have no steps.'**
  String get presetStepsHelp;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'Intervals'**
  String get presetIntervals;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Graduating interval (days)'**
  String get presetGraduatingInterval;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Easy interval (days)'**
  String get presetEasyInterval;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Minimum interval after a lapse (days)'**
  String get presetMinimumInterval;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Interval kept after a lapse (%)'**
  String get presetLapseInterval;

  /// Preset editor: help.
  ///
  /// In en, this message translates to:
  /// **'0 starts over from the minimum.'**
  String get presetLapseIntervalHelp;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Maximum interval (days)'**
  String get presetMaximumInterval;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Spread'**
  String get presetFuzz;

  /// Preset editor: chip, so cards learned together don't fall due together.
  ///
  /// In en, this message translates to:
  /// **'Vary intervals slightly'**
  String get presetFuzzEnabled;

  /// Preset editor: setting for how days past due count toward the next interval.
  ///
  /// In en, this message translates to:
  /// **'Late reviews'**
  String get presetLateness;

  /// Preset editor: choice. Late days lengthen the interval but are not multiplied by the ease.
  ///
  /// In en, this message translates to:
  /// **'Add late days'**
  String get presetLatenessAdded;

  /// Preset editor: choice. Late days are multiplied by the ease, as in Anki.
  ///
  /// In en, this message translates to:
  /// **'Multiply (Anki)'**
  String get presetLatenessMultiplied;

  /// Preset editor: choice. Late days do not count.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get presetLatenessIgnored;

  /// Preset editor: help under the late reviews setting.
  ///
  /// In en, this message translates to:
  /// **'Remembering a card you reviewed late lengthens its next Good or Easy interval. Adding counts the extra days once. Multiplying grows them by the ease, so a very overdue card can jump straight to burned.'**
  String get presetLatenessHelp;

  /// Preset editor: section.
  ///
  /// In en, this message translates to:
  /// **'Ease'**
  String get presetEase;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Starting ease (%)'**
  String get presetStartingEase;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Minimum ease (%)'**
  String get presetMinimumEase;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Again lowers ease by'**
  String get presetAgainPenalty;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Hard lowers ease by'**
  String get presetHardPenalty;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Good raises low ease by'**
  String get presetGoodRecovery;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Easy raises ease by'**
  String get presetEasyBonus;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Hard interval (%)'**
  String get presetHardMultiplier;

  /// Preset editor: setting.
  ///
  /// In en, this message translates to:
  /// **'Easy bonus (%)'**
  String get presetEasyMultiplier;

  /// Study options: how many decks a preset applies to, picked or inherited.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No decks use this preset.} =1{1 deck uses this preset.} other{{count} decks use this preset, and changes apply to all of them.}}'**
  String presetUsers(int count);

  /// Study options: added when the preset is the collection's default.
  ///
  /// In en, this message translates to:
  /// **'It\'s the default for top-level decks without their own.'**
  String get presetDefaultNote;

  /// Preset editor: shown beside Save while there are unsaved changes.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get presetUnsaved;

  /// Preset editor: heading over the settings.
  ///
  /// In en, this message translates to:
  /// **'Study settings'**
  String get presetStudySettings;

  /// Preset editor: small switch beside the Study settings heading that shows advanced settings.
  ///
  /// In en, this message translates to:
  /// **'Show advanced'**
  String get presetShowAdvancedToggle;

  /// Preset editor: notice when hidden settings have errors.
  ///
  /// In en, this message translates to:
  /// **'Some advanced settings need fixing before you can save.'**
  String get presetHiddenErrors;

  /// Preset editor: button revealing advanced settings with errors.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get presetShowAdvanced;

  /// Preset editor: screen-reader label of the section list.
  ///
  /// In en, this message translates to:
  /// **'Sections'**
  String get presetSections;

  /// Settings: entry to the review screen's keyboard shortcuts, and that screen's title.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get settingsShortcuts;

  /// Keyboard shortcuts screen: explanation above the list.
  ///
  /// In en, this message translates to:
  /// **'Keys used on the review screen on this device.'**
  String get shortcutsIntro;

  /// Keyboard shortcuts: action that reveals the answer, or grades Good once revealed.
  ///
  /// In en, this message translates to:
  /// **'Reveal, then Good'**
  String get shortcutPrimary;

  /// Keyboard shortcuts: action that replays the audio of the side shown.
  ///
  /// In en, this message translates to:
  /// **'Play sounds again'**
  String get shortcutReplay;

  /// Keyboard shortcuts: button that adds a key to an action.
  ///
  /// In en, this message translates to:
  /// **'Add key'**
  String get shortcutAdd;

  /// Keyboard shortcuts: screen-reader label of the button that removes a key.
  ///
  /// In en, this message translates to:
  /// **'Remove {key}'**
  String shortcutRemove(String key);

  /// Keyboard shortcuts: shown for an action with no key.
  ///
  /// In en, this message translates to:
  /// **'No key'**
  String get shortcutNone;

  /// Keyboard shortcuts: button that restores the default keys.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get shortcutReset;

  /// Keyboard shortcuts: title of the dialog waiting for a key press.
  ///
  /// In en, this message translates to:
  /// **'Press a key for {action}'**
  String shortcutCaptureTitle(String action);

  /// Keyboard shortcuts: text of the dialog waiting for a key press.
  ///
  /// In en, this message translates to:
  /// **'Hold Ctrl, Alt, or Shift with it if you like. Esc cancels.'**
  String get shortcutCaptureBody;

  /// Keyboard shortcuts: note after a key was taken from another action.
  ///
  /// In en, this message translates to:
  /// **'{key} moved from {action}'**
  String shortcutMoved(String key, String action);

  /// Navigation: the statistics destination.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get navStats;

  /// Statistics: screen title.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statsTitle;

  /// Statistics: screen-reader label of the deck filter.
  ///
  /// In en, this message translates to:
  /// **'Deck'**
  String get statsDeck;

  /// Statistics: screen-reader label of the period choice.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get statsPeriod;

  /// Statistics: period of the last 30 days.
  ///
  /// In en, this message translates to:
  /// **'1 month'**
  String get statsPeriodMonth;

  /// Statistics: period of the last 90 days.
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get statsPeriodQuarter;

  /// Statistics: period of the last 365 days.
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get statsPeriodYear;

  /// Statistics: period covering every review.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get statsPeriodAll;

  /// Statistics: tile with today's review count.
  ///
  /// In en, this message translates to:
  /// **'Reviewed today'**
  String get statsReviewedToday;

  /// Statistics: time spent on today's reviews, such as '12 min spent'.
  ///
  /// In en, this message translates to:
  /// **'{time} spent'**
  String statsTimeSpent(String time);

  /// Statistics: tile with the cards due before the next study day.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get statsDueToday;

  /// Statistics: what the due count covers.
  ///
  /// In en, this message translates to:
  /// **'Learning and review cards'**
  String get statsDueBody;

  /// Statistics: tile with the share of review-card reviews recalled in the period.
  ///
  /// In en, this message translates to:
  /// **'Retention'**
  String get statsRetention;

  /// Statistics: how many reviews the retention is measured on.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Of 1 review} other{Of {count} reviews}}'**
  String statsRetentionBody(int count);

  /// Statistics: retention when there is nothing to measure.
  ///
  /// In en, this message translates to:
  /// **'No reviews of review cards yet'**
  String get statsRetentionNone;

  /// Statistics: tile with the current streak of study days.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get statsStreak;

  /// Statistics: a number of days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String statsDays(int count);

  /// Statistics: the longest streak, such as 'Longest: 12 days'.
  ///
  /// In en, this message translates to:
  /// **'Longest: {days}'**
  String statsLongest(String days);

  /// Statistics: section with the cards in each state.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get statsCards;

  /// Statistics: total number of cards.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card} other{{count} cards}}'**
  String statsCardsTotal(int count);

  /// Statistics: section with the review activity chart.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get statsActivity;

  /// Statistics: the activity chart has one bar per day.
  ///
  /// In en, this message translates to:
  /// **'Per day'**
  String get statsActivityPerDay;

  /// Statistics: the activity chart has one bar per week.
  ///
  /// In en, this message translates to:
  /// **'Per week'**
  String get statsActivityPerWeek;

  /// Statistics: the activity chart has one bar per month.
  ///
  /// In en, this message translates to:
  /// **'Per month'**
  String get statsActivityPerMonth;

  /// Statistics: empty review activity chart.
  ///
  /// In en, this message translates to:
  /// **'No reviews in this period'**
  String get statsActivityEmpty;

  /// Statistics: section with the calendar of the past year.
  ///
  /// In en, this message translates to:
  /// **'Daily activity'**
  String get statsCalendar;

  /// Statistics: tooltip of a calendar day.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No reviews} =1{1 review} other{{count} reviews}} · {date}'**
  String statsCalendarCell(int count, String date);

  /// Statistics: calendar legend, the low end.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get statsCalendarLess;

  /// Statistics: calendar legend, the high end.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get statsCalendarMore;

  /// Decks: deck menu entry that opens its statistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get decksStats;

  /// Dialogs: button that closes a dialog that only shows something.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// Browser: action and dialog title showing one card's review history.
  ///
  /// In en, this message translates to:
  /// **'Review history'**
  String get browseReviewHistory;

  /// Review history: shown when the card has no events.
  ///
  /// In en, this message translates to:
  /// **'This card has not been reviewed yet.'**
  String get historyEmpty;

  /// Review history: the card was burned by hand.
  ///
  /// In en, this message translates to:
  /// **'Burned'**
  String get historyBurn;

  /// Review history: a burned card was returned to reviews.
  ///
  /// In en, this message translates to:
  /// **'Unburned'**
  String get historyUnburn;

  /// Review history: the card was rescheduled.
  ///
  /// In en, this message translates to:
  /// **'Rescheduled'**
  String get historyReschedule;

  /// Review history: screen-reader text of an undone event.
  ///
  /// In en, this message translates to:
  /// **'{event}, undone'**
  String historyUndone(String event);

  /// Review history: when the card came due after the event.
  ///
  /// In en, this message translates to:
  /// **'Next in {interval}'**
  String historyNext(String interval);

  /// Review history: response time in seconds, such as '4.2 s'.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String historySeconds(String seconds);

  /// Statistics: tag on figures that follow the selected period of one month.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get statsRangeMonth;

  /// Statistics: tag on figures that follow the selected period of three months.
  ///
  /// In en, this message translates to:
  /// **'Last 3 months'**
  String get statsRangeQuarter;

  /// Statistics: tag on figures that follow the selected period of one year.
  ///
  /// In en, this message translates to:
  /// **'Last 12 months'**
  String get statsRangeYear;

  /// Statistics: tag on figures that follow the selected period covering every review.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get statsRangeAll;

  /// Statistics: tooltip of the period tag.
  ///
  /// In en, this message translates to:
  /// **'Follows the selected period'**
  String get statsRangeHint;

  /// Statistics: card distribution when there are no cards.
  ///
  /// In en, this message translates to:
  /// **'No cards yet'**
  String get statsCardsEmpty;

  /// Statistics: a share of cards, such as '42%'.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String statsShare(String percent);

  /// Statistics: time spent when it is more than nothing but under a minute.
  ///
  /// In en, this message translates to:
  /// **'< 1 min'**
  String get statsUnderMinute;

  /// Settings and import wizard: title of the Anki import.
  ///
  /// In en, this message translates to:
  /// **'Import from Anki'**
  String get importAnki;

  /// Settings: what the Anki import does.
  ///
  /// In en, this message translates to:
  /// **'An .apkg or .colpkg, with its progress'**
  String get importAnkiDetail;

  /// Anki import: step where the file is chosen.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get importStepFile;

  /// Anki import: step listing the decks the import creates.
  ///
  /// In en, this message translates to:
  /// **'Decks'**
  String get importStepDecks;

  /// Anki import: step choosing which note types to import.
  ///
  /// In en, this message translates to:
  /// **'Note types'**
  String get importStepNoteTypes;

  /// Anki import: step choosing which fields each card shows.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get importStepFields;

  /// Anki import: last step, what will be imported.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get importStepSummary;

  /// Anki import: the current step.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {count} · {title}'**
  String importStep(int step, int count, String title);

  /// Anki import: how to make the file.
  ///
  /// In en, this message translates to:
  /// **'In Anki, use File › Export and pick “Anki Collection Package”, or “Anki Deck Package” with scheduling information and media included.'**
  String get importFileHint;

  /// Anki import: button that opens the file picker.
  ///
  /// In en, this message translates to:
  /// **'Choose file…'**
  String get importChooseFile;

  /// Anki import: shown while the file is read.
  ///
  /// In en, this message translates to:
  /// **'Reading {name}…'**
  String importReading(String name);

  /// Anki import: the chosen file is not a readable Anki package.
  ///
  /// In en, this message translates to:
  /// **'Could not read this file: {error}'**
  String importReadFailed(String error);

  /// Anki import: goes to the next step.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get importNext;

  /// Anki import: goes to the previous step.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get importPrevious;

  /// Anki import: starts the import.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importStart;

  /// Anki import: heading of the choice of collection.
  ///
  /// In en, this message translates to:
  /// **'Import into'**
  String get importInto;

  /// Anki import: import into a new collection.
  ///
  /// In en, this message translates to:
  /// **'New collection'**
  String get importNewCollection;

  /// Anki import: label of the new collection's name.
  ///
  /// In en, this message translates to:
  /// **'Name of the new collection'**
  String get importCollectionName;

  /// Anki import: cards in a deck.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card} other{{count} cards}}'**
  String importCards(int count);

  /// Anki import: notes of a note type.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note} other{{count} notes}}'**
  String importNotes(int count);

  /// Anki import: toggle that includes a note type.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importInclude;

  /// Anki import: step putting Anki note types into existing ones.
  ///
  /// In en, this message translates to:
  /// **'Mapping'**
  String get importStepMapping;

  /// Anki import: what the mapping step is for.
  ///
  /// In en, this message translates to:
  /// **'Choose where each note type\'s notes go: a new type, or one you already have.'**
  String get importIntroMapping;

  /// Anki import: how many fields a note type has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 field} other{{count} fields}}'**
  String importFieldCount(int count);

  /// Anki import: how to change which fields and cards go where.
  ///
  /// In en, this message translates to:
  /// **'Tap a field, then the one it goes to. Tap it again to leave it out.'**
  String get importMapHint;

  /// Anki import: every field and card of a note type goes to its own field and card of the type it maps onto.
  ///
  /// In en, this message translates to:
  /// **'{fields, plural, =1{The field} other{All {fields} fields}} and {cards, plural, =1{1 card} other{{cards} cards}} match'**
  String importMapAllMatch(int fields, int cards);

  /// Anki import: opens the field and card lines of a note type whose fields all match.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get importMapEdit;

  /// Anki import: choice that imports an Anki note type as a new one.
  ///
  /// In en, this message translates to:
  /// **'New type'**
  String get importMapKeepNew;

  /// Anki import: an Anki field joined to a Memuki field, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{field}, goes to {target}'**
  String importMapLinked(String field, String target);

  /// Anki import: an Anki field left out, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{field}, not imported'**
  String importMapUnlinked(String field);

  /// Anki import: picker of the note type an Anki one maps onto, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Note type'**
  String get importMapTarget;

  /// Anki import: a built-in note type the import would create, in the picker.
  ///
  /// In en, this message translates to:
  /// **'{name} (built-in)'**
  String importMapBuiltIn(String name);

  /// Anki import: heading over where each Anki field goes.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get importMapFields;

  /// Anki import: heading over which card each Anki card template becomes.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get importMapCards;

  /// Anki import: fields shown on a card's front.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get importFront;

  /// Anki import: fields shown on a card's back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get importBack;

  /// Anki import summary: target collection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get importLabelCollection;

  /// Anki import summary: number of decks.
  ///
  /// In en, this message translates to:
  /// **'Decks'**
  String get importLabelDecks;

  /// Anki import summary: number of note types.
  ///
  /// In en, this message translates to:
  /// **'Note types'**
  String get importLabelNoteTypes;

  /// Anki import: notes a re-import adds.
  ///
  /// In en, this message translates to:
  /// **'New notes'**
  String get importLabelNewNotes;

  /// Anki import: cards a re-import adds.
  ///
  /// In en, this message translates to:
  /// **'New cards'**
  String get importLabelNewCards;

  /// Anki import: reviews a re-import adds.
  ///
  /// In en, this message translates to:
  /// **'New reviews'**
  String get importLabelNewReviews;

  /// Anki import: notes already in the collection whose fields a re-import changed.
  ///
  /// In en, this message translates to:
  /// **'Updated notes'**
  String get importLabelUpdatedNotes;

  /// Anki import: notes already in the collection a re-import left as they were.
  ///
  /// In en, this message translates to:
  /// **'Unchanged notes'**
  String get importLabelUnchangedNotes;

  /// Anki import: summary note that a re-import updates notes instead of adding them again.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note is} other{{count} notes are}} already in {collection}. They\'re updated where they changed in Anki; nothing is duplicated.'**
  String importAlreadyHere(int count, String collection);

  /// Anki import: progress of a re-import through media files, most of which are already there.
  ///
  /// In en, this message translates to:
  /// **'Checking media files: {done} of {total}'**
  String importPhaseMediaCheck(String done, String total);

  /// Anki import: progress of a re-import through notes, most of which are already there.
  ///
  /// In en, this message translates to:
  /// **'Checking notes, cards and history: {done} of {total} notes'**
  String importPhaseNotesCheck(String done, String total);

  /// Anki import summary: number of notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get importLabelNotes;

  /// Anki import summary: number of cards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get importLabelCards;

  /// Anki import summary: number of past reviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get importLabelReviews;

  /// Anki import summary: media files added.
  ///
  /// In en, this message translates to:
  /// **'Media files'**
  String get importLabelMedia;

  /// Anki import summary: media files the notes refer to but the package lacks.
  ///
  /// In en, this message translates to:
  /// **'Missing media files'**
  String get importLabelMissingMedia;

  /// Anki import: progress while importing.
  ///
  /// In en, this message translates to:
  /// **'Importing… {percent}%'**
  String importRunning(int percent);

  /// Anki import: heading once the import is done.
  ///
  /// In en, this message translates to:
  /// **'Import finished'**
  String get importDone;

  /// Anki import: the import stopped with an error.
  ///
  /// In en, this message translates to:
  /// **'The import failed: {error}'**
  String importFailed(String error);

  /// Anki import: closes the wizard after importing.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get importClose;

  /// Anki import: detail under the reading message.
  ///
  /// In en, this message translates to:
  /// **'Reading decks, notes and review history'**
  String get importReadingDetail;

  /// Anki import: before the first progress arrives.
  ///
  /// In en, this message translates to:
  /// **'Getting ready…'**
  String get importStarting;

  /// Anki import: progress while adding media.
  ///
  /// In en, this message translates to:
  /// **'Adding media files: {done} of {total}'**
  String importPhaseMedia(String done, String total);

  /// Anki import: progress while writing notes.
  ///
  /// In en, this message translates to:
  /// **'Adding notes, cards and history: {done} of {total} notes'**
  String importPhaseNotes(String done, String total);

  /// Anki import: last phase, attaching tags.
  ///
  /// In en, this message translates to:
  /// **'Tagging notes…'**
  String get importPhaseTags;

  /// Anki import: overall progress and a reminder not to leave.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · Keep this page open until the import finishes'**
  String importKeepOpen(int percent);

  /// Anki import: goes to the decks after importing.
  ///
  /// In en, this message translates to:
  /// **'Open decks'**
  String get importOpenDecks;

  /// Anki import: what the file step is for.
  ///
  /// In en, this message translates to:
  /// **'Choose the Anki export to bring in. Nothing is changed until the last step.'**
  String get importIntroFile;

  /// Anki import: what the decks step is for.
  ///
  /// In en, this message translates to:
  /// **'These decks are created, with the cards shown. Choose the collection they go into.'**
  String get importIntroDecks;

  /// Anki import: what the note types step is for.
  ///
  /// In en, this message translates to:
  /// **'Tick the note types to import. Skipped ones bring none of their notes or cards.'**
  String get importIntroNoteTypes;

  /// Anki import: what the fields step is for.
  ///
  /// In en, this message translates to:
  /// **'Pick the fields each card shows on its front and back. They start as your Anki templates show them.'**
  String get importIntroFields;

  /// Anki import: what the summary step is for.
  ///
  /// In en, this message translates to:
  /// **'Check what will be imported, then start. Your Anki progress comes along.'**
  String get importIntroSummary;

  /// Anki import: shown once the import finished.
  ///
  /// In en, this message translates to:
  /// **'Your Anki collection is in Memuki, with its progress.'**
  String get importIntroDone;

  /// Anki import: size of the chosen file.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String importFileSize(double size);

  /// Anki import: replaces the chosen file.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get importChooseOther;

  /// Settings: heading over backing up and restoring.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get settingsBackupGroup;

  /// Settings: makes a backup of everything.
  ///
  /// In en, this message translates to:
  /// **'Back up'**
  String get backupAction;

  /// Settings: what a backup holds.
  ///
  /// In en, this message translates to:
  /// **'Everything in one file: notes, progress, review history and media'**
  String get backupActionDetail;

  /// Settings: replaces everything with a backup.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreAction;

  /// Settings: what restoring does.
  ///
  /// In en, this message translates to:
  /// **'Replaces everything with a backup; your current data is kept aside'**
  String get restoreActionDetail;

  /// Backup: title of the folder picker.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder for the backup'**
  String get backupChooseFolder;

  /// Backup: shown while the backup is written and checked.
  ///
  /// In en, this message translates to:
  /// **'Backing up and checking the backup…'**
  String get backupWorking;

  /// Backup: heading once the backup is saved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get backupSaved;

  /// Backup: what a backup holds.
  ///
  /// In en, this message translates to:
  /// **'{notes} notes with {reviews} reviews and {media} media over {collections, plural, =1{1 collection} other{{collections} collections}}.'**
  String backupContents(int notes, int reviews, int media, int collections);

  /// Backup: media listed in the collection whose files were not found.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 media file was already missing, so it is not in the backup.} other{{count} media files were already missing, so they are not in the backup.}}'**
  String backupMissingMedia(int count);

  /// Backup and restore: heading when backing up or restoring fails.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work'**
  String get backupFailed;

  /// Restore: shown while the chosen backup is unpacked and checked.
  ///
  /// In en, this message translates to:
  /// **'Checking the backup…'**
  String get restoreChecking;

  /// Restore: confirmation heading.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get restoreConfirmTitle;

  /// Restore: when the backup was made.
  ///
  /// In en, this message translates to:
  /// **'Made {when}:'**
  String restoreMadeOn(String when);

  /// Restore: what confirming does.
  ///
  /// In en, this message translates to:
  /// **'Memuki restarts with the backup in place of everything it has now. Your current data is moved to a safety folder, not deleted.'**
  String get restoreConfirmMessage;

  /// Restore: confirms the restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreConfirm;

  /// Backup: step while the database is copied.
  ///
  /// In en, this message translates to:
  /// **'Copying the database'**
  String get backupPhaseSnapshot;

  /// Backup: step while media files are added.
  ///
  /// In en, this message translates to:
  /// **'Packing media files: {done} of {total}'**
  String backupPhaseMedia(int done, int total);

  /// Backup and restore: step while each file in the backup is unpacked and checked.
  ///
  /// In en, this message translates to:
  /// **'Checking files: {done} of {total}'**
  String backupPhaseVerify(int done, int total);

  /// Backup and restore: step while SQLite checks the database.
  ///
  /// In en, this message translates to:
  /// **'Checking the database'**
  String get backupPhaseDatabase;

  /// Backup: closes the saved dialog.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get backupFinish;

  /// Backup: label of the saved file tile, which opens its folder.
  ///
  /// In en, this message translates to:
  /// **'Show the backup in the file manager'**
  String get backupShowFile;

  /// Settings: heading over the privacy policy, terms of service and support links.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAboutGroup;

  /// Settings and sync sign-in: opens Memuki's privacy policy in the browser.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get settingsPrivacy;

  /// Settings and sync sign-in: opens Memuki's terms of service in the browser.
  ///
  /// In en, this message translates to:
  /// **'Terms of service'**
  String get settingsTerms;

  /// Settings: opens an email to Memuki's support address.
  ///
  /// In en, this message translates to:
  /// **'Contact support'**
  String get settingsSupport;

  /// Sync page: note under the sign-in options, shown only for memuki.app, with links to the terms and privacy policy below it.
  ///
  /// In en, this message translates to:
  /// **'By signing in, you agree to the terms of service and privacy policy of Memuki\'s online services.'**
  String get syncAgreement;

  /// Settings: heading over actions that cannot be undone.
  ///
  /// In en, this message translates to:
  /// **'Danger zone'**
  String get settingsDangerGroup;

  /// Settings: deletes every collection, note, review and media file.
  ///
  /// In en, this message translates to:
  /// **'Delete all data'**
  String get deleteAllAction;

  /// Settings: what deleting all data removes.
  ///
  /// In en, this message translates to:
  /// **'Every collection, note, review and media file on this device'**
  String get deleteAllDetail;

  /// Delete all data: confirmation heading.
  ///
  /// In en, this message translates to:
  /// **'Delete all local data?'**
  String get deleteAllTitle;

  /// Delete all data: what confirming does.
  ///
  /// In en, this message translates to:
  /// **'All collections, notes, review history and media will be permanently deleted. Your appearance and device settings will be kept.'**
  String get deleteAllMessage;

  /// Delete all data: deletes straight away, without a backup.
  ///
  /// In en, this message translates to:
  /// **'Delete without backup'**
  String get deleteAllConfirm;

  /// Delete all data: main button; makes a backup, then deletes once it is saved.
  ///
  /// In en, this message translates to:
  /// **'Back up first'**
  String get deleteAllBackUpFirst;

  /// Delete all data: the warning set apart under the message.
  ///
  /// In en, this message translates to:
  /// **'This action cannot be undone.'**
  String get deleteAllWarning;

  /// Settings: the app's release version at the bottom of the page, such as 0.1.0-alpha.2, or dev for builds outside a release.
  ///
  /// In en, this message translates to:
  /// **'Memuki {version}'**
  String settingsVersion(String version);

  /// Settings: heading over syncing with a server.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get settingsSyncGroup;

  /// Settings: row opening the sync page.
  ///
  /// In en, this message translates to:
  /// **'Sync account'**
  String get settingsSync;

  /// Settings: subtitle of the sync row when this device is not signed in.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get settingsSyncSignedOut;

  /// Settings: subtitle of the sync row when signed in.
  ///
  /// In en, this message translates to:
  /// **'Signed in to {server}'**
  String settingsSyncSignedIn(String server);

  /// Sync page: explanation above the sign-in options.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync your collections between your devices. They are encrypted on this device, so the server cannot read them.'**
  String get syncIntro;

  /// Sync page: label of the server address field.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get syncServer;

  /// Sync page: button that loads the sign-in options of the server typed in.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get syncServerLoad;

  /// Sync page: sign-in button for one provider.
  ///
  /// In en, this message translates to:
  /// **'Continue with {provider}'**
  String syncContinueWith(String provider);

  /// Sync page: shown while the browser sign-in is open.
  ///
  /// In en, this message translates to:
  /// **'Finish signing in in your browser.'**
  String get syncWaitingForBrowser;

  /// Sync page: the server lists no providers.
  ///
  /// In en, this message translates to:
  /// **'This server has no sign-in methods the app can use.'**
  String get syncNoMethods;

  /// Sync page: loading the server's sign-in options failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check the address and your connection.'**
  String get syncServerUnreachable;

  /// Sync page: the sign-in failed or was cancelled.
  ///
  /// In en, this message translates to:
  /// **'Signing in didn\'t work. Please try again.'**
  String get syncSignInFailed;

  /// Sync page: title of the signed-in panel.
  ///
  /// In en, this message translates to:
  /// **'Syncing with your {server} account'**
  String syncSignedInTo(String server);

  /// Sync page: title above the sign-in options.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your {server} account'**
  String syncSignInTitle(String server);

  /// Sync page: quiet button that shows the server address field, for self-hosted servers.
  ///
  /// In en, this message translates to:
  /// **'Change server'**
  String get syncChangeServer;

  /// Sync page: how this device signed in.
  ///
  /// In en, this message translates to:
  /// **'Signed in with {method}'**
  String syncSignedInWith(String method);

  /// Sync page: how and when this device signed in.
  ///
  /// In en, this message translates to:
  /// **'Signed in with {method} on {date}'**
  String syncSignedInWithOn(String method, String date);

  /// Sync page: button opening the server's account page (sign-in methods, devices, deleting the account) in the browser.
  ///
  /// In en, this message translates to:
  /// **'Account page'**
  String get syncManageAccount;

  /// Sync page: button signing this device out.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get syncSignOut;

  /// Sync page: notice after signing out.
  ///
  /// In en, this message translates to:
  /// **'Signed out. Your data stays on this device.'**
  String get syncSignedOut;

  /// Sync page: heading when this device doesn't have the account's encryption key yet.
  ///
  /// In en, this message translates to:
  /// **'Unlock sync on this device'**
  String get syncLockedTitle;

  /// Sync page: explains how to unlock a new device.
  ///
  /// In en, this message translates to:
  /// **'Your data is end-to-end encrypted. Enter the 24-word recovery key from one of your other devices (Settings → Sync → Recovery key).'**
  String get syncLockedBody;

  /// Sync page: label of the field for entering the recovery key.
  ///
  /// In en, this message translates to:
  /// **'Recovery key'**
  String get syncRecoveryKeyField;

  /// Sync page: button that unlocks this device with the recovery key.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get syncUnlock;

  /// Sync page: error when the entered recovery key is wrong.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t this account\'s recovery key. Check the words and their order.'**
  String get syncWrongRecoveryKey;

  /// Sync page: row that shows the recovery key.
  ///
  /// In en, this message translates to:
  /// **'Recovery key'**
  String get syncRecoveryKey;

  /// Sync page: under the recovery key row, while it is the account's only way to unlock.
  ///
  /// In en, this message translates to:
  /// **'The only way to unlock sync on a new device for now. Keep a copy somewhere safe.'**
  String get syncRecoveryKeyDetail;

  /// Sync page: row that makes a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'Replace recovery key'**
  String get syncReplaceRecoveryKey;

  /// Sync page: under the replace recovery key row.
  ///
  /// In en, this message translates to:
  /// **'The old words stop working.'**
  String get syncReplaceRecoveryKeyDetail;

  /// Sync page: title of the dialog confirming a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'Replace the recovery key?'**
  String get syncReplaceRecoveryTitle;

  /// Sync page: body of the dialog confirming a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'You get 24 new words. The old ones stop working, so update any copy you kept. Devices already unlocked stay unlocked.'**
  String get syncReplaceRecoveryBody;

  /// Sync page: confirm button for replacing the recovery key.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get syncReplace;

  /// Sync page: title of the dialog showing the recovery key's words.
  ///
  /// In en, this message translates to:
  /// **'Your recovery key'**
  String get syncRecoveryWordsTitle;

  /// Sync page: text above the recovery key's words.
  ///
  /// In en, this message translates to:
  /// **'Write these words down, in order, and keep them somewhere safe. Anyone with them and access to your account can read your synced data.'**
  String get syncRecoveryWordsBody;

  /// Sync page: under the recovery key row, once a passkey can also unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlocks sync on a new device if you lose your passkeys. Keep a copy somewhere safe.'**
  String get syncRecoveryKeyBackupDetail;

  /// Sync page: under the passkey unlock row, while no passkey can unlock.
  ///
  /// In en, this message translates to:
  /// **'Pick one of your passkeys in the browser to unlock new devices with it.'**
  String get syncPasskeyUnlockDetail;

  /// Sync page: notice after a passkey was given a key slot.
  ///
  /// In en, this message translates to:
  /// **'This passkey now unlocks sync on new devices'**
  String get syncPasskeySlotAdded;

  /// Sync page: the passkey used gave no PRF output, or has no key slot.
  ///
  /// In en, this message translates to:
  /// **'This passkey or browser can\'t unlock sync. Your recovery key still works.'**
  String get syncPasskeyCantUnlock;

  /// Sync page: above the ways to unlock a new device.
  ///
  /// In en, this message translates to:
  /// **'Your data is end-to-end encrypted. Unlock it with one of these:'**
  String get syncLockedChoose;

  /// Sync page: unlocks this device with a passkey that has a key slot.
  ///
  /// In en, this message translates to:
  /// **'Use your passkey'**
  String get syncUseYourPasskey;

  /// Sync page: shows the field for the 24-word recovery key.
  ///
  /// In en, this message translates to:
  /// **'Enter recovery key'**
  String get syncEnterRecoveryKey;

  /// Sync page: goes back from the recovery key field to the ways to unlock.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get syncBack;

  /// Sync page: saves the recovery key's words to a text file.
  ///
  /// In en, this message translates to:
  /// **'Save to file'**
  String get syncSaveToFile;

  /// Sync page: notice after the recovery key was saved to a file.
  ///
  /// In en, this message translates to:
  /// **'Recovery key saved'**
  String get syncRecoverySaved;

  /// First line of the saved recovery key file.
  ///
  /// In en, this message translates to:
  /// **'Memuki recovery key for {server}'**
  String syncRecoveryFileTitle(String server);

  /// Sync page: heading over the ways a new device can unlock synced data.
  ///
  /// In en, this message translates to:
  /// **'Recovery methods'**
  String get syncRecoveryMethods;

  /// Sync page: marks a recovery method that is set up.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get syncIsSetUp;

  /// Sync page: marks a recovery method that is not set up and can't be yet.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get syncNotSetUp;

  /// Sync page: button that sets a recovery method up.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get syncSetUp;

  /// Sync page: why the passkey recovery method can't be set up.
  ///
  /// In en, this message translates to:
  /// **'Add a passkey under Sign-in methods first.'**
  String get syncPasskeyNeedsSignIn;

  /// Sync page: row that lets one more passkey unlock new devices.
  ///
  /// In en, this message translates to:
  /// **'Add another passkey'**
  String get syncPasskeyUnlockAnother;

  /// Sync page: under the recovery key on a device unlocked another way.
  ///
  /// In en, this message translates to:
  /// **'Its words are on the device that made it. Tap to make a new one here.'**
  String get syncRecoveryKeyNotHere;

  /// Sync page: opens the recovery key, to see, save, or replace it.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get syncManage;

  /// Sync page: recovery method that unlocks a new device with a code from this one.
  ///
  /// In en, this message translates to:
  /// **'Another device'**
  String get syncOtherDevice;

  /// Sync page: under the other device recovery method.
  ///
  /// In en, this message translates to:
  /// **'Show a code here to unlock sync on a new device.'**
  String get syncOtherDeviceDetail;

  /// Sync page: button that shows a code for another device.
  ///
  /// In en, this message translates to:
  /// **'Enroll'**
  String get syncEnroll;

  /// Sync page: title of the dialog with the code for another device.
  ///
  /// In en, this message translates to:
  /// **'Enroll other device'**
  String get syncEnrollTitle;

  /// Sync page: how to use the enrollment code.
  ///
  /// In en, this message translates to:
  /// **'On the new device, sign in, choose Use another device, and type this code. Keep this open until it\'s unlocked.'**
  String get syncEnrollBody;

  /// Sync page: the other device used the code.
  ///
  /// In en, this message translates to:
  /// **'The other device is unlocked'**
  String get syncEnrollDone;

  /// Sync page: the enrollment code is older than five minutes.
  ///
  /// In en, this message translates to:
  /// **'This code expired. Close and enroll again for a new one.'**
  String get syncEnrollExpired;

  /// Sync page: unlocks this device with a code shown on another one.
  ///
  /// In en, this message translates to:
  /// **'Use another device'**
  String get syncUseOtherDevice;

  /// Sync page: how to get an enrollment code.
  ///
  /// In en, this message translates to:
  /// **'On a device that\'s already unlocked, open Settings → Sync and choose Enroll under Recovery methods. Type the code it shows.'**
  String get syncLockedCodeBody;

  /// Sync page: label of the field for the enrollment code.
  ///
  /// In en, this message translates to:
  /// **'Code from your other device'**
  String get syncEnrollmentCodeField;

  /// Sync page: the typed enrollment code is wrong.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t the code your other device shows. Check it and try again.'**
  String get syncWrongEnrollmentCode;

  /// Sync page: there is no enrollment in progress.
  ///
  /// In en, this message translates to:
  /// **'No device is showing a code right now. Choose Enroll on your other device first; a code works for five minutes.'**
  String get syncNoEnrollment;

  /// Sync page: time left on the enrollment code, as m:ss.
  ///
  /// In en, this message translates to:
  /// **'Expires in {time}'**
  String syncEnrollExpiresIn(String time);

  /// Settings: row and page title for what uses space on this device.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsStorage;

  /// Settings: subtitle of the Storage row.
  ///
  /// In en, this message translates to:
  /// **'What uses space on this device'**
  String get settingsStorageDetail;

  /// Storage page: the database, with all notes, cards, and review history.
  ///
  /// In en, this message translates to:
  /// **'Notes and reviews'**
  String get storageDatabase;

  /// Storage page: subtitle of the notes and reviews row.
  ///
  /// In en, this message translates to:
  /// **'The database'**
  String get storageDatabaseDetail;

  /// Storage page: all images, audio, and video on this device.
  ///
  /// In en, this message translates to:
  /// **'Media files'**
  String get storageMedia;

  /// Storage page: safety copies of the data kept from app updates and restores.
  ///
  /// In en, this message translates to:
  /// **'Old copies'**
  String get storageLeftovers;

  /// Storage page: subtitle of the old copies row.
  ///
  /// In en, this message translates to:
  /// **'{size} kept from app updates and restores'**
  String storageLeftoversDetail(String size);

  /// Storage page: button (and dialog confirm) that removes the old copies.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get storageRemove;

  /// Storage page: dialog title before removing old copies.
  ///
  /// In en, this message translates to:
  /// **'Remove old copies?'**
  String get storageRemoveLeftoversTitle;

  /// Storage page: dialog message before removing old copies.
  ///
  /// In en, this message translates to:
  /// **'These are safety copies of your data from before an app update or a restore. Your current data isn\'t affected.'**
  String get storageRemoveLeftoversBody;

  /// Storage page: a collection's media files in total.
  ///
  /// In en, this message translates to:
  /// **'All media'**
  String get storageAllMedia;

  /// Storage page: number of media files.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String storageFiles(int count);

  /// Storage page: number of media files a deck uses, some of which other decks use too (they count toward each deck).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file, some shared with other decks} other{{count} files, some shared with other decks}}'**
  String storageFilesShared(int count);

  /// Storage page: media files no visible note or card template uses any more, such as those of a deleted deck. They're already removed from the server.
  ///
  /// In en, this message translates to:
  /// **'Media from deleted notes'**
  String get storageUnused;

  /// Storage page: subtitle of the media from deleted notes row.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file no note uses any more, {size}} other{{count} files no note uses any more, {size}}}'**
  String storageUnusedDetail(int count, String size);

  /// Storage page: button (and dialog confirm) that removes media from deleted notes from this device and the collection.
  ///
  /// In en, this message translates to:
  /// **'Clean up'**
  String get storageCleanUp;

  /// Storage page: dialog title before cleaning up media from deleted notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Clean up 1 file?} other{Clean up {count} files?}}'**
  String storageDeleteUnusedTitle(int count);

  /// Storage page: dialog message before cleaning up media from deleted notes.
  ///
  /// In en, this message translates to:
  /// **'No note or card template uses them any more. They\'re removed from this device now, and from your other devices when they sync.'**
  String get storageDeleteUnusedBody;

  /// Storage page: notice after cleaning up media from deleted notes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Cleaned up 1 file} other{Cleaned up {count} files}}'**
  String storageDeletedUnused(int count);

  /// Storage page: notice when removing old copies or unused media failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t free the space. Try again.'**
  String get storageActionFailed;

  /// Sync page: heading over storage used.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get syncStorage;

  /// Sync page: storage used on a server without a limit.
  ///
  /// In en, this message translates to:
  /// **'{used} used'**
  String syncStorageUsed(String used);

  /// Sync page, storage: a collection on the server that this device doesn't have, in place of its name.
  ///
  /// In en, this message translates to:
  /// **'A collection not on this device'**
  String get syncStorageOtherCollection;

  /// Sync page: heading over this device's collections that don't sync, because their copy on the server was deleted.
  ///
  /// In en, this message translates to:
  /// **'Collections not synced'**
  String get syncNotSynced;

  /// Sync page, collections not synced: the collection exists only on this device and isn't synced.
  ///
  /// In en, this message translates to:
  /// **'Only on this device. Not synced to the server.'**
  String get syncNotSyncedDetail;

  /// Sync page, storage: button to start syncing a collection again, uploading it to the server.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncResumeCollection;

  /// Sync page, storage: button (and dialog confirm) that deletes a collection's copy on the server.
  ///
  /// In en, this message translates to:
  /// **'Delete from server'**
  String get syncDeleteFromServer;

  /// Sync page, storage: dialog title before deleting a collection's copy on the server.
  ///
  /// In en, this message translates to:
  /// **'Delete {name} from the server?'**
  String syncDeleteCollectionTitle(String name);

  /// Sync page, storage: dialog message before deleting a collection's copy on the server.
  ///
  /// In en, this message translates to:
  /// **'Its notes, review history, and media are removed from the server. Your devices keep their copy but stop syncing it, until you choose Sync for it on a device.'**
  String get syncDeleteCollectionBody;

  /// Sync page: storage used and the account's limit.
  ///
  /// In en, this message translates to:
  /// **'{used} of {quota} used'**
  String syncStorageUsedOf(String used, String quota);

  /// Sync page: a size in megabytes.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String syncSizeMB(String size);

  /// Sync page: a size in gigabytes.
  ///
  /// In en, this message translates to:
  /// **'{size} GB'**
  String syncSizeGB(String size);

  /// Sync page: heading over the account's sign-in methods.
  ///
  /// In en, this message translates to:
  /// **'Sign-in methods'**
  String get syncMethods;

  /// Sync page: when a sign-in method was added.
  ///
  /// In en, this message translates to:
  /// **'Added {date}'**
  String syncMethodSince(String date);

  /// Sync page: row and dialog title for linking another provider.
  ///
  /// In en, this message translates to:
  /// **'Add sign-in method'**
  String get syncAddMethod;

  /// Sync page: notice after linking a provider.
  ///
  /// In en, this message translates to:
  /// **'{method} added'**
  String syncMethodAdded(String method);

  /// Sync page: confirm button removing a sign-in method.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get syncRemove;

  /// Sync page: dialog title before removing a sign-in method; also its button's label.
  ///
  /// In en, this message translates to:
  /// **'Remove {method}?'**
  String syncRemoveMethodTitle(String method);

  /// Sync page: dialog message before removing a sign-in method.
  ///
  /// In en, this message translates to:
  /// **'You won\'t be able to sign in with it any more.'**
  String get syncRemoveMethodBody;

  /// Sync page: notice when linking an identity of another account.
  ///
  /// In en, this message translates to:
  /// **'That sign-in is already used by another Memuki account.'**
  String get syncMethodTaken;

  /// Sync page: notice when removing the last method.
  ///
  /// In en, this message translates to:
  /// **'This is your only sign-in method. Add another one before removing it.'**
  String get syncMethodLast;

  /// Sync page: heading over the account's signed-in devices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get syncDevices;

  /// Sync page: the device in use, in the device list.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get syncThisDevice;

  /// Sync page: another app device, in the device list.
  ///
  /// In en, this message translates to:
  /// **'Memuki app'**
  String get syncDeviceApp;

  /// Sync page: a browser signed in to the account page, in the device list.
  ///
  /// In en, this message translates to:
  /// **'Browser'**
  String get syncDeviceWeb;

  /// Sync page: when a device last synced or signed in.
  ///
  /// In en, this message translates to:
  /// **'Last seen {date}'**
  String syncDeviceLastSeen(String date);

  /// Sync page: dialog title before signing another device out; also its button's label.
  ///
  /// In en, this message translates to:
  /// **'Sign out this device?'**
  String get syncRemoveDeviceTitle;

  /// Sync page: dialog message before signing another device out.
  ///
  /// In en, this message translates to:
  /// **'It stops syncing. Its data stays on it.'**
  String get syncRemoveDeviceBody;

  /// Sync page: dialog asking to sign in again before a sensitive change.
  ///
  /// In en, this message translates to:
  /// **'Confirm it\'s you'**
  String get syncConfirmTitle;

  /// Sync page: notice when confirming with another account.
  ///
  /// In en, this message translates to:
  /// **'That sign-in isn\'t one of this account\'s sign-in methods.'**
  String get syncNotYours;

  /// Sync page: row and confirm button deleting the sync account.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get syncDeleteAccount;

  /// Sync page: subtitle of the delete account row.
  ///
  /// In en, this message translates to:
  /// **'Removes your account and everything synced from the server'**
  String get syncDeleteAccountDetail;

  /// Sync page: dialog title before deleting the account.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get syncDeleteTitle;

  /// Sync page: dialog message before deleting the account.
  ///
  /// In en, this message translates to:
  /// **'Your account, its sign-in methods, and everything synced are removed from the server right away. Your data stays on this device and your other devices.'**
  String get syncDeleteBody;

  /// Sync page: notice after deleting the account.
  ///
  /// In en, this message translates to:
  /// **'Account deleted. Your data stays on this device.'**
  String get syncDeleted;

  /// Sync page: notice when an account action fails.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. Please try again.'**
  String get syncActionFailed;

  /// Sync page: detail under a provider in the add method and confirm dialogs.
  ///
  /// In en, this message translates to:
  /// **'Sign in with it in your browser'**
  String get syncInBrowser;

  /// Sync page: detail under a provider the account already has, in the add method dialog.
  ///
  /// In en, this message translates to:
  /// **'Already added'**
  String get syncAlreadyAdded;

  /// Sync page: the passkey sign-in method.
  ///
  /// In en, this message translates to:
  /// **'Passkey'**
  String get syncPasskey;

  /// Sync page: sign-in button for an existing account's passkey.
  ///
  /// In en, this message translates to:
  /// **'Continue with a passkey'**
  String get syncContinueWithPasskey;

  /// Sync page: sign-in button on Android and iOS that makes a new account with a new passkey.
  ///
  /// In en, this message translates to:
  /// **'Create an account with a passkey'**
  String get syncCreateWithPasskey;

  /// Sync page: confirm-it's-you option using one of the account's passkeys.
  ///
  /// In en, this message translates to:
  /// **'Use a passkey'**
  String get syncUsePasskey;

  /// Sync page: detail under Passkey in the add sign-in method dialog.
  ///
  /// In en, this message translates to:
  /// **'Create a new passkey in your browser'**
  String get syncAddPasskeyDetail;

  /// Sync page: heading of the section with the sync status.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncStatus;

  /// Sync page: button that syncs right away.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// Sync page: status while a sync runs.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncSyncing;

  /// Sync page and navigation: status while images, audio, and video are uploaded or downloaded, after the notes and reviews are synced.
  ///
  /// In en, this message translates to:
  /// **'Syncing media…'**
  String get syncSyncingMedia;

  /// Sync page: status before the first sync on this device.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get syncNotYet;

  /// Sync page: status after a sync worked.
  ///
  /// In en, this message translates to:
  /// **'Last synced at {time}'**
  String syncLastSynced(String time);

  /// Sync progress: asking the server what changed.
  ///
  /// In en, this message translates to:
  /// **'Checking for changes'**
  String get syncChecking;

  /// Sync progress: batches of changes downloaded out of the total.
  ///
  /// In en, this message translates to:
  /// **'Downloading {done} / {total}'**
  String syncDownloading(int done, int total);

  /// Sync progress: batches of changes uploaded out of the total.
  ///
  /// In en, this message translates to:
  /// **'Uploading {done} / {total}'**
  String syncUploading(int done, int total);

  /// Sync progress, under "Syncing media…": the number of deleted media files whose server copies are being removed.
  ///
  /// In en, this message translates to:
  /// **'Removing {count}'**
  String syncMediaRemoving(int count);

  /// Sync progress: working out when downloaded cards are due.
  ///
  /// In en, this message translates to:
  /// **'Updating schedules'**
  String get syncScheduling;

  /// Sync page: status after a sync failed; it is retried automatically.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sync. Memuki tries again shortly.'**
  String get syncFailed;

  /// Sync page: status after a sync failed because the server couldn't be reached; it is retried automatically.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the sync server. Memuki tries again shortly.'**
  String get syncFailedOffline;

  /// Sync page: status while sync waits for this device to be unlocked with the account's encryption key.
  ///
  /// In en, this message translates to:
  /// **'Unlock this device below to sync.'**
  String get syncFailedLocked;

  /// Sync page: status when the server no longer accepts this app's sync protocol version.
  ///
  /// In en, this message translates to:
  /// **'This version of Memuki can\'t sync with the server anymore.'**
  String get syncAppOutdated;

  /// Sync page: status when the sync server doesn't know this app's newer sync protocol version yet.
  ///
  /// In en, this message translates to:
  /// **'The server is older than this version of Memuki. Syncing resumes once it\'s updated.'**
  String get syncServerOutdated;

  /// Sync page: heading of the warning when the server no longer accepts this app's sync protocol version.
  ///
  /// In en, this message translates to:
  /// **'Update Memuki to keep syncing'**
  String get syncAppOutdatedTitle;

  /// Sync page: heading of the warning when the sync server doesn't know this app's newer sync protocol version yet.
  ///
  /// In en, this message translates to:
  /// **'The sync server needs an update'**
  String get syncServerOutdatedTitle;

  /// Sync page: button in the sync warning that loads the account and syncs again.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get syncRefresh;

  /// Navigation rail: warning in place of the sync status when the app's and the server's sync protocol versions don't match.
  ///
  /// In en, this message translates to:
  /// **'Sync unavailable'**
  String get syncCantSync;

  /// Navigation rail: second line of the Sync unavailable warning when the app is too old for the server.
  ///
  /// In en, this message translates to:
  /// **'Update Memuki'**
  String get syncAppOutdatedShort;

  /// Navigation rail: second line of the Sync unavailable warning when the server is too old for the app.
  ///
  /// In en, this message translates to:
  /// **'Server needs an update'**
  String get syncServerOutdatedShort;

  /// Sync page: warning when the device clock disagrees with the sync server's by an hour or more.
  ///
  /// In en, this message translates to:
  /// **'Your device\'s clock is off by about {count, plural, =1{1 hour} other{{count} hours}}'**
  String syncClockOffHours(int count);

  /// Sync page: warning when the device clock disagrees with the sync server's by under an hour.
  ///
  /// In en, this message translates to:
  /// **'Your device\'s clock is off by about {count, plural, =1{1 minute} other{{count} minutes}}'**
  String syncClockOffMinutes(int count);

  /// Sync page: explanation under the clock warning.
  ///
  /// In en, this message translates to:
  /// **'Sync corrects for it, but times Memuki shows may be off. Set the time in your system settings.'**
  String get syncClockOffDetail;

  /// Sync page: explanation under the clock warning when the difference looks like a wrong time zone (a whole number of hours or quarter hours).
  ///
  /// In en, this message translates to:
  /// **'Sync corrects for it, but times Memuki shows may be off. Check the time zone in your system settings.'**
  String get syncClockOffTimeZone;

  /// Navigation rail: warning in place of the sync button when the device clock disagrees with the sync server's, so the order of changes may be wrong.
  ///
  /// In en, this message translates to:
  /// **'Sync unreliable'**
  String get syncUnreliable;

  /// Navigation rail: second line of the Sync unreliable warning, an hour or more.
  ///
  /// In en, this message translates to:
  /// **'Clock is off by about {count, plural, =1{1 hour} other{{count} hours}}'**
  String syncClockOffShortHours(int count);

  /// Navigation rail: second line of the Sync unreliable warning, under an hour.
  ///
  /// In en, this message translates to:
  /// **'Clock is off by about {count, plural, =1{1 minute} other{{count} minutes}}'**
  String syncClockOffShortMinutes(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

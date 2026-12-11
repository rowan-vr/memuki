# Memuki — Architecture

This document describes Memuki's intended architecture. Items marked **Proposed** are the current direction but not final; items under [Open questions](#open-questions) are undecided.

## Overview

- One Flutter client (`apps/client/`) for all platforms.
- Local-first: the local database is the source of truth for the device. The sync server is optional.
- Domain and scheduling logic are plain Dart, independent of Flutter and of storage.
- Platform-specific integrations sit behind interfaces.

## Module boundaries

Code starts inside `apps/client/lib/` and is extracted into `packages/` only when a boundary has proven stable.

| Module | Responsibility | Depends on |
|---|---|---|
| domain | Entities, value types, invariants | — |
| scheduler | Scheduling algorithms and queue logic | domain |
| storage | Database, migrations, repositories, media store | domain |
| services | Use cases: study, mining, import, sync | domain, scheduler, storage |
| presentation | Widgets, routing, design system | services |

## Client application

- **Routing:** go_router. Routes are classes annotated with `@TypedGoRoute` and compiled by go_router_builder into `$appRoutes`, so paths and parameters are type-checked. Top-level destinations are branches of a `StatefulShellRoute`; each branch keeps its own navigation stack.
- **State and dependencies:** Riverpod. Services, repositories, and UI state are exposed as providers, and tests replace them with `ProviderScope` overrides. There is no separate service locator.
- **Layout:** Material 3 window size classes, with Memuki's own navigation components: compact (< 600 px) uses a bottom navigation bar, medium (600–839 px) a rail of icons with labels, and expanded (≥ 840 px) a sidebar with the app's name.
- **Theme:** Memuki's design tokens (colours, type scale, layout, radii, motion) are theme extensions, read through `context.colors`, `context.type`, and `context.layout`. The theme is built from the user's appearance: colour mode (light, dark, sepia, each with its own palette), accent colour, card style, and density. Appearance is a device preference, kept in the platform's preferences store rather than the database and read before the database opens, so a startup error also shows in the chosen appearance; it is not synced. Soft backgrounds and the text colours on coloured surfaces are derived from each colour so they meet WCAG AA contrast, which a test checks for every mode and accent. Material's `ThemeData` is mapped from the tokens and serves only as plumbing. Spacing follows a 4 px scale. Motion is short and calm, with a slight spring only on small details: pages slide and fade in, switching destinations fades the page in, selection highlights slide between items, a selected navigation icon gives a small bounce, and content fades up in a short stagger when it first appears. With the platform's reduced-motion setting, movement is left out or replaced by a fade. Debug builds add a Developer destination for development tools, left out of release builds; its component catalogue shows the tokens with every appearance setting and at large text scales.
- **Typography:** Noto Sans JP is bundled and used for body text, and backs every other face for glyphs it lacks, including Japanese in headings. Headings use Zen Maru Gothic, a rounded face. Noto Sans JP is a variable font; text theme weights set its `wght` axis.
- **Logging:** the `logging` package with named loggers (`memuki.<area>`). Records go to `dart:developer` and the console. Uncaught framework and asynchronous errors are logged at the top level.
- **Domain models:** immutable classes generated with `freezed`, in `lib/domain/`, with no dependency on storage or Flutter. Card types are prefixed `StudyCard` (`StudyCard`, `StudyCardTemplate`, `StudyCardId`, `StudyCardState`), so they do not clash with Flutter's `Card` widget. Entities validate their invariants on construction and in `copyWith`; invariants that span entities are enforced by repositories. Each entity has its own ID type (an extension type over the UUID string). Database rows are mapped to and from domain models in the storage module.
- **Generated code:** route, localization, and model code is generated and committed. CI regenerates it and fails if the result differs.

## Data model

```text
Collection
├── Deck
│   ├── Deck (nested)
│   └── StudyCard ──► SchedulingState (materialized)
│        └──► ReviewEvent (append-only)
├── NoteType
│   └── StudyCardTemplate
├── Note ──► NoteType
│   ├── generates StudyCards via StudyCardTemplates
│   └── NoteTag ──► Tag
├── Tag
│   └── Tag (nested)
└── MediaAsset
```

- A user can have several collections. Each collection contains decks.
- Decks can be nested. Each deck has an optional parent deck in the same collection.
- Note types belong to one collection. Using a note type in another collection copies it.
- A note belongs to one collection; its cards belong to decks in that collection.
- A card is identified by `(note ID, card template ID, cloze number)`; the cloze number is 0 for a card that is not a cloze. Template IDs are stable, so reordering or renaming templates does not change card identity. The card's ID is derived from the three (a UUIDv8 from SHA-256 of both IDs, followed by the cloze number as four big-endian bytes when it is not 0), so devices that create the same card independently produce the same ID, and cards made before cloze numbers keep theirs.
- Tags are entities in a collection with stable IDs and an optional parent tag. Names are unique among tags with the same parent, ignoring case, and may contain spaces. A note's tags are separate note–tag rows, so renaming a tag is a single change and tags added on different devices merge. Anki tags such as `a::b::c` import as a chain of nested tags.
- Fields carry metadata (role, type, validation) so specialized field types can be added without schema redesign.
- Source attribution (dictionary entry, import origin) is stored on notes.

## Identity and change tracking

Decided in Phase 1. See [ROADMAP.md](ROADMAP.md#phase-1--domain-models-and-persistence).

- **IDs:** client-generated UUIDv7.
- **Ordering:** hybrid logical clock (HLC) timestamps on every change, rather than wall-clock time. A timestamp is wall-clock milliseconds, a counter, and the device's random node ID, stored as fixed-width hex text (`<12 ms>-<4 counter>-<16 node>`) so text order is timestamp order. The device's node ID and latest timestamp are kept in a local `device` table, so the clock never goes backwards across restarts. Received timestamps are merged into the clock and stored too; one more than a minute ahead of the local wall clock moves the clock only a minute ahead, so a device with a wrong clock cannot drag the others along. Sync compares the device clock with the server's `Date` header, and when they are more than a minute apart, the clock adds the difference (stored in the `device` table) and the timestamps of changes still in the outbox move by the same amount. They keep their order and stay later than every timestamp that has left the device or come from another, so no device ends up holding a version older than one it was sent. Review times use the corrected clock too. The app warns that sync is unreliable while the clock is corrected.
- **Deletion:** tombstones; rows are not hard-deleted while sync may still reference them. Every synced row has an `hlc` (its last change) and a `deleted` flag. A delete tombstones only the row it targets; the rows below it keep their flag and timestamp. Views in `views.drift` decide what is visible: a row is visible while its own flag is clear and its parents are visible, and a note that has cards is visible while one of its cards is. Reads go through these views. Undoing a delete, including through sync, brings back everything below it, and a delete does not overwrite concurrent changes to the rows below. Removing tombstones for good is part of Phase 12; purging a row must also remove the rows it hides.
- **Merge granularity:** per-field last-writer-wins on notes, per-entity on other entities. Each note field value is its own row with its own timestamp, and an update only stamps the values that changed.
- **Outbox:** every local change is recorded for later sync. The outbox holds one entry per changed entity (table, key, timestamp); later changes to the same entity overwrite its entry. Sync reads the entity's current row, which may be a tombstone, when pushing.
- **Recording:** repositories stamp each write with one new timestamp and record every row carrying it in the outbox, in the same transaction. Triggers reject an update of a synced row that does not change its `hlc`, and any update of a review event, so no change escapes the outbox.
- **Conflicts:** last-writer-wins by timestamp everywhere, with no manual resolution: per note field value, per row elsewhere; review events and preset versions are only ever added. After applying pulled rows, sync repairs what concurrent changes can break, and pushes the repairs: decks or tags moved under each other form a cycle, broken by making the member whose row changed last a root; sibling tags with the same name (ignoring case) merge into the one with the oldest ID; fields or card templates of a note type with the same name are renamed "Name (2)" in ID order, and fields at the same position are renumbered; different media files with the same name are renamed "name-2.ext", and the field values last written by the device that added the file follow it; notes are given the cards their note type makes now. Every device that pulls the same rows makes the same repair, so devices agree whichever repairs first. Decks may share names, so same-named decks are kept.
- **Not synced:** scheduling state, which each device rebuilds from the synced review events, and the full-text search index, which each device builds from field values.

## Review history and scheduling

- Review events are immutable and append-only.
- Scheduling state is a materialized cache that can be rebuilt by replaying a card's review events through the scheduler.
- Undo appends a compensating event that refers to the event it cancels; it does not delete the original event. An event is in effect unless an undo in effect refers to it, so undoing an undo is a redo. Replay applies only the reviews, burns, and unburns in effect. Undo cancels the latest of these; redo cancels the latest undo while only undos and redos follow it.
- Deleting a card tombstones the card and keeps its events, so recreating the card (same derived ID) restores its history. Whether events are removed when tombstones are purged is open (Phase 12).
- Each event records the scheduler ID, scheduler version, and preset version used, the reviewing device's UTC offset, and the card's state before the event (new, learning, review, relearning, or burned). The state before is derivable by replay but recorded, so queues and statistics can tell new, learning, and review answers apart with plain queries. Replay applies each event with the scheduler version recorded on it, so every released scheduler version stays available, and computes study days in the recorded offset rather than the replaying device's time zone. Every device therefore rebuilds the same state from the same events.
- Replay uses the preset version recorded on each event, and the collection's current study day start. An event whose scheduler version or preset version is unknown (such as old test data) is replayed with the card's current preset and the latest version of its scheduler, and reported. A card whose history cannot be replayed at all keeps its stored state and is reported. Replay has no side effects such as leech tags.
- Applying new configuration to existing cards is an explicit reschedule operation, never a side effect of replay.

With this model, merging concurrent reviews from different devices reduces to merging event logs and replaying.

## Scheduling

- Schedulers implement a versioned interface in the `scheduler` module. More than one scheduler can exist; configuration presets select which one a deck uses.
- A scheduler is a pure function from a card's state, a grade, the review time, study days, and its configuration to the card's next state. It does not read the clock, the database, or the device's time zone. The scheduling engine handles everything independent of the algorithm: burning, manual burn and unburn, undo, replay, and choosing the scheduler version for each event.
- **Default:** deterministic learning steps for new cards and relearning steps after lapses, with an SM-2-style ease multiplier for review intervals of graduated cards. Good slowly raises ease back towards the starting ease, so repeated Hard and Again grades do not keep intervals short permanently. Default steps: learning 1m → 4h → 12h → 1d → 2d; relearning 10m → 1h → 12h → 2d. Review intervals are fuzzed deterministically, seeded by the card and its review count, so cards learned together spread out and replay stays exact. Each passing grade gives a longer interval than the one below it, also when a card graduates from relearning: Good beats the step Hard repeats, and Easy beats Good by the easy bonus or at least a day.
- **Burning:** independent of the review algorithm. When a grade produces a next interval at or above the preset's burn threshold, the card enters the Burned state with no due date and is excluded from normal queues. Burned cards have a separate review session; failing one returns it to relearning. Unburning returns a card to review with its interval and ease, due at the start of the current study day. Manual burn and unburn are recorded as events so replay and sync reproduce the state.
- **Leeches:** detected by the engine from the lapse count, at the preset's threshold (default 8) and every half of it after. Tagging the note is a side effect of recording a review, never of replay.
- **Recording a review:** the review service appends the event, saves the new scheduling state, and applies side effects such as the leech tag in one transaction.
- **Configuration:** decks select a shared preset; a deck without its own preset inherits its parent's, and a root deck without one uses the collection's default preset, which cannot be deleted. Decks whose preset is deleted inherit again. Presets set the scheduler and its settings, the burn threshold (default 1 year), the leech threshold (default 8), and daily limits (default 50 new cards and 500 reviews).
- **Preset versions:** a preset's settings are immutable versions with their own IDs; editing a preset adds a version and makes it current. Review events record the version ID, so concurrent edits on different devices cannot produce two different versions with the same identity, and replay always finds the settings an event used.
- **Study day:** starts at a per-collection hour (default 03:00 local time). Steps under 1d are exact durations; steps of 1d or more fall due at the start of a study day. Due times are computed in the UTC offset recorded on the review, and the queue computes today in the device's current offset. When the offset changes (travel, daylight saving), a learning card on a day step can fall due up to an hour after the day starts, and reviews recorded in the old offset can count towards a different study day for limits and sibling burying. Both settle by the next day; reviews are unaffected by the first, since every review due today is shown all day.
- **Nested decks:** studying a deck includes all decks below it. Each deck's daily limit caps the cards from it and the decks below it, and the studied deck's limit caps the combined total.
- **Study queue:** built from the cards' scheduling state when a card is needed, not stored. Due learning and relearning cards come first and are never limited; due reviews (most overdue first) and new cards follow, capped by the limits and ordered by the studied deck's preset: new cards mixed evenly among reviews, or either first, and introduced in creation order or a random order fixed for the study day. When nothing else is left, learning cards due within 20 minutes are shown early. What was studied today is counted from the events in effect in the current study day, so an undo gives a slot back: a review counts as a new card if its recorded state before is new, and against the review limit if it is review.
- **Suspending and burying:** card properties, synced like other card edits, not review events. A suspended card is left out of every queue; a buried card is left out until its `buried_until` time. A study session can skip cards for that session only, which is not stored. Sibling burying is not stored either: once a new or review card of a note has a review in effect today, the note's other new and review cards are left out of the day's queue, as the studied deck's preset sets. A review of a learning card buries them only for the session it happened in by default (the session passes its start time to the queue), or for the day, or not at all. Learning cards are never buried.
- **FSRS:** added in a later phase as an alternative review-phase algorithm; learning and relearning steps remain. Review events store grade, timestamps, due times, and response time from the start, so FSRS memory state can be computed from existing history when it is introduced.

## Card rendering

**Decided:** cards are rendered natively by Flutter from Memuki's own template model.

- Templates describe structure: which fields appear, in what order and position, with which semantic role (e.g. prompt, answer, reading, example, media).
- Styling comes from the design system and adapts to theme, platform, and text scale.
- Arbitrary HTML, CSS, and JavaScript are not supported.
- Cloze and typed-answer behavior are template features, not conventions in field text.
- Anki import converts templates and field HTML to this model and reports what could not be carried over.

### Content format

Field values and templates are stored as text in one format. Text is plain except for marks:

```
{key arg … name="value" | content}
```

The key names the kind of mark. Arguments follow, positional or named, quoted when they contain spaces. Content after `|` is optional and can contain further marks. `\` escapes `{`, `}`, `|`, and itself.

```
今日は{ruby てんき | 天気}が{em | いい}です。
{lang zh-Hans | {ruby "nǐ hǎo" | 你好}}
H{sub | 2}O
```

- **Marks are semantic.** They say what text is (a reading, emphasis, a language), never how it looks. There are no colour, size, or font marks; the design system styles each kind.
- **Kinds are a registry.** Each kind defines its arguments, how it renders, how it is added in the editor, how Anki HTML maps to it, and its plain-text fallback. New kinds (pitch accent, tone, formulas) are new entries, and language packs and plugins can add them. A kind the app does not know shows its content.
- **Reading:** reading never fails. A malformed part (an unclosed `{`, a stray `}`, an unterminated quote) is kept as literal text and reported with its position, so imported or hand-edited text loses nothing and the source view can point at the problem. A mark that is never closed keeps its opening as text and its content as read. Marks nest at most 64 deep; a deeper mark is kept whole as text. Reading takes linear time.
- **Comments:** `{# …}` is a comment. It runs to the matching `}`, so braces inside it must pair up or be escaped, and whitespace at its ends is dropped. Comments are kept in the source and read as nothing.
- **Whitespace:** whitespace right after `|` and right before `}` is not part of the content, so templates can be indented; `\ ` keeps a space there.
- **Writing:** the writer produces one canonical form: arguments quoted only when needed, and only `\`, `{`, and `}` escaped in text and comments. Reading what it writes gives back the same content. Keys and argument names are a letter followed by letters, digits, `_`, `-`, `.`, or `:`, so plugins can namespace their kinds (`jp:pitch`).
- **Kinds** declare their positional and named arguments, whether they take content, and whether they belong in fields, templates, or both; a check reports marks used against their kind, and marks of a kind it does not know, which still show their content. The built-in kinds are `ruby`, `em`, `sub`, `sup`, and `lang` for fields, and `front`, `back`, `field`, `type`, `if`, and `requires` for templates (`lang` in both). Fields also have kinds for dictionary content: `sense`, `tag`, `list` and `item`, `example` and `translation`, `forms` and `form`, `source`, and the media kinds `audio`, `image`, and `video`. The format lives in `domain/content`, free of Flutter, so import, search, and the editors share it.
- **Plain text** is the content with the marks dropped (`今日は天気がいいです`). Search, duplicate detection, sorting, and typed-answer comparison use it.
- **Language:** each field definition has a language, and a `lang` mark overrides it for a span. The language selects glyph forms for shared Han characters, text direction, and font fallback.
- **Editing:** fields are edited directly in their rendered form; selecting text offers the marks that apply. A toggle shows the source.
  - The editor is Flutter's own text field. Its text is the content's text, and marks are ranges over it that follow edits: text typed inside a mark joins it, as does text typed at its end, except after a ruby. Comments and marks without content are single characters shown as chips.
  - Marks are toggled on the selection from a toolbar, the selection menu, or shortcuts. Toggling a mark over part of a marked span takes it off that part only.
  - Ruby readings are painted above their base text, in extra line height. A reading wider than its base text spreads the base text with letter spacing, so the reading never covers its neighbours. While the cursor is in a mark with arguments, such as a ruby's reading or a language tag, they are edited in a popover under the mark.
  - Undo covers marks as well as text; typing up to a space is one step.
  - How the editor shows and applies each kind comes from one entry per key: its label, icon, shortcut, style, whether typing at its end joins it, an annotation painted above its text (a ruby's reading), and editors for its arguments in place of text fields. A kind without an entry is offered under its key and shown with a wavy underline. A kind that takes no content is put in at the cursor as a chip, and its arguments open beside it.
  - Editable text cannot raise or lower glyphs, so subscript and superscript are only smaller while editing, using the font's own forms where it has them.

### Dictionary content

Dictionary entries, from mining or from imported Anki notes, are kept as marks, so cards style them like any other content.

```
{source Jitendex.org date=2026-10-03}
{sense |
  {tag pos adv | adverb}{tag misc on-mim | mimetic}
  {list | {item | clearly}{item | plainly}}
  {example | {ruby かんぜん | 完全}に{em | はっきりと}。{translation | Completely clear.}}
}
{sense | {tag pos vs | suru} {list | {item | to be clear}}}
{forms | {form はっきり status=priority}}
{audio hakkiri.mp3}
```

- `sense` is one meaning; several senses in a field are numbered in small tinted discs when shown, so the numbers are not stored.
- `tag` keeps a label's category (`pos`, `misc`, `field`, `dialect`) and the dictionary's code; the category decides its tint.
- `list`, `item`, `sense`, `example`, `translation`, and `forms` are shown as blocks, on lines of their own; text around them goes on lines before and after.
- `forms` and `source` keep reference details a dictionary gives. They are shown on request only.
- `audio`, `image`, and `video` name a file of the collection's media by its name, as Anki does. Names are unique in a collection: a file added under a name another file has gets a number (`hakkiri-2.mp3`), and a deleted file keeps its name.
- A sound is a button that plays it; a picture or a video stands on a line of its own, no taller than a card can show, and a video has controls to play, pause, seek, and mute. A file the collection does not have, or that cannot be played or shown, is a small notice naming it instead.
- The field editor's toolbar holds the marks within text, such as `em`, `sub`, `sup`, `ruby`, and `lang`, and applies them to the text editor last focused. Its toolbox holds the blocks `sense`, `list`, and `example`. A block is dragged from the toolbox to a place between the parts of the content, or put in at the cursor, splitting the text there; a kind that cannot go where the cursor is goes into the innermost block around it that takes it, and is dimmed when none does.
- The field editor lays content out as text editors with the blocks between them, each edited in place by its block editor: a sense has its tags in a row, ending in a button to add one that stands in for them while there are none, and its glosses and examples under them, where its list of glosses cannot be removed; a list has an editor for each item and a button to add one, and Enter in an item starts the next; and an example has its sentence and its translation. Text inside a block is edited like the field's own text, with the same toolbar. A block kind without an editor, such as `forms`, is drawn as it renders and edited as source when pressed. Each block has a button to remove it, and the text on either side then joins. Undo covers the whole field.
- Block editors are registered by key, beside the registry of how marks within text are edited, so a new kind of block brings its own editor, its place in the toolbox, and the kinds it takes.

### Templates

A template is content in the same format, whose marks place fields:

```
{front |
  {field Word role=prompt}
}
{back |
  {field Reading role=reading}
  {field Meaning role=answer}
  {if Example | {field Example role=example}}
}
{requires Word}
```

- A template has exactly one `front` and one `back`. They and `requires` stand at the top level, outside any other mark, and nothing but whitespace and comments is left outside them; the check reports a side that is missing, repeated, or nested, and anything outside the sides.
- Fields are placed by role; the role decides their styling. Templates carry no styling of their own.
- A field placement can also say how the value is shown and what it shows. `display=badges` shows each `label: value` line of the value as a badge, such as word frequencies. Kinds marked as shown on request, `source` and `forms`, stay in field values but are left off cards unless the placement names them with `show`, such as `show="source forms"`. Displays are built in; templates have no scripts.
- `if` shows its content only when the field is not empty; `requires` lists the fields a note must fill for the template to generate a card.
- `type` asks for a field's value to be typed: `{type Meaning}`. While studying, it is a box on the front, and on the back what was typed is compared with the field's plain text, whitespace trimmed and collapsed, character by character, keeping as many characters right as can be in order. Right characters show in the colour of a good grade, wrong ones struck through, and missed ones underlined in the colour of again. The grade is still chosen by hand. In previews, the box is disabled and the back shows the answer.
- A field placed with `display=cloze` makes the template a cloze template. In field text, `{cloze 1 | text}` marks a deletion, with an optional `hint=`. The template makes a card for each number in its cloze fields; on a card's front its deletions are hidden behind "[…]", or the hint in brackets, and on the back they are highlighted. Deletions with other numbers, and all deletions in fields placed without `display=cloze`, show as their text. The field editor's Cloze button marks the selection with the number after the highest in the field; the number can be changed to hide several deletions on one card.
- **Rendering:** a template and a note's fields render to a card's front and back as content, free of Flutter. `if` is resolved, comments and `requires` are dropped, and each `field` takes the field's value as its content and keeps its role; an empty field is dropped. Whitespace in the template that holds a line break becomes one line break, and field values are kept as they are.
  - Content is shown read-only from one entry per mark key: a style for its text, or a span for marks that are more than styled text. A kind without an entry shows its content.
  - A ruby's reading is stacked over its base text as one group that sits on the line's baseline. A reading wider than its base text widens the group. Subscript and superscript are smaller and moved down or up, and the line keeps its height.
  - A card is drawn in its frame with the front, and after revealing, the back below a rule. The role decides each field's style: `prompt` large, `reading` smaller and muted, `answer` at title size, `example` muted. A field with any other role, or none, uses body text.
- Templates are edited visually by arranging lines on the front and back, with the same source toggle.
  - Each side is a list of lines, split at the line breaks in its source. A line holding only a field is a field placement, edited with a field picker and a role picker (prompt, reading, answer, example, or none; another role from source is kept). A line holding only a `type` is a typed answer, edited with a field picker. A line holding only an `if` is a condition, whose own lines show only when its field is filled; conditions do not nest. A line without template marks is text, edited with the field editor. Any other line, such as a field inside text, is kept and edited as source.
  - A field line reads as a sentence, "[field] as [role]", with the role tinted so roles are told apart at a glance; a typed answer "Type [field]"; a condition reads "If [field] is filled". The sentences are translated whole, so the pickers can stand where each language puts them.
  - Lines are reordered by dragging a handle, or from a menu on each line that also removes it. One "Add line" button offers the kinds of line, each with a short explanation.
  - `requires` is a checklist of the note type's fields. A field the template names but the note type lacks stays, marked as missing.
  - A template whose top level is not one front, one back, and optionally `requires`, with only whitespace and comments outside them, is edited as source until it is.
  - The editor writes one canonical form: one line per block, indented by depth, a condition with one line on one line, and comments outside the sides first.
- The format is stored on `StudyCardTemplate`; template IDs, and so card identity, do not depend on it.

### Note types

- A field has a name, an optional language (a BCP 47 tag), and checks:
  - **Required:** a value must show something; comments and whitespace do not count.
  - **Allowed marks:** the kinds its values may have, all by default. The field editor offers only those, and marks of other kinds already in a value are kept.
- One field per note type may be the duplicate check, the first by default. A duplicate warns and does not block.
- Templates name fields, while notes key values by field ID. Renaming a field rewrites the `field`, `if`, and `requires` marks that name it, in the same change. Removing one takes out its placements and the `if` marks on it, and drops it from `requires`; notes keep its values.
- Every field a template names exists on the note type. The editor enforces this when saving, and the constructor does not, since a merge from another device may briefly break it. A duplicate check that names a removed field reads as none.
- Note types are edited under Settings, in the active collection, which is made on first use. Changes are a draft until saved, and saving waits until every template has one front and one back and names only fields the note type has.
  - Fields are reordered by dragging. A name is applied when it is done, on Enter or when focus leaves, and reverts when it is empty or taken.
  - One card is edited at a time, picked from a row of buttons; a new card is picked when added. It is edited visually or as source, and previewed with each field showing its name.
- Built-in note types are offered ready-made, named in the app's language: Basic (Front and Back, one card), Basic + reverse (a card each way), Typed answer (Front, with Back typed in and compared), Cloze (Text, with a card per cloze number, and Extra shown on the back), and Vocabulary (Word, Reading, Meaning, and Example, with a Recognition card). Each has its first field required and as the duplicate check. A new collection starts with them, and "New note type" makes any of them again. Once made, a built-in is an ordinary note type.
- Schema version 9 added the field settings and template source. Templates from before it get a basic source: the first field as the prompt on the front, the rest on the back.

### Notes and their cards

- A note gets a card from a template when every field the template's `requires` names is filled and the card's front shows something. Without `requires`, only the front decides.
- Saving a note adds the cards it now makes and removes those it no longer makes, in one transaction. Saving a note type does the same for each of its notes, and removing a template hides its cards; the editor first says how many cards go.
  - New cards of an existing note go to the deck of its other cards.
  - A removed card keeps its review history. Card IDs derive from the note, template, and cloze number, so a card made again comes back with its history and schedule.
  - A note that would make no cards keeps the ones it has, since a note whose cards are all hidden is hidden. Creating a card shows a hidden note again; a deleted note gets none.
- Notes are added from Home, which also lists the notes changed most recently, by the HLC of the note or of any of its values. The note editor shows a field editor for each field, in the field's language and offering only its allowed marks, and a preview of each card the note makes; a cloze card is named by its template and number. Under the fields, the note's tags are chips with an input that suggests the collection's tags, matching each typed word along their paths. A typed path such as `verbs/godan`, `verbs > godan`, or `verbs::godan` makes the tags along it that do not exist. Tag changes are saved with the note, and a new note's tags stay for the next one after it is added.
  - A new note goes to the note type and deck picked, both remembered on the device. A collection without decks gets a "Default" deck on first use. After adding, the fields are cleared for the next note.
  - Saving waits until every required field is filled and the note makes a card. A duplicate, compared by the plain text of the duplicate-check field, and marks a field does not allow only warn.

### Collections and decks

- The app works on one collection at a time: the one picked on the device, kept in its preferences, or else the first by name. A collection is made, with the built-in note types, the first time one is needed. The Decks tab switches, makes, renames, and deletes collections; the last one cannot be deleted.
- Decks show as a tree, with subdecks that can be hidden. Each deck can get a subdeck, a new name, or a new parent, and deleting one first says how many cards and subdecks go with it.
- Each deck shows its new, learning, and review cards for today, counting its subdecks, from the same study queue a review session uses. The counts are worked out again when cards, scheduling states, or review events change.

### Studying

- Opening a deck studies it and the decks below it, on a screen of its own outside the navigation shell, so nothing but the card is on screen. The study queue picks each card, from a session that starts when the screen opens, so learning siblings are buried for that session.
- A card shows its front, then its back once revealed, and is graded Again, Hard, Good, or Easy. Each grade button shows when the card would next be due, previewed with the scheduler and settings that grading would use, without recording anything. The time from showing the card to grading it is recorded as the response time.
- Undo takes back this session's grades, latest first, by recording an undo event, and shows that card again.
- A card's sounds play as each side is shown: the front's when it appears, the back's when it is revealed, one after another; videos start muted. A preset setting turns this off. Playing a sound stops the one before, and the next card stops what is playing.
- Keys: by default, Space or Enter reveals, then grades Good; 1 to 4 grade; Z undoes; R plays the side's sounds again. Each action can have any number of keys, with Ctrl, Shift, Alt, or Meta held, chosen in the settings and kept per device. A key bound to one action is taken off any other. The hint under the buttons shows the first key of reveal, the grades, and undo. While the typed answer box has focus, keys type into it, and Enter reveals.
- When nothing is left, the screen says so. If a learning card falls due later today, it shows when, and the next card appears once it is due.

### Browsing

- The browser has two views: **Basic** and **Advanced**. Basic is the Browse destination in the navigation shell, and the navigation always opens it. Advanced opens from it over the whole window. They are one screen with one data layer, search, selection, filter state, and note editor; only the sidebar sections, toolbar controls, and the grid or table differ. Both show notes or cards: Basic from tabs at the start of its filter row, whose underline slides across before the rows change; Advanced from an accented switch.
  - **Basic notes** are about content: a grid of tiles where the notes area is at least 560 px wide (columns at least 300 px, at most four, so fewer beside the editor), and a list below that. Grid rows are built as they scroll in and are as tall as their fullest tile. Each note shows its sort field (large, up to three lines), the first non-empty field after it as a preview (line breaks folded, up to three lines), its note type, a label per card in template order (a cloze card with its number; past six, the first five and a count) tinted by the card's state, which its tooltip and screen reader label name (with the card's deck where the note's cards are in more than one), and the decks its cards are in (two by name, then a count). Labels wrap rather than being cut short. While the rows load, pulsing placeholder tiles (the shared `Skeleton` component) hold the grid's layout.
  - **Basic cards** are about progress, as tiles in the same grid, one across on a phone. Each shows its template label tinted by state, its note type, its question and answer as plain text rendered from its own template (the note's first field while the note loads, or where the front has no text), its state and when it comes back in everyday words (due in minutes, hours, or days, tomorrow, overdue, back after burying, left out of reviews, no more reviews, not studied yet), its lapses from its scheduling state, its deck, and from five reviews the share it was remembered in (graded above Again), counted from its review history with undos applied. A tile loads its note and history only once in view. Opening a card opens its note with that card previewed first.
  - Basic's navigation: no sidebar; the deck is a chip after the tabs. Tags are in one Filters control, beside a card state filter shared with Advanced, as the deck and tag are. The order (newest, oldest, A to Z; for cards also next review, most reviewed, most forgotten) is a muted control beside the count, only an icon on phones, where the title and switches sit above a full-width search. The order is kept per device.
  - **Advanced** is the rest of this section: notes or cards, all filters, columns, and card states.
  - The Basic/Advanced switch, in the accent, sits at the end of the search line, a menu where that line is narrow. Switching hands over the rows, the search, the deck, tag, and card state filters, the selection, and the note being edited, after asking about unsaved changes. The note type filter, columns, and sorting belong to Advanced: kept while Basic shows, and never applied to it.
- Advanced opens over the whole window, outside the navigation shell, as a workspace with no app bar: a compact back button (to Basic) and title head the sidebar, or the toolbar on windows without one. The toolbar's first line (search, up to 600 px, and the notes/cards switch at the end) lines up with the editor's header beside it; its second line has the filter chips, then the count of notes or cards and the columns menu. Its table lists the active collection's notes (sort field, note type, card count), or its cards (sort field, card, deck, due date or state, and optionally note type), newest note first, one line per row. Card states have a colour mark next to their name or date. Clicking a column header sorts by it, then the other way, then back to newest first; sorting runs on the loaded rows. Metadata columns (note type, cards, card, deck, due) are as wide as their content, within a range per column; text columns (the sort field and note type fields) share the rest in proportion to their content. A width set by dragging is kept when the window or editor changes the room; when columns no longer fit, the table scrolls sideways. They resize by dragging the boundary lines in the header, and a menu beside the count shows or hides them. Every other row is a shade apart. With a note type filter, its fields after the first are columns too; the first two are shown until changed. The sidebar resizes between 200 and 420 px. Widths, hidden columns, and sorting are kept per device.
- A search box matches the plain text of any field, ignoring case for ASCII. Filters narrow by deck, note type, and tag (each including those below it) and by card state (new, learning, review, burned, suspended, buried); a note matches a card filter when one of its cards does. The filters are chips above the table, which always show what is filtered. On expanded windows a sidebar with the deck tree, note types, tag tree, and card states sets them too; selecting an item again clears it, and trees collapse. Its sections collapse too, and stay collapsed on this device. A filter chip in use is tinted with the accent, and a Clear button resets the search and every filter.
- The search runs once typing pauses for 250 ms. When nothing matches, a button clears the search and filters; an empty collection offers to add a note.
- Rows select as in desktop lists: a click selects one, Ctrl-click (⌘ on macOS) adds or removes one, and Shift-click selects a range. Keys: ↑ and ↓ move the selection and Shift extends it, Ctrl+A selects every row, Enter opens the selected note on narrow windows, Ctrl+F (⌘F) goes to the search box, and Escape clears the search when it has focus and otherwise the selection. Selected rows are tinted with the accent and have an accent bar; rows are flush, so a range reads as one block.
- From 1200 px wide, a single selected note opens in the note editor beside the table, and switching to another note with unsaved changes asks first. With several selected, the selection panel takes the editor's place: what is selected and what it covers, and the actions on it in groups (study, organise, delete), with a line on what each study action does. The same actions open on a right-click, or with Shift+F10 or the menu key: suspend, bury until the next study day, burn, and their reverses; move to a deck; add or remove a tag; and delete notes, after asking. Each is labelled with what it changes, such as "Suspend 3 cards", and shows only while it would change something, so a mix of states offers both ways. Deleting, and burning several cards, asks first. Each reports what it did, with Undo except for deleting. In note rows, card actions apply to every card of the selected notes, and in card rows, note actions apply to the notes of the selected cards. On narrower windows a click opens the editor as its own page.
- With one card row selected, the actions include its review history: each review, burn, unburn, and reschedule, newest first, with the time as the reviewing device saw it, the card's state before, when it came due after, and the response time. Undone events are struck through; the undos are not listed.

### Statistics

- The Stats tab shows the active collection, or one deck and the decks below it, picked from a deck menu; a deck's menu opens it filtered to that deck. Only cards that are not deleted count, and the reviews of deleted cards are kept but left out.
- The screen is a dashboard up to 1280 px wide. Four tiles lead it: today's reviews and the time spent on them, the learning and review cards due before the next study day (suspended and buried ones left out), retention, and the current and longest streak. They sit four in a row from 760 px of content and two by two below that. From 1120 px the review chart and the cards sit side by side, three fifths to two fifths; below that, and on phones, everything is one column. While the statistics load, placeholders in the same shape pulse.
- Figures that follow the period picked carry a tag in the accent naming it, such as "Last 30 days": retention and the review chart. Everything else describes the collection now.
- Retention is the share of reviews of cards in the review state graded above Again, over the period picked: one month, three months, one year, or all time. The period also sets the review chart's range. A day with reviews of under a minute shows "< 1 min".
- The review chart stacks each bar by grade, Again at the bottom, with a legend and a tooltip giving the bar's total and each grade's count. A bar is a day up to three months, a week up to a year, and a month beyond. The value axis steps in round numbers, with about four dashed lines; date labels are spaced by the room, counting back from the latest bar. A period with no reviews says so.
- The cards section shows how many cards are new, learning (with relearning), review, burned, and suspended, as a donut in the browser's state colours beside a legend of counts and shares (below it on narrow panels). Hovering a slice or a legend row names that state in the middle; otherwise the middle shows the total.
- The daily activity calendar shows up to the past year in weeks from Monday, as many recent weeks as fit cells of at least 10 px, so a phone shows fewer months. Each day is shaded in one of four steps of the accent by its share of the busiest day shown. Month names head the weeks they start in, Monday, Wednesday, and Friday label their rows, and a day's tooltip gives its date, reviews, and time spent.
- Charts animate between values, and not at all when the platform asks for reduced motion.
- A streak is the run of study days with reviews up to today; while today has none yet, it runs through yesterday.
- Reviews belong to the study day of the collection's day start, in the UTC offset recorded on each review. The counts are made in SQL and are worked out again when reviews, scheduling states, or cards change. A review is left out when an undo in effect names it; since undo chains go no deeper than a redo of an undo, two levels settle every review.

## Storage

- **Library:** Drift on all platforms, for typed queries and migrations. The schema and queries are shared between native and web.
- **Native:** SQLite.
- **Web:** SQLite compiled to WASM, stored in the Origin Private File System (OPFS). Chromium-based browsers only provide OPFS to Drift when the page is cross-origin isolated, so the web app is served with COOP/COEP headers. Without OPFS, Drift falls back to IndexedDB, which keeps the whole database in memory; the app warns when it runs on the fallback.
- **Persistence:** the web app requests persistent storage so the browser does not evict data under storage pressure.
- **SQLite version:** native and WASM builds use the same SQLite version.
- **Schema:** IDs are stored as 16-byte blobs, times as UTC milliseconds, and enums by name. Rows that belong to a collection carry its ID, and references between them are composite foreign keys on `(collection_id, id)`, so a reference into another collection is rejected on every write path (repositories, import, sync). Deck and tag parent references are deferred to commit. `collection_id` cannot change after creation; moving to another collection is a copy.
- **Repositories:** one per aggregate (collections and decks, tags, note types, notes, cards, review history). They map rows to domain models and enforce invariants that span entities: parent changes cannot create cycles, tag names are unique among siblings ignoring case, and a note's fields and cards match its note type. Each write runs in a transaction; callers group several writes by wrapping them in one. Hierarchy walks use recursive queries with `UNION` and a depth limit of 64, so a cycle in corrupt data is logged instead of hanging the app.
- **Migrations:** the schema is versioned, with a snapshot of each version and generated migration tests. An upgrade runs in one transaction and is rejected if it leaves foreign key violations; native builds copy the database before upgrading. A database from a newer schema version is not opened.
- Measurements and limits are in the [browser storage spike](spikes/browser-storage.md).
- **Media:** stored outside the main database, content-addressed by SHA-256 hash, so sync can verify integrity. Each collection has its own folder (`media/<collection ID>/<hash>`), so identical media is stored once per collection and a collection's media can be synced, shared, or exported on its own. A file is written to a temporary file while it is hashed, flushed, and renamed into place before its `media_assets` row is written, so a row never points to a missing or partial file. Deleting media tombstones the row and keeps the file until tombstones are purged; cleaning up media no note uses (Settings → Storage) also removes the files. The MIME type is detected from the file's first bytes and name, falling back to the type the caller gives. Containers such as WebM and MP4 hold sound or video, which their first bytes do not tell apart, so where both say sound or video the name decides. Adding a file again corrects its type when it is detected differently. Storage goes through a `MediaStore` interface; native builds use the file system, and the web store is part of Milestone C.
- **Search index:** `note_search` is an FTS5 table with the trigram tokenizer holding the plain text of each field value, its rowid that of the `note_fields` row. It is derived and local: never synced, written with the value, and rebuilt by an upgrade that rebuilds `note_fields`. Tombstoned values keep their rows, and search skips them through `note_fields`. Searches use `LIKE`, which the trigram index serves for three or more characters and scans for shorter ones, so one- and two-character Japanese words are found; a pattern with an `ESCAPE` clause is not served by the index, so it is added only when the text has wildcard characters.
- **Dictionaries:** each installed package is stored and indexed separately from the user's collections, and can be removed without touching study data. **Proposed:** packages ship as prebuilt SQLite databases, so installing one is a file copy rather than a row-by-row import.

## Dictionaries and mining

- `KnowledgeProvider` interface returns normalized entries: headwords, readings, definitions, forms, grammar, examples, frequency, and source/licence metadata.
- Multiple providers can answer one lookup; results keep provider attribution and priority.
- Language-specific processing (e.g. Japanese deinflection) lives in providers or language modules, not in the SRS core.
- Mining pipeline: input → lookup → enrichment → field mapping → duplicate check → preview → note creation. Later capture sources (OCR, documents, subtitles) feed the same pipeline.

## Synchronization

**Decided:** the server relays changes; clients merge.

- The server stores and serves change batches without interpreting their contents. All merge and conflict logic runs in the client, deterministically, using the identity and review-log model above.
- Collections are the unit of sync. Access control is per collection.
- Decks are the unit of sharing. Publishing a deck copies it, with the note types and media it uses, into a published collection. Subscribers hold a personal copy anywhere in their own collections, so their scheduling state and review history stay in their own collection. Author updates are applied to the copy by matching identifiers, only when the subscriber accepts them.
- Clients push and pull change batches incrementally using per-collection cursors.
- Operations are idempotent; retries never create duplicates.
- **Batches:** a batch's data is a `SyncBatch` (`contracts/sync/.../rows.proto`) of generic rows: table, key, `hlc`, `deleted`, and the other columns by name. Clients ignore tables and columns they don't know. The client seals it with the collection key (XChaCha20-Poly1305, bound to the collection and batch IDs).
- **Client engine** (`lib/sync/sync_engine.dart`, `lib/storage/sync/sync_store.dart`): for each collection it pulls, then pushes. Pulling applies each batch in one transaction, table by table with parents first, and a row replaces the local one only when its `hlc` is newer; review events and preset versions are inserted when missing. A local change that lost is dropped from the outbox. Applied rows bypass the outbox, update the search index, and clear the scheduling state of changed cards, which is rebuilt after the pull. Pushing reads the outbox's current rows into batches under the server's 1 MiB limit; the batch being pushed is kept until the server confirms it, so a retry reuses its ID. The local `sync_state` table holds each collection's last applied sequence number and that pending batch.
- **When it syncs:** on start, 30 seconds after the last local change, within a minute of another device's push (a light check of the collections' sequence numbers), every 5 minutes, and on request. Failures retry after 5 seconds, doubling up to 5 minutes. A new device whose account already has data drops its own starting collection if it has no notes.
- Clients periodically upload compacted collection snapshots so new devices can bootstrap without replaying full history.
- **Media** is transferred separately and resumably, after the data. The server keeps each file as chunk files under its media directory, with rows in `media_objects` and `media_chunks` that are deleted with their collection; files of deleted collections and accounts are removed after, and swept at startup. A file's name on the server is `HMAC-SHA256(collection key, "memuki media id " + hash)`, so the server can't tell which known file it is, and its contents are sealed in chunks of just under 1 MiB, bound to the collection, object, chunk index, and whether it is the last. After each sync a client compares the server's list with its `media_assets` rows: it uploads what the server lacks (skipping the chunks an interrupted upload stored), downloads what it lacks (checking the hash before the file goes into place), and deletes the server's copy of deleted media and of media no visible note or template uses, such as a deleted deck's. Every device works this out from the same synced data; a device keeps such files until Settings → Storage cleans them up, and uploads them again if a note uses them again. Media counts toward the storage quota.
- **Collections deleted from the server** stop syncing on every device: the one that deleted it, and the others when they find it gone. Each device keeps its copy and records the collection in its preferences (`sync.unsynced`); syncing it again uploads it in full or merges it with a copy another device synced again.
- Dictionary content is not synced; package references and preferences are.
- Because the server does not need to read content, collections are end-to-end encrypted and the server can be self-hosted.
- Institutional features (Milestone H) are built as separate tools that act as clients, writing into shared collections. The server stays content-agnostic.
- Server: Go with PostgreSQL. Messages in `contracts/sync` are defined in Protobuf, so the Go server and the Dart client are generated from one schema; `buf breaking` in CI keeps each protocol version's wire format compatible.

### Accounts and encryption

- **Accounts:** an account is a random user ID with one or more sign-in methods: passkeys, Sign in with Apple, Google, Microsoft, and generic OIDC. Each method is switched on per server. The server stores only what sign-in needs: the issuer and subject ID for OAuth and OIDC, the credential ID and public key for a passkey. Email addresses and names sent by providers are not stored, so an account can exist without an email.
- **Linking:** a signed-in user adds or removes sign-in methods; at least one remains. A method already linked to another account cannot be linked; merging accounts is left for later, since it means moving encrypted collections between them.
- **Devices:** each device signs in once and holds its own refresh token, which can be revoked on its own. Device names are encrypted by the client. Security notices, such as a device being added, are shown in the app on the other devices.
- **Encryption:** every collection is end-to-end encrypted by default with a collection key. Collection keys are wrapped by the account's data key, which never reaches the server unwrapped.
- **Key slots:** the server stores the data key wrapped once per slot, and a new device unlocks through any of them:
  - a passkey, through its WebAuthn PRF secret;
  - Google Drive's app data folder or OneDrive's app folder, after signing in with that provider;
  - another signed-in device, which approves the new one by QR code or a short code and passes the key over;
  - a recovery key of 24 words, made for every account when it is created. Its words are derived into a wrapping key with Argon2id, and only the wrapped key is uploaded. The device keeps the words in the OS keychain, shows them again after the system unlock, and can replace them.
- Sign in with Apple and generic OIDC have no slot of their own. The app shows a warning when an account has only one way to unlock, and the recovery key is offered only then. On Apple devices, a passkey synced by iCloud Keychain unlocks every device of the account.
- **Passkeys on Linux:** Flutter has no system passkey API on Linux, so the app opens a WebAuthn page served by the sync server in the system browser and receives the result through a loopback redirect, as with OAuth. Native passkeys on iOS work only for domains listed in the app's associated domains, so self-hosted servers use the same browser flow on iOS; on Android a self-hosted server serves its own `assetlinks.json`.
- **Management:** Settings in the app manage sign-in methods, devices, key slots, the recovery key, and account deletion. A small web page served by the sync server at `sync.memuki.app/account` (server-rendered, with script only for WebAuthn) manages sign-in methods and devices and deletes the account; it holds no keys, so it shows devices by date rather than name and points to the app for export.
- **Deletion** is immediate: the account, sign-in methods, change batches, snapshots, media, and wrapped keys are removed from the server. Devices keep their local data and stop syncing. Leftover slots in Google Drive or OneDrive open nothing once the encrypted data is gone; the app removes them when it next signs in to that provider. Server backups keep the encrypted data until they expire.

## Domains

- **memuki.org:** the project: open-source information and documentation.
- **memuki.net:** the community network and the front door: downloads, store links, the share place, and links to shared decks, which open the app where it is installed. The app ID `net.memuki.memuki` is verified on this domain.
- **memuki.app:** the application: the web client at the root, the sync API and account page at `sync.memuki.app`, and later the classroom at `classroom.memuki.app`.
- **Passkeys** use the relying party ID `memuki.app`, so one passkey works in the native apps, the web client, and the WebAuthn page on `sync.memuki.app`. It cannot change once passkeys are registered.
- Every page under `memuki.app` can request a passkey assertion, including its PRF secret, so no code or markup from users runs in that origin or its subdomains. Showing user data is fine; running it is not:
  - Card content is rendered natively from Memuki templates (D2), never as HTML.
  - User media is decoded in the app. It is not served from the origin or opened as a document, and `blob:` URLs are used only as media sources with an explicit type.
  - No frames embed user-supplied URLs.
  - No third-party scripts run. The content security policy allows only the app's own scripts and WebAssembly, with no inline script and no plugins.
  - No wildcard DNS records; a record is removed together with the service it points to.
- Content users share with each other, such as the share place and its previews, lives on `memuki.net`.

## Localization

- Strings are externalized with Flutter's `gen-l10n` from Phase 0.
- No user-facing string literals in widgets.
- Locale-aware formatting for dates, numbers, and plurals.

## Extensibility

Three tiers, introduced in Milestone G:

1. **Data packages:** dictionaries, datasets, template sets, language packs.
2. **Declarative extensions:** mining profiles, field mappings, processing rules.
3. **Executable plugins:** sandboxed (WASM or equivalent), permission-scoped. Availability depends on platform rules, notably iOS.

Internal interfaces (providers, capture sources, mining processors) are designed with these tiers in mind but are not public until Milestone G.

## Licensing

- **Code:** AGPL-3.0-or-later for the client, sync server, and all other code in this repository. Every file carries SPDX copyright and licence information in `REUSE.toml`.
- **Contributions:** contributors sign a contributor licence agreement (CLA). This keeps the ability to dual-license commercially and to distribute through app stores whose terms conflict with the AGPL.
- **Dictionary data:** not covered by the code licence. Each dictionary package keeps its upstream licence (e.g. CC BY-SA for JMdict, KANJIDIC2, Jitendex, KanjiVG, Kaikki/Wiktionary) and ships its own licence and attribution metadata. Source-specific conditions, such as the EDRDG licence terms, are reviewed before a package is redistributed.
- **Third-party components:** dependencies, native libraries, codecs, fonts, and other assets keep their upstream licences. Each must be compatible with AGPL-3.0-or-later and, for app store builds, with app store terms; the CLA does not cover them. The policy and its automated checks are described in [COMPLIANCE.md](COMPLIANCE.md). Bundled fonts (Noto Sans JP, Zen Maru Gothic) are under the SIL Open Font License 1.1.
- **No reused Anki or Yomitan code.** Anki import is implemented from the file format; Japanese deinflection is implemented in Memuki.
- **Name:** "Memuki" is governed by the [trademark policy](TRADEMARK.md), independent of the code licence. The name is not registered yet.

## Repository structure

Intended layout; directories are created only when needed.

```text
memuki/
├── apps/
│   ├── client/              # Flutter application
│   ├── browser-extension/   # Milestone G
│   └── teacher-dashboard/   # Milestone H
├── packages/                # Extracted Dart packages (domain, scheduler, mining, design_system)
├── services/
│   └── sync-server/         # Milestone B
├── contracts/
│   └── sync/                # Sync protocol definitions
├── dictionaries/            # Dictionary package builders; built packages carry upstream data licences
├── infrastructure/
├── docs/
└── .github/workflows/
```

## Decision log

| # | Decision | Status | Phase |
|---|---|---|---|
| D1 | Single Flutter client for all platforms | Decided | 0 |
| D2 | Native card rendering from Memuki templates; no user HTML/CSS/JS | Decided | 3 |
| D3 | Multiple collections per user, each containing decks | Decided | 1 |
| D4 | Anki is a one-way import source; imports can be repeated, with no two-way exchange | Decided | 5 |
| D5 | UI localization infrastructure from Phase 0 | Decided | 0 |
| D6 | Client-generated UUIDv7 IDs, HLC timestamps, tombstones | Decided | 1 |
| D7 | Append-only review log with rebuildable scheduling state | Decided | 1–2 |
| D8 | Content-addressed media storage | Decided | 1 |
| D9 | SQLite via Drift on native and web | Decided | 1 |
| D10 | Sync server relays change batches; clients perform all merging | Decided | 6 |
| D11 | Collections are the unit of sync and access control | Decided | 6 |
| D12 | AGPL-3.0-or-later for all code, with a contributor licence agreement | Decided | 0 |
| D13 | Dictionary data licensed separately under upstream licences | Decided | 0 |
| D14 | Trademark policy for the Memuki name | Decided | 0 |
| D15 | Default scheduler: deterministic learning/relearning steps; SM-2-style review intervals | Decided | 2 |
| D16 | Pluggable, versioned scheduler interface; scheduler recorded on every review event | Decided | 2 |
| D17 | FSRS deferred to a later phase | Decided | — |
| D18 | Burned card state with configurable interval threshold, independent of review algorithm | Decided | 2 |
| D19 | Routing with go_router; typed routes generated by go_router_builder | Decided | 0 |
| D20 | Riverpod for state management and dependency injection | Decided | 0 |
| D21 | Bundled Noto Sans JP (variable font) as the app typeface | Decided | 0 |
| D22 | Generated code (routes, localizations) is committed; CI fails if it is stale | Decided | 0 |
| D23 | Note types belong to one collection; reuse across collections by copying | Decided | 1 |
| D24 | Nested decks via an optional parent deck in the same collection | Decided | 1 |
| D25 | Web app served with COOP/COEP headers so browser storage uses OPFS | Decided | 11 |
| D26 | Immutable domain models generated with `freezed`; storage rows are separate and mapped | Decided | 1 |
| D27 | Tags are collection-scoped entities with optional parents; note membership is a separate synced relation | Decided | 1 |
| D28 | Cross-collection references rejected by composite foreign keys; `collection_id` is immutable | Decided | 1 |
| D29 | Parent cycles from concurrent moves are broken after a pull by detaching the node whose row has the highest HLC | Decided | 7 |
| D30 | Deleting a deck hides its subdecks and cards, and notes left without visible cards; deleting a tag hides its subtree and removes it from notes | Decided | 1 |
| D31 | Outbox lists changed entities, coalesced per entity; sync reads current rows (including tombstones) at push time | Decided | 1 |
| D32 | HLC timestamps stored as fixed-width hex text; stamped and recorded by repositories | Decided | 1 |
| D33 | Scheduling state is not synced; each device rebuilds it from synced review events | Decided | 1 |
| D34 | A delete tombstones only its target; rows below it are hidden by views over their parents' tombstones | Decided | 1 |
| D35 | Media files in a folder per collection, named by hash, written before their row | Decided | 1 |
| D36 | Scheduler presets assigned per deck and inherited by subdecks without their own | Decided | 2 |
| D37 | Study day starts at a per-collection hour (default 03:00); steps of 1d or more fall due at its start | Decided | 2 |
| D38 | Studying a deck includes its subdecks; the studied deck's daily limit caps the subdecks' combined total | Decided | 2 |
| D39 | Review events record the device's UTC offset; replay uses it and the recorded scheduler version, keeping old versions available | Decided | 2 |
| D40 | Preset settings are immutable versions identified by UUID; review events record the version ID; each collection has an undeletable default preset | Decided | 2 |
| D41 | Study queues are computed from scheduling state and today's history in effect; learning cards first, then reviews and new cards ordered per preset | Decided | 2 |
| D42 | Suspending and burying are synced card properties; sibling burying is computed from today's events in effect | Decided | 2 |
| D43 | Field values and templates share one text format of semantic marks, `{key args \| content}`, with a registry of mark kinds | Decided | 3 |
| D44 | Fields are edited directly in their rendered form; the source is available behind a toggle | Decided | 3 |
| D45 | Each field definition has a language, overridable per span, which selects glyph forms, text direction, and font fallback | Decided | 3 |
| D46 | Reading content never fails: malformed parts are kept as literal text and reported; whitespace at the ends of a mark's content is not part of it | Decided | 3 |
| D47 | Content has comments, written `{# …}` | Decided | 3 |
| D48 | A template has one `front` and one `back` at its top level, with nothing but whitespace and comments outside them | Decided | 3 |
| D49 | Fields are edited with Flutter's own text field and marks as ranges over its text, not with an editor package | Decided | 3 |
| D50 | Search matches field plain text through a local FTS5 trigram index that is derived from field values and never synced | Decided | 4 |
| D51 | The browser has a Basic view (default; notes by content, cards by progress) and an Advanced view (notes or cards, all filters and columns), sharing one implementation | Decided | 4 |
| D52 | Sounds play through audioplayers and videos through video_player, using each platform's own player; Linux and Windows play video through media_kit (libmpv), so no player library is bundled on mobile or web | Decided | 4 |
| D53 | Decks are the unit of sharing: published through a published collection, held by subscribers as a personal copy placed anywhere and updated by matching identifiers when the subscriber accepts an update | Decided | 13 |
| D54 | Sync server written in Go | Decided | 6 |
| D55 | Collections are end-to-end encrypted by default; the data key is wrapped per key slot (passkey PRF, Google Drive or OneDrive app folder, device approval, recovery key) | Decided | 6 |
| D56 | Sync protocol messages in `contracts/sync` are defined in Protobuf | Decided | 6 |
| D57 | Sign-in with passkeys, Sign in with Apple, Google, Microsoft, and generic OIDC, several per account; the server stores no email or name | Decided | 6 |
| D58 | Account deletion is immediate, from the app or the account web page | Decided | 6 |
| D59 | Domains by role: memuki.org for the project, memuki.net for the community and downloads, memuki.app for the application and sync | Decided | 6 |
| D60 | Passkey relying party ID `memuki.app`; no user code or markup runs in its origin or subdomains | Decided | 6 |
| D61 | Conflicts resolve by last-writer-wins with no manual resolution; after a pull, sync repairs cycles, same-named tags, fields, templates and media, and missing cards, the same way on every device | Decided | 7 |
| D62 | A device clock more than a minute off the sync server's is corrected with the difference, and unpushed timestamps move with it | Decided | 7 |

## Open questions

- **Plugin licensing.** Whether plugins built against the Milestone G SDK must be AGPL-3.0, or whether the SDK carries a licence exception or permissive licence.
- **FSRS.** Roadmap placement, implementation (e.g. `dart-fsrs` or a custom port), and where parameter optimization runs, including on web.
- **Known-word layer.** Tracking knowledge per word (dictionary entry or lexeme) on top of notes and cards, by linking notes to dictionary entries through their source attribution and deriving word status from card states. It would support duplicate detection and showing known words while mining (Phase 16). Notes and cards remain the unit of content and scheduling.
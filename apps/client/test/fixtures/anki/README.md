# Anki import fixtures

Small Anki packages for import tests (#60, used by #80–#83). All content and
media were made for these fixtures.

| File | Format | Made by |
|---|---|---|
| `anki-export.apkg` | Modern (`collection.anki21b`, zstd) | `uv run build_anki_exports.py` (Anki's own library) |
| `anki-export-legacy.apkg` | Legacy (`collection.anki21`) | Same collection, "Support older Anki versions" ticked |
| `anki-export.colpkg` | Modern, whole collection | Same collection, exported as a collection package |
| `generated-legacy.apkg` | Legacy (`collection.anki2`) | `uv run generate.py` (genanki) |

`media/` holds the two media files used by every package: `memuki-dot.png`
(32×32 blue square) and `memuki-tone.mp3` (0.5 s, 440 Hz).

## `anki-export.apkg`, `anki-export-legacy.apkg` and `anki-export.colpkg`

Built by `uv run build_anki_exports.py` with the `anki` Python package
26.9.4 (the library behind Anki desktop 26.09.4). Ids and review times come
from the clock, so every run differs; commit a rebuild only on purpose.

In the modern files, `media` and each numbered media entry are
zstd-compressed; in the legacy file they are plain.

### Expected contents

- Decks: `Memuki Fixture`, `Memuki Fixture::Japanese`.
- Note types used: Basic, Basic (and reversed card), Basic (optional reversed
  card), Cloze, Memuki Japanese, Memuki Yomitan.
- 10 notes, 13 cards, 2 media files.

| # | Note type | Deck | Fields | Tags | Card states |
|---|---|---|---|---|---|
| 1 | Basic | Memuki Fixture | `capital of France` / `Paris` | `geo` | review |
| 2 | Basic (and reversed card) | Memuki Fixture | `hello` / `hola` | `es` | card 1 learning, card 2 new |
| 3 | Cloze | Memuki Fixture | `{{c1::Ottawa}} is the capital of {{c2::Canada}}` / _empty_ | `geo` | c1 suspended, c2 new |
| 4 | Memuki Japanese | ::Japanese | `食べる` / `食[た]べる` / `to eat` / `[sound:memuki-tone.mp3]` | `jp::vocab` | relearning |
| 5 | Memuki Japanese | ::Japanese | `日本語` / `日本語[にほんご]` / `Japanese <img src="memuki-dot.png">` / _empty_ | `jp::vocab` | buried |
| 6 | Basic | Memuki Fixture | `<img src="memuki-dot.png">` / `blue` | `marked` | new, red flag |
| 7 | Basic (optional reversed card) | Memuki Fixture | `cat` / `gato` / `y` | `es` | 2 cards, new |
| 8 | Basic (optional reversed card) | Memuki Fixture | `dog` / `perro` / _empty_ | `es` | 1 card (no reverse), new |
| 9 | Memuki Yomitan | ::Japanese | `茶色い` / `ちゃいろい` / glossary HTML / `茶色い犬` / _empty_ / `[sound:memuki-tone.mp3]` / pitch HTML / frequency HTML / `<a href=""></a>` | `jp::vocab yomitan` | new |
| 10 | Memuki Yomitan | ::Japanese | `犬` / `いぬ` / glossary HTML / rest _empty_ | `jp::vocab yomitan` | new |

Memuki Yomitan has the field layout of a Yomitan export (`Expression`,
`Reading`, `Meaning`, `Sentence`, `SentenceMeaning`, `Audio`, `Pitch`,
`Frequencies`, `Source`) and the same HTML shapes: structured-content
glossary with `data-sc-*` attributes, `<ruby>`, an attribution link and an
inline `<style>` block. All text and dictionary names are made up.

Review log: 5 entries (Easy on note 1; Good on note 2 card 1; Easy, a
manual due-date change, and Again on note 4).

## `generated-legacy.apkg`

Regenerate with `uv run generate.py`. Ids and GUIDs are fixed, but the
zip changes on every run (genanki stamps times), so commit only on purpose.
No scheduling: every card is new.

- Decks: `Default` (empty, always present), `Generated`, `Generated::Edge cases`.
- Note types: Basic, Basic (and reversed card), Cloze, Memuki Japanese (generated).
- 8 notes, 10 cards, 2 media files.
- Edge cases: cloze with two numbers and a hint, furigana with spaces,
  HTML and entities, literal `{{braces}}` and `\[latex\]`, emoji and RTL
  text, an empty back field, an empty Audio field, and tags `UPPER`,
  `with-dash`, `a::b::c`.

## Large private collection

A real collection is too big and too personal to commit. Import tests that
need one read its path from `MEMUKI_ANKI_COLLECTION` and skip when it is unset.

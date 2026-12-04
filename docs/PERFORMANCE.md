# Memuki — Performance

How Memuki's performance is measured, and the baselines that the [performance budgets](ROADMAP.md#performance-budgets) are set from. Commands run from `apps/client/`.

## Reference collection

`tool/memuki.dart generate --tier` writes the reference collection decided in [Phase 4](ROADMAP.md#decisions-4):

| | Heavy | Stress |
|---|---|---|
| Notes | 30,000 | 150,000 |
| Cards | about 40,000 | about 200,000 |
| Review events | about 1,000,000 | about 5,000,000 |
| Review cards due today | about 300 | about 1,500 |

- Note types: Vocabulary 60%, Basic 20%, Basic + Reverse 10%, Cloze 10% (2–5 cloze numbers).
- Cards: 15% new, 5% learning or relearning, 70% review, 5% suspended, 5% burned. Learning cards are all due today, on top of the review cards; a tenth of them were studied today, the rest one to fourteen days ago.
- 20 decks nested three levels, 50 tags, 2% of notes deleted with their review history kept, audio on 30% of Vocabulary notes.
- Histories come from the real scheduler. A review card whose interval would reach the burn threshold lapses instead while its history is shorter than planned, and otherwise ends as a mature card, so intervals range from days to most of a year.
- Apart from those learning cards and review cards with intervals under two days, everything was last studied a day or more ago, so today's history is the size of a real day's (a few thousand events).
- Audio placeholders are a quarter second of silent MP3.
- Everything is placed relative to the day it is generated, so generate on the day you measure. The same seed and day give the same collection.

The database is not committed. Generate it into its own folder; its media go next to it:

```sh
fvm dart run tool/memuki.dart --db /tmp/memuki-perf/heavy.sqlite generate --tier heavy --seed 1
```

## Running the measurements

`integration_test/perf_test.dart` runs the app in profile mode against the generated database:

```sh
fvm flutter drive --profile -d linux \
  --driver test_driver/integration_test.dart \
  --target integration_test/perf_test.dart \
  --dart-define=MEMUKI_DB=/tmp/memuki-perf/heavy.sqlite
```

The results are printed on a `PERF` line and written to `build/integration_response_data.json`. A run answers 50 cards, so measure a fresh copy of the generated database each time.

| Metric | What is timed |
|---|---|
| `coldStartMs` | Opening the database and media store as `main()` does, until Home has loaded. The Flutter engine's own start is not included. |
| `cardToCardMs` | From grading a card Good until the next card is drawn, over 50 cards of `Deck 0`: median, p95, max. |
| `browseSearchMs` | From typing a query in Browse until the result count is drawn, less the 300 ms typing delay, for five plain-text queries; `browseCounts` shows the counts they reached. |
| `statsOpenMs` | From opening Stats until its numbers are drawn, for the whole collection. |
| `maxRssMb`, `currentRssMb` | Memory used by the app process at the end. |

Dictionary lookup is measured from Phase 15, and mobile memory and battery from Milestone C.

## Baselines

### 2026-12-04 — heavy tier, study screen

Same machine, seed 1 generated on the day: 40,452 cards, 1,142,381 review events, 469 review cards due today. Both columns ran on fresh copies of that database; `main` is cd84b7d.

| Metric | `main` | This change |
|---|---|---|
| Cold start to Home | 2,624 ms | 2,771 ms |
| Card to card | median 99 ms, p95 117 ms, max 1,882 ms | median 49 ms, p95 66 ms, max 67 ms |
| Browse search `あ` (2,779 notes) | 156 ms | 171 ms |
| Browse search `かき` (36 notes) | 38 ms | 33 ms |
| Browse search `meaning 12` (987 notes) | 84 ms | 48 ms |
| Browse search `example` (8,970 notes) | 393 ms | 383 ms |
| Browse search `zzz` (no notes) | 14 ms | 15 ms |
| Stats open | 1,916 ms | 1,937 ms |
| Memory | 428 MB peak, 429 MB at the end | 434 MB peak, 428 MB at the end |

What changed:

- The review screen renders the card likely to come next, with its grade previews, while the current one is studied, and keeps the deck, note types, and presets for the session. Burned cards are read again only after something other than an answer.
- The slow first answer was Decks, which stays mounted under the study screen: its first database change after being covered reloaded every deck's counts (about 1.8 s) before the stream paused, and the next card waited behind it. Watched reads (`watchTables`, which deck counts now use) load nothing while paused, load once on resuming, and fold changes during a load into one more load.
- Deck counts on Decks and Home pulse while they are read again, e.g. on returning from a session.

Cold start and Browse differences are within what repeated runs of the same build vary by.

### 2026-12-03 — heavy tier, after #260

Same machine and collection as the baseline below, with the queue and Home fixes of #260. The database now runs on a background isolate, as it does in the app; the baseline below ran it on the UI thread.

| Metric | Result |
|---|---|
| Cold start to Home | 2,410 ms |
| Card to card | median 99 ms, p95 117 ms, max 2,031 ms (the first card) |
| Browse search `あ` (2,779 notes) | 156 ms |
| Browse search `かき` (36 notes) | 21 ms |
| Browse search `meaning 12` (987 notes) | 77 ms |
| Browse search `example` (8,970 notes) | 396 ms |
| Browse search `zzz` (no notes) | 11 ms |
| Stats open | 1,918 ms |
| Memory | 430 MB peak, 432 MB at the end |

What changed:

- Deck counts for every deck come from one read of the collection: its decks and presets, the cards a queue can show, and today's reviews.
- The review screen keeps that read and updates it after each answer instead of reading again; the first card still pays for the read.
- Home's Today panel counts only today's reviews instead of computing the whole statistics.

Where the time goes now: the collection read (about 800 ms: candidate cards about 430 ms, today's reviews about 210 ms), Home's recent sessions (about 700 ms, as the generator puts about 6,000 reviews in each recent day), and Stats, which adds up the whole review history on every open behind its loading skeleton.

### 2026-12-03 — heavy tier, before #260

`main` at a746fbe, profile build. AMD Ryzen 7 5800H (8 cores, 16 threads), 32 GB RAM, Arch Linux (kernel 7.3.6), Hyprland. Seed 1: 40,452 cards, 1,142,381 review events, 354 review cards due today.

| Metric | Result |
|---|---|
| Cold start to Home | 11,360 ms |
| Card to card | median 514 ms, p95 531 ms, max 11,480 ms (the first card) |
| Browse search `あ` (2,779 notes) | 157 ms |
| Browse search `かき` (36 notes) | 53 ms |
| Browse search `meaning 12` (987 notes) | 77 ms |
| Browse search `example` (8,970 notes) | 332 ms |
| Browse search `zzz` (no notes) | 26 ms |
| Memory | 432 MB peak, 409 MB at the end |

Where the time goes:

- Home and Decks build a study queue for every deck, one after another, and build them all again on every database change. With 20 decks this is most of the cold start, and it also runs after each answer while Decks is open below the review screen.
- Building one queue reads the deck's candidate cards and replays the day's review events, so its cost grows with the day's reviews. Card to card, which builds one queue per answer, gives a rough cost of half a second per queue on this collection.

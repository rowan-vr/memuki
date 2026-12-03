# /// script
# requires-python = ">=3.10"
# dependencies = ["genanki==0.13.1"]
# ///
"""Builds generated-legacy.apkg: a legacy-format (collection.anki2) Anki
package with edge-case field content. Run: uv run generate.py

Ids and GUIDs are fixed, so notes keep their identity across runs; the zip
itself differs byte-for-byte because genanki stamps modification times.
"""

from pathlib import Path

import genanki

HERE = Path(__file__).parent

japanese = genanki.Model(
    1733000000001,
    "Memuki Japanese (generated)",
    fields=[{"name": "Expression"}, {"name": "Reading"}, {"name": "Meaning"}, {"name": "Audio"}],
    templates=[
        {
            "name": "Recognition",
            "qfmt": '<div class="jp">{{Expression}}</div>',
            "afmt": '{{FrontSide}}<hr id="answer"><div class="jp">{{furigana:Reading}}</div>'
            "{{Meaning}}{{#Audio}}<br>{{Audio}}{{/Audio}}",
        }
    ],
    css=".card { font-family: sans-serif; text-align: center; } .jp { font-size: 2em; }",
)

root = genanki.Deck(1733000000101, "Generated")
sub = genanki.Deck(1733000000102, "Generated::Edge cases")


def note(model, fields, guid, tags=()):
    return genanki.Note(model=model, fields=fields, guid=guid, tags=list(tags))


root.add_note(note(genanki.BASIC_MODEL, ["plain front", "plain back"], "gen-basic-1"))
root.add_note(note(genanki.BASIC_AND_REVERSED_CARD_MODEL, ["犬", "dog"], "gen-rev-1", ["jp::vocab"]))
root.add_note(note(
    genanki.CLOZE_MODEL,
    ["{{c1::東京}}は{{c2::日本}}の首都です。{{c1::Tokyo::city}}", "two cloze numbers, one hint"],
    "gen-cloze-1",
    ["jp::grammar"],
))
root.add_note(note(japanese, ["食べる", "食[た]べる", "to eat", "[sound:memuki-tone.mp3]"], "gen-jp-1", ["jp::vocab"]))

sub.add_note(note(genanki.BASIC_MODEL, ['<b>bold</b> &amp; <i>italic</i><br><img src="memuki-dot.png">', ""], "gen-edge-html"))
sub.add_note(note(genanki.BASIC_MODEL, ["literal {{braces}} and \\[latex\\]", "émoji 🍣 and RTL שלום"], "gen-edge-text"))
sub.add_note(note(japanese, ["日本語", "日本語[にほんご] 勉強[べんきょう]", "Japanese; study", ""], "gen-edge-jp-noaudio"))
sub.add_note(note(genanki.BASIC_MODEL, ["tagged", "tags with odd names"], "gen-edge-tags", ["UPPER", "with-dash", "a::b::c"]))

package = genanki.Package([root, sub])
package.media_files = [str(HERE / "media" / "memuki-dot.png"), str(HERE / "media" / "memuki-tone.mp3")]
package.write_to_file(HERE / "generated-legacy.apkg")
print("wrote", HERE / "generated-legacy.apkg")

# /// script
# requires-python = ">=3.10"
# dependencies = ["anki==26.9.4"]
# ///
"""Builds anki-export.apkg, anki-export-legacy.apkg and anki-export.colpkg
with Anki's own library, so formats, scheduling and review history are real.
Run: uv run build_anki_exports.py

Note ids, GUIDs and review times come from the clock, so every run differs.
"""

import shutil
import tempfile
from pathlib import Path

from anki.collection import Collection, ExportAnkiPackageOptions
from anki.scheduler.v3 import CardAnswer

HERE = Path(__file__).parent

tmp = Path(tempfile.mkdtemp())
col = Collection(str(tmp / "collection.anki2"))
models = col.models

root = col.decks.id("Memuki Fixture")
japanese_deck = col.decks.id("Memuki Fixture::Japanese")

jp = models.new("Memuki Japanese")
for name in ["Expression", "Reading", "Meaning", "Audio"]:
    models.add_field(jp, models.new_field(name))
template = models.new_template("Recognition")
template["qfmt"] = '<div class="jp">{{Expression}}</div>'
template["afmt"] = (
    '{{FrontSide}}<hr id=answer><div class="jp">{{furigana:Reading}}</div>'
    "{{Meaning}}<br>{{Audio}}"
)
models.add_template(jp, template)
jp["css"] += "\n.jp { font-size: 2em; }\n"
models.add(jp)

# Same field layout and HTML shapes as a Yomitan export; all text is our own.
yomitan = models.new("Memuki Yomitan")
for name in ["Expression", "Reading", "Meaning", "Sentence", "SentenceMeaning", "Audio", "Pitch", "Frequencies", "Source"]:
    models.add_field(yomitan, models.new_field(name))
template = models.new_template("Card 1")
template["qfmt"] = '<div class="jp">{{Expression}}</div>'
template["afmt"] = (
    '{{FrontSide}}<hr id=answer><div class="jp">{{Reading}}</div>{{Audio}}'
    "{{Meaning}}{{#Frequencies}}<div class=freq>{{Frequencies}}</div>{{/Frequencies}}"
)
models.add_template(yomitan, template)
yomitan["css"] += "\n.jp { font-size: 2em; }\n.freq { font-size: 0.8em; }\n"
models.add(yomitan)

YOMITAN_MEANING = (
    '<div style="text-align: left;" class="yomitan-glossary"><i>(Memuki Test Dictionary)</i> '
    '<span><div data-sc-content="sense-group"><span data-sc-class="tag" data-sc-code="adj-i" '
    'data-sc-content="part-of-speech-info" title="adjective (keiyoushi)">形</span>'
    '<div data-sc-content="sense"><ul data-sc-content="glossary"><li>brown</li><li>tawny</li></ul>'
    '<div data-sc-content="extra-info"><div data-sc-class="extra-box" data-sc-content="example-sentence">'
    '<div data-sc-content="example-sentence-a"><span lang="ja"><ruby>茶色<rt>ちゃいろ</rt></ruby>い'
    '<span data-sc-content="example-keyword"><ruby>犬<rt>いぬ</rt></ruby></span></span></div>'
    '<div data-sc-content="example-sentence-b"><span lang="en">a brown dog</span></div></div></div></div></div>'
    '<div data-sc-content="attribution"><a href="https://example.org/memuki-test-dictionary">'
    "Memuki Test Dictionary</a></div></span>"
    '<style>.yomitan-glossary [data-sc-content="glossary"] { margin: 0; }</style></div>'
)
YOMITAN_PITCH = (
    '<div style="text-align: left;" class="yomitan-glossary"><ol>'
    '<li data-dictionary="Memuki Test Pitch"><i>(Memuki Test Pitch)</i> ちゃいろい [0]<br></li></ol></div>'
)
YOMITAN_FREQ = '<ul style="text-align: left;"><li>Memuki Test Frequency: 13939</li></ul>'

dot = col.media.add_file(str(HERE / "media" / "memuki-dot.png"))
tone = col.media.add_file(str(HERE / "media" / "memuki-tone.mp3"))


def add(model_name, deck, fields, tags):
    note = col.new_note(models.by_name(model_name))
    for i, value in enumerate(fields):
        note.fields[i] = value
    note.tags = tags
    col.add_note(note, deck)
    return note.cards()  # sorted by template/cloze ordinal


def answer(card, rating):
    card = col.get_card(card.id)
    card.start_timer()
    states = col._backend.get_scheduling_states(card.id)
    col.sched.answer_card(col.sched.build_answer(card=card, states=states, rating=rating))


n1 = add("Basic", root, ["capital of France", "Paris"], ["geo"])
n2 = add("Basic (and reversed card)", root, ["hello", "hola"], ["es"])
n3 = add("Cloze", root, ["{{c1::Ottawa}} is the capital of {{c2::Canada}}", ""], ["geo"])
n4 = add("Memuki Japanese", japanese_deck, ["食べる", "食[た]べる", "to eat", f"[sound:{tone}]"], ["jp::vocab"])
n5 = add("Memuki Japanese", japanese_deck, ["日本語", "日本語[にほんご]", f'Japanese <img src="{dot}">', ""], ["jp::vocab"])
n6 = add("Basic", root, [f'<img src="{dot}">', "blue"], ["marked"])
n7 = add("Basic (optional reversed card)", root, ["cat", "gato", "y"], ["es"])
n8 = add("Basic (optional reversed card)", root, ["dog", "perro", ""], ["es"])
n9 = add("Memuki Yomitan", japanese_deck, [
    "茶色い", "ちゃいろい", YOMITAN_MEANING, "茶色い犬", "", f"[sound:{tone}]",
    YOMITAN_PITCH, YOMITAN_FREQ, '<a href=""></a>',
], ["jp::vocab", "yomitan"])
n10 = add("Memuki Yomitan", japanese_deck, [
    "犬", "いぬ", YOMITAN_MEANING.replace("茶色", "子").replace("brown", "puppy"), "", "", "", "", "", "",
], ["jp::vocab", "yomitan"])
assert (len(n7), len(n8)) == (2, 1)  # reverse card only when "Add Reverse" is filled

answer(n1[0], CardAnswer.EASY)  # review
answer(n2[0], CardAnswer.GOOD)  # learning
answer(n4[0], CardAnswer.EASY)
col.sched.set_due_date([n4[0].id], "0")
answer(n4[0], CardAnswer.AGAIN)  # relearning
col.sched.suspend_cards([n3[0].id])
col.sched.bury_cards([n5[0].id], manual=True)
col.set_user_flag_for_cards(1, [n6[0].id])  # red

assert col.note_count() == 10 and col.card_count() == 13

for name, legacy in [("anki-export.apkg", False), ("anki-export-legacy.apkg", True)]:
    col.export_anki_package(
        out_path=str(HERE / name),
        options=ExportAnkiPackageOptions(
            with_scheduling=True, with_deck_configs=True, with_media=True, legacy=legacy
        ),
        limit=None,
    )
col.export_collection_package(str(HERE / "anki-export.colpkg"), include_media=True, legacy=False)
col.close()
shutil.rmtree(tmp)
print("wrote anki-export.apkg, anki-export-legacy.apkg, anki-export.colpkg")

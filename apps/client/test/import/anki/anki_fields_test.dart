import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/import/anki/anki_fields.dart';

void main() {
  // Media in the import keep their names; `missing.png` is not in it.
  String? media(String name) => name == 'missing.png' ? null : name;
  String convert(String html, {bool furigana = false}) =>
      convertAnkiField(html, media, furigana: furigana);

  group('HTML', () {
    test('keeps text, joining line breaks and trimming', () {
      expect(convert('  one<br>two<div>three</div>  '), 'one\ntwo\nthree');
      expect(convert('a &amp; b&nbsp;c'), 'a & b c');
    });

    test('drops scripts, styles, comments and hidden parts', () {
      expect(
        convert(
          'a<script>x()</script><style>.a{}</style><!-- c -->'
          '<span style="display:none">hidden</span>b',
        ),
        'ab',
      );
    });

    test('formatting becomes emphasis, subscript and superscript', () {
      expect(convert('<b>bold</b> <i>it</i>'), '{em | bold} {em | it}');
      expect(convert('<b><i>both</i></b>'), '{em | both}');
      expect(convert('H<sub>2</sub>O x<sup>2</sup>'), 'H{sub | 2}O x{sup | 2}');
      expect(convert('<b> </b>x'), 'x');
    });

    test('lists become list marks', () {
      expect(
        convert('<ul><li>one</li><li>two</li></ul>'),
        '{list | {item | one}{item | two}}',
      );
      expect(convert('<li>loose</li>'), '{item | loose}');
    });

    test('a span with a language becomes a lang mark', () {
      expect(convert('<span lang="ja">猫</span>'), '{lang ja | 猫}');
    });

    test('ruby becomes ruby marks, without rp', () {
      expect(
        convert('<ruby>漢<rp>(</rp><rt>かん</rt><rp>)</rp>字<rt>じ</rt></ruby>'),
        '{ruby かん | 漢}{ruby じ | 字}',
      );
      expect(convert('<ruby>a<rt></rt>b</ruby>'), 'ab');
    });

    test('sounds and pictures become media, missing ones are dropped', () {
      expect(convert('[sound:a.mp3]'), '{audio a.mp3}');
      expect(
        convert('<img src="dot.png" alt="A dot">'),
        '{image dot.png alt="A dot"}',
      );
      expect(convert('<img src="missing.png">'), '');
    });

    test('clozes keep their number, hint and markup', () {
      expect(
        convert('{{c1::<b>Ottawa</b>::city}} and {{c2::Canada}}'),
        '{cloze 1 hint=city | {em | Ottawa}} and {cloze 2 | Canada}',
      );
    });
  });

  group('furigana', () {
    test('becomes ruby only where asked', () {
      expect(
        convert('私[わたし]は 学生[がくせい]です', furigana: true),
        '{ruby わたし | 私}は{ruby がくせい | 学生}です',
      );
      expect(convert('私[わたし]'), '私[わたし]');
    });
  });

  group('Yomitan structured content', () {
    const attribution =
        '<div data-sc-content="attribution">'
        '<a href="https://example.org/d">JMdict</a> | Tatoeba '
        '<a href="https://example.org/t"><span>[1]</span></a></div>';

    test('a glossary names its dictionary as a source', () {
      expect(
        convert(
          '<div class="yomitan-glossary"><i>(★, Dict [2026-10-03])</i> '
          'text</div>',
        ),
        '{source Dict date=2026-10-03}text',
      );
    });

    test('a sense of one group takes the group tags', () {
      expect(
        convert(
          '<div data-sc-content="sense-group">'
          '<span data-sc-class="tag" data-sc-content="part-of-speech-info" '
          'data-sc-code="n">noun</span>'
          '<div data-sc-content="sense"><ul data-sc-content="glossary">'
          '<li>cat</li></ul></div></div>$attribution',
        ),
        '{sense | {tag pos n | noun}{list | {item | cat}}}'
        '{source JMdict url=https://example.org/d}{source Tatoeba}',
      );
    });

    test('groups of several senses become senses marks', () {
      final out = convert(
        '<ul data-sc-content="sense-groups">'
        '<li data-sc-content="sense-group">'
        '<span data-sc-class="tag" data-sc-content="part-of-speech-info" '
        'data-sc-code="v1">1-dan</span><ol>'
        '<li data-sc-content="sense"><ul data-sc-content="glossary">'
        '<li>to receive</li></ul></li>'
        '<li data-sc-content="sense">'
        '<span data-sc-class="tag" data-sc-content="dialect-info" '
        'data-sc-code="ksb">Kansai</span>'
        '<ul data-sc-content="glossary"><li>to take</li></ul></li></ol></li>'
        '<li data-sc-content="sense-group">'
        '<span data-sc-class="tag" data-sc-content="misc-info" '
        'data-sc-code="uk">kana</span>'
        '<div data-sc-content="sense"><ul data-sc-content="glossary">'
        '<li>to catch</li></ul></div></li></ul>',
      );
      expect(
        out,
        '{senses | {tag pos v1 | 1-dan}'
        '{sense | {list | {item | to receive}}}'
        '{sense | {tag dialect ksb | Kansai}{list | {item | to take}}}}'
        '{senses | {tag misc uk | kana}{sense | {list | {item | to catch}}}}',
      );
    });

    test('examples, notes and references', () {
      expect(
        convert(
          '<div data-sc-content="sense">'
          '<div data-sc-content="example-sentence">'
          '<div data-sc-content="example-sentence-a">a '
          '<span data-sc-content="example-keyword">key</span></div>'
          '<div data-sc-content="example-sentence-b">b'
          '<span data-sc-content="attribution-footnote">[1]</span></div></div>'
          '<div data-sc-content="sense-note" data-sc-class="extra-box">'
          '<div data-sc-class="extra-label">Note</div>'
          '<div data-sc-class="extra-content">orig. meaning</div></div>'
          '<div data-sc-content="antonym" data-sc-class="extra-box">'
          '<div data-sc-content="antonym-content">'
          '<span data-sc-content="reference-label">Antonym</span>'
          '<a href="#">明るい</a></div>'
          '<div data-sc-content="antonym-glossary">bright</div></div>'
          '<div data-sc-content="xref" data-sc-class="extra-box">'
          '<div data-sc-content="xref-content"><a href="#">煮る</a></div></div>'
          '</div>',
        ),
        '{sense | {example | a {em | key}{translation | b}}'
        '{note label=Note | orig. meaning}'
        '{xref kind=antonym gloss=bright | 明るい}{xref | 煮る}}',
      );
    });

    test('the forms table becomes forms', () {
      expect(
        convert(
          '<div data-sc-content="forms">'
          '<span data-sc-class="tag" data-sc-content="forms-label">forms</span>'
          '<table><tr data-sc-content="forms-header-row"><th></th>'
          '<th>極</th><th>極く</th></tr>'
          '<tr><th>ごく</th><td data-sc-class="form-pri"></td>'
          '<td data-sc-class="form-irr"></td></tr>'
          '<tr><th>きょく</th><td data-sc-class="form-special"></td>'
          '<td></td></tr></table></div>',
        ),
        '{forms | {form 極 reading=ごく status=priority}'
        '{form 極く reading=ごく status=irregular}}',
      );
      expect(convert('<div data-sc-content="forms"><table></table></div>'), '');
    });

    test('pictures and other tags', () {
      expect(convert('<div data-sc-content="graphic"><a>x</a></div>'), '');
      expect(
        convert(
          '<span data-sc-class="tag" data-sc-content="other">rare</span>',
        ),
        '{tag misc rare | rare}',
      );
      expect(convert('<span data-sc-class="tag"> </span>'), '');
    });
  });

  test('ankiMediaRefs lists sounds and pictures by their Anki names', () {
    expect(
      ankiMediaRefs(
        '[sound:a&amp;b.mp3]<img src="c.png">{{c1::[sound:d.mp3]}}',
      ),
      ['a&b.mp3', 'd.mp3', 'c.png'],
    );
  });
}

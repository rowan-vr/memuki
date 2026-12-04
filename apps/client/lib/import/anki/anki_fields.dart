import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../../domain/content/content_node.dart';
import '../../domain/content/content_writer.dart';

/// Converts an Anki field's HTML into Memuki content.
///
/// Formatting, lists, ruby and media become marks, and Yomitan dictionary
/// content (Jitendex's structured content) becomes senses, tags, examples,
/// notes, cross-references, forms and sources. Other markup is dropped and
/// its text kept. With [furigana], Anki's `漢字[かんじ]` becomes ruby, as
/// for a field the Anki template shows with `furigana:`.
///
/// [mediaName] gives the Memuki name of an Anki media file, or null when the
/// file is not in the import; a reference to such a file is dropped.
String convertAnkiField(
  String source,
  String? Function(String) mediaName, {
  bool furigana = false,
}) => writeContent(_Converter(mediaName, furigana).convert(source));

/// The media files [source] refers to, by their Anki names.
Iterable<String> ankiMediaRefs(String source) sync* {
  final fragment = html.parseFragment(source);
  for (final m in _sound.allMatches(fragment.text ?? '')) {
    yield m[1]!.trim();
  }
  for (final img in fragment.querySelectorAll('img')) {
    if (img.attributes['src'] case final src?) yield src.trim();
  }
}

final _sound = RegExp(r'\[sound:([^\]]+)\]');
final _cloze = RegExp(
  r'\{\{c(\d+)::(.*?)(?:::((?:(?!\}\}).)*))?\}\}',
  dotAll: true,
);

/// Anki's furigana: a reading in brackets after the text before it, back to
/// a space, which goes.
final _furigana = RegExp(r' ?([^ \[\]]+)\[([^\]]+)\]');

/// Marks that stand on lines of their own, so text beside them needs no
/// line breaks.
const _blocks = {
  'senses',
  'sense',
  'source',
  'list',
  'item',
  'example',
  'translation',
  'note',
  'xref',
  'forms',
  'image',
  'video',
};

const _tagCategories = {
  'part-of-speech-info': 'pos',
  'misc-info': 'misc',
  'field-info': 'field',
  'dialect-info': 'dialect',
};

const _formStatuses = {
  'form-pri': 'priority',
  'form-valid': 'valid',
  'form-irr': 'irregular',
  'form-rare': 'rare',
  'form-out': 'outdated',
  'form-old': 'old',
};

const _lineBreaking = {
  'div',
  'p',
  'tr',
  'table',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'blockquote',
};

class _Converter {
  _Converter(this.mediaName, this.furigana);

  final String? Function(String) mediaName;
  final bool furigana;

  List<ContentNode> convert(String source) {
    // Clozes may wrap markup, so they become elements before parsing.
    final marked = source.replaceAllMapped(_cloze, (m) {
      final hint = html.parseFragment(m[3] ?? '').text ?? '';
      return '<memuki-cloze n="${m[1]}" hint="${_attribute(hint)}">'
          '${m[2]}</memuki-cloze>';
    });
    return _tidy(_children(html.parseFragment(marked)));
  }

  List<ContentNode> _children(dom.Node node) => [
    for (final child in node.nodes) ..._node(child),
  ];

  List<ContentNode> _node(dom.Node node) => switch (node) {
    dom.Text(:final data) => _text(data),
    dom.Element() => _element(node),
    _ => const [],
  };

  /// Text with its `[sound:]` references and, with [furigana], readings.
  List<ContentNode> _text(String text) {
    final nodes = <ContentNode>[];
    var last = 0;
    for (final m in _sound.allMatches(text)) {
      nodes.addAll(_plain(text.substring(last, m.start)));
      nodes.addAll(_media('audio', m[1]!));
      last = m.end;
    }
    nodes.addAll(_plain(text.substring(last)));
    return nodes;
  }

  List<ContentNode> _plain(String text) {
    if (!furigana) return [if (text.isNotEmpty) ContentNode.text(text)];
    final nodes = <ContentNode>[];
    var last = 0;
    for (final m in _furigana.allMatches(text)) {
      if (m.start > last) {
        nodes.add(ContentNode.text(text.substring(last, m.start)));
      }
      nodes.add(
        ContentNode.mark(
          'ruby',
          args: [m[2]!],
          content: [ContentNode.text(m[1]!)],
        ),
      );
      last = m.end;
    }
    if (last < text.length) nodes.add(ContentNode.text(text.substring(last)));
    return nodes;
  }

  List<ContentNode> _media(String key, String file, {String? alt}) {
    final name = mediaName(file.trim());
    if (name == null) return const [];
    return [
      ContentNode.mark(
        key,
        args: [name],
        named: {if (alt != null && alt.trim().isNotEmpty) 'alt': alt.trim()},
      ),
    ];
  }

  List<ContentNode> _element(dom.Element e) {
    final tag = e.localName;
    final style = e.attributes['style'] ?? '';
    if (tag == 'script' || tag == 'style' || _hiddenStyle.hasMatch(style)) {
      return const [];
    }
    if (e.attributes['data-sc-content'] case final sc?) {
      if (_yomitan(e, sc) case final nodes?) return nodes;
    }
    if (e.attributes['data-sc-class'] == 'tag') return _tag(e);
    if (e.classes.contains('yomitan-glossary')) return _glossary(e);
    return switch (tag) {
      'memuki-cloze' => [
        ContentNode.mark(
          'cloze',
          args: [e.attributes['n']!],
          named: {
            if (e.attributes['hint'] case final hint? when hint.trim() != '')
              'hint': hint.trim(),
          },
          content: _tidy(_children(e)),
        ),
      ],
      'br' => const [ContentNode.text('\n')],
      'img' => _media(
        'image',
        e.attributes['src'] ?? '',
        alt: e.attributes['alt'],
      ),
      'ruby' => _ruby(e),
      'b' || 'strong' || 'i' || 'em' || 'u' => _wrap('em', e),
      'sub' || 'sup' => _wrap(tag!, e),
      'ul' || 'ol' => _list(e),
      'li' => [ContentNode.mark('item', content: _tidy(_children(e)))],
      'span' when (e.attributes['lang'] ?? '').isNotEmpty => _wrap(
        'lang',
        e,
        args: [e.attributes['lang']!],
      ),
      _ when _lineBreaking.contains(tag) => [
        const ContentNode.text('\n'),
        ..._children(e),
        const ContentNode.text('\n'),
      ],
      _ => _children(e),
    };
  }

  static final _hiddenStyle = RegExp(r'display\s*:\s*none');

  List<ContentNode> _wrap(String key, dom.Element e, {List<String>? args}) {
    final content = _tidyInline(_children(e));
    // Marking only spaces would mark nothing.
    if (content.every((n) => n is TextNode && n.text.trim().isEmpty)) {
      return content;
    }
    // <b><i>…</i></b> is one emphasis.
    if (content case [MarkNode(key: final k)] when k == key && args == null) {
      return content;
    }
    return [ContentNode.mark(key, args: args ?? const [], content: content)];
  }

  /// A list of its `<li>` items. Items that are Yomitan parts, such as the
  /// numbered senses of a sense group, are taken as they are.
  List<ContentNode> _list(dom.Element e) {
    final items = <ContentNode>[];
    final parts = <ContentNode>[];
    for (final child in e.children) {
      if (child.localName == 'li' &&
          child.attributes['data-sc-content'] == null) {
        items.add(ContentNode.mark('item', content: _tidy(_children(child))));
      } else {
        parts.addAll(_element(child));
      }
    }
    return [
      if (items.isNotEmpty) ContentNode.mark('list', content: items),
      ...parts,
    ];
  }

  /// Each base before an `<rt>` as a ruby mark; text after the last reading
  /// stays plain.
  List<ContentNode> _ruby(dom.Element e) {
    final nodes = <ContentNode>[];
    var base = <ContentNode>[];
    for (final child in e.nodes) {
      if (child is dom.Element && child.localName == 'rp') continue;
      if (child is dom.Element && child.localName == 'rt') {
        final reading = writeContent(_tidy(_children(child)));
        if (reading.isEmpty) {
          nodes.addAll(base);
        } else {
          nodes.add(
            ContentNode.mark('ruby', args: [reading], content: _tidy(base)),
          );
        }
        base = [];
      } else {
        base.addAll(_node(child));
      }
    }
    return [...nodes, ...base];
  }

  /// A dictionary label, such as a part of speech.
  List<ContentNode> _tag(dom.Element e) {
    final label = e.text.trim();
    if (label.isEmpty) return const [];
    final sc = e.attributes['data-sc-content'];
    return [
      ContentNode.mark(
        'tag',
        args: [
          _tagCategories[sc] ?? 'misc',
          e.attributes['data-sc-code'] ?? label,
        ],
        content: [ContentNode.text(label)],
      ),
    ];
  }

  /// A Yomitan glossary. Its leading `(…, Dictionary [date])` names the
  /// dictionary, so it becomes a source.
  List<ContentNode> _glossary(dom.Element e) {
    final nodes = <ContentNode>[];
    var named = false;
    for (final child in e.nodes) {
      if (!named && child is dom.Element && child.localName == 'i') {
        named = true;
        final m = RegExp(r'^\((?:.*,\s*)?([^,\[]+?)\s*(?:\[([^\]]+)\])?\)$')
            .firstMatch(child.text.trim());
        if (m != null) {
          nodes.add(
            ContentNode.mark('source', args: [m[1]!], named: {'date': ?m[2]}),
          );
          continue;
        }
      }
      nodes.addAll(_node(child));
    }
    return [
      const ContentNode.text('\n'),
      ...nodes,
      const ContentNode.text('\n'),
    ];
  }

  /// A part of Yomitan structured content, by its `data-sc-content`, or
  /// null to convert it as plain HTML.
  List<ContentNode>? _yomitan(dom.Element e, String sc) {
    if (e.attributes['data-sc-class'] == 'extra-box') {
      if (_note(e) case final note?) return note;
    }
    return switch (sc) {
      'sense-groups' || 'extra-info' || 'example-sentence-a' => _children(e),
      'sense-group' => _senseGroup(e),
      'sense' => [ContentNode.mark('sense', content: _tidy(_children(e)))],
      'example-sentence' => [
        ContentNode.mark('example', content: _tidy(_children(e))),
      ],
      'example-sentence-b' => [
        ContentNode.mark('translation', content: _tidy(_children(e))),
      ],
      'example-keyword' => _wrap('em', e),
      'xref' || 'antonym' => _xref(e, sc),
      'forms' => _forms(e),
      'attribution' => _attribution(e),
      // Footnote numbers point into the attribution, which keeps no numbers.
      'attribution-footnote' || 'forms-label' || 'reference-label' => const [],
      // shortcut: dictionary pictures are dropped (one in Rowan's
      // collection); import them as media when a dictionary needs it.
      'graphic' || 'graphic-attribution' => const [],
      _ => null,
    };
  }

  /// A sense group: in an entry of several groups, or with several senses,
  /// a senses mark with the tags they share; otherwise its sense, with the
  /// tags in it.
  List<ContentNode> _senseGroup(dom.Element e) {
    final nodes = _tidy(_children(e));
    final senses = nodes.where((n) => n is MarkNode && n.key == 'sense');
    if (senses.isEmpty) return nodes;
    final groups =
        e.parent?.children
            .where((c) => c.attributes['data-sc-content'] == 'sense-group')
            .length ??
        1;
    if (senses.length > 1 || groups > 1) {
      return [ContentNode.mark('senses', content: nodes)];
    }
    final sense = senses.single as MarkNode;
    final tags = [
      for (final n in nodes)
        if (n case MarkNode(key: 'tag')) n,
    ];
    return [
      for (final n in nodes)
        if (identical(n, sense))
          sense.copyWith(content: [...tags, ...?sense.content])
        else if (!tags.contains(n))
          n,
    ];
  }

  /// A box with a label, such as a sense note or a word's origin.
  List<ContentNode>? _note(dom.Element e) {
    dom.Element? part(String cls) =>
        e.querySelectorAll('[data-sc-class="$cls"]').firstOrNull;
    final label = part('extra-label');
    final content = part('extra-content');
    if (label == null || content == null) return null;
    return [
      ContentNode.mark(
        'note',
        named: {'label': label.text.trim()},
        content: _tidy(_children(content)),
      ),
    ];
  }

  /// A reference to another word: the word, and its gloss.
  List<ContentNode> _xref(dom.Element e, String sc) {
    final content = e.querySelector('[data-sc-content="$sc-content"]');
    final gloss = e
        .querySelector('[data-sc-content="$sc-glossary"]')
        ?.text
        .trim();
    final word = content == null ? <ContentNode>[] : _tidy(_children(content));
    if (word.isEmpty) return const [];
    return [
      ContentNode.mark(
        'xref',
        named: {
          if (sc == 'antonym') 'kind': 'antonym',
          if (gloss != null && gloss.isNotEmpty) 'gloss': gloss,
        },
        content: word,
      ),
    ];
  }

  /// The spellings and readings of a word, from its table: spellings across
  /// the header row, readings down the first column, and in each cell how
  /// that pair is used.
  List<ContentNode> _forms(dom.Element e) {
    final rows = e.querySelectorAll('tr');
    final header = rows
        .where((r) => r.attributes['data-sc-content'] == 'forms-header-row')
        .firstOrNull;
    if (header == null) return const [];
    final spellings = [
      for (final th in header.children)
        if (th.text.trim() case final s when s.isNotEmpty) s,
    ];
    final forms = <ContentNode>[];
    for (final row in rows) {
      if (row.attributes['data-sc-content'] != null) continue;
      final reading = row.querySelector('th')?.text.trim();
      final cells = row.querySelectorAll('td');
      for (final (i, cell) in cells.indexed) {
        final status = _formStatuses[cell.attributes['data-sc-class']];
        if (status == null || i >= spellings.length) continue;
        forms.add(
          ContentNode.mark(
            'form',
            args: [spellings[i]],
            named: {
              if (reading != null && reading.isNotEmpty) 'reading': reading,
              'status': status,
            },
          ),
        );
      }
    }
    return [if (forms.isNotEmpty) ContentNode.mark('forms', content: forms)];
  }

  /// Sources from `JMdict | Tatoeba [1][2]`, each with its link if it has
  /// one.
  List<ContentNode> _attribution(dom.Element e) {
    final links = {
      for (final a in e.querySelectorAll('a'))
        a.text.trim(): ?a.attributes['href'],
    };
    return [
      for (final part in e.text.split('|'))
        if (part.replaceAll(RegExp(r'\[\d+\]'), '').trim() case final name
            when name.isNotEmpty)
          ContentNode.mark(
            'source',
            args: [name],
            named: {
              if (links[name] case final url? when url.startsWith('http'))
                'url': url,
            },
          ),
    ];
  }
}

String _attribute(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;');

bool _isBlock(ContentNode node) =>
    node is MarkNode && _blocks.contains(node.key);

/// Joins neighbouring text, folds runs of spaces and line breaks, and trims
/// text at the ends and beside blocks, which stand on lines of their own.
List<ContentNode> _tidy(List<ContentNode> nodes) {
  final merged = <ContentNode>[];
  for (final node in nodes) {
    if (node case TextNode(:final text) when merged.lastOrNull is TextNode) {
      merged.last = ContentNode.text((merged.last as TextNode).text + text);
    } else {
      merged.add(node);
    }
  }
  bool edge(int i) => i < 0 || i >= merged.length || _isBlock(merged[i]);
  return [
    for (final (i, node) in merged.indexed)
      if (node case TextNode(:final text))
        if (_fold(text, start: edge(i - 1), end: edge(i + 1)) case final t
            when t.isNotEmpty)
          ContentNode.text(t)
        else
          ...[]
      else
        node,
  ];
}

/// Like [_tidy], for marks within text, which keep spaces at their ends.
List<ContentNode> _tidyInline(List<ContentNode> nodes) => [
  for (final node in nodes)
    if (node case TextNode(:final text))
      if (_fold(text, start: false, end: false) case final t when t.isNotEmpty)
        ContentNode.text(t)
      else
        ...[]
    else
      node,
];

String _fold(String text, {required bool start, required bool end}) {
  var t = text
      .replaceAll(RegExp(r'[ \t]*\n\s*'), '\n')
      .replaceAll(RegExp(r'[ \t ]+'), ' ');
  if (start) t = t.trimLeft();
  if (end) t = t.trimRight();
  return t;
}

/// How a character of a typed answer compares with the answer.
enum TypedPart {
  /// Typed, and in the answer at this point.
  right,

  /// Typed, but not in the answer.
  wrong,

  /// In the answer, but not typed.
  missing,
}

/// [typed] lined up with [answer], character by character, keeping as many
/// characters right as can be, in order. Both are compared with whitespace
/// trimmed at the ends and collapsed between words. Neighbouring characters
/// of the same part are joined.
List<(String text, TypedPart part)> compareTyped(String typed, String answer) {
  // shortcut: compares code points, so a character made of several (such as
  // some emoji) can come out partly right; use grapheme clusters if it shows.
  List<int> runes(String s) =>
      s.trim().replaceAll(RegExp(r'\s+'), ' ').runes.toList();
  final a = runes(typed);
  final b = runes(answer);
  // The longest common subsequence of the suffixes, from the end.
  final common = List.generate(
    a.length + 1,
    (_) => List.filled(b.length + 1, 0),
  );
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      common[i][j] = a[i] == b[j]
          ? common[i + 1][j + 1] + 1
          : (common[i + 1][j] > common[i][j + 1]
                ? common[i + 1][j]
                : common[i][j + 1]);
    }
  }
  final out = <(String, TypedPart)>[];
  void add(int rune, TypedPart part) {
    final char = String.fromCharCode(rune);
    if (out.lastOrNull case (final text, final last) when last == part) {
      out[out.length - 1] = ('$text$char', part);
    } else {
      out.add((char, part));
    }
  }

  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      add(a[i++], TypedPart.right);
      j++;
    } else if (j < b.length &&
        (i == a.length || common[i][j + 1] >= common[i + 1][j])) {
      add(b[j++], TypedPart.missing);
    } else {
      add(a[i++], TypedPart.wrong);
    }
  }
  return out;
}

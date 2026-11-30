import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/content/typed_answer.dart';

void main() {
  const right = TypedPart.right;
  const wrong = TypedPart.wrong;
  const missing = TypedPart.missing;

  test('a match is all right', () {
    expect(compareTyped('cat', 'cat'), [('cat', right)]);
  });

  test('whitespace is trimmed and collapsed', () {
    expect(compareTyped('  big   cat ', 'big cat'), [('big cat', right)]);
  });

  test('swapped letters keep as many right as can be', () {
    expect(compareTyped('cta', 'cat'), [
      ('c', right),
      ('a', missing),
      ('t', right),
      ('a', wrong),
    ]);
  });

  test('extra and missing characters', () {
    expect(compareTyped('cats', 'cat'), [('cat', right), ('s', wrong)]);
    expect(compareTyped('ct', 'cat'), [
      ('c', right),
      ('a', missing),
      ('t', right),
    ]);
  });

  test('nothing typed is all missing', () {
    expect(compareTyped('', 'ねこ'), [('ねこ', missing)]);
    expect(compareTyped('dog', ''), [('dog', wrong)]);
  });
}

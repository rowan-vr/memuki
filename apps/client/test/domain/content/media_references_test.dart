import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/content/media_references.dart';

void main() {
  test('finds the files media marks name, nested ones too', () {
    expect(
      mediaNamesIn(
        '{audio a.mp3} text {image b.png alt="x"} '
        '{emphasis: {video c.mp4}} {audio a.mp3}',
      ),
      {'a.mp3', 'b.png', 'c.mp4'},
    );
  });

  test('ignores other marks and plain text', () {
    expect(mediaNamesIn('just text'), isEmpty);
    expect(mediaNamesIn('{ruby 日本: にほん}'), isEmpty);
  });
}

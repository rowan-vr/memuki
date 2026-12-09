import 'content_node.dart';
import 'content_parser.dart';
import 'content_writer.dart';

/// The marks that name a file of the media store as their first argument.
const mediaMarkKeys = {'audio', 'image', 'video'};

/// The media file names that [source], in the content format, refers to.
Set<String> mediaNamesIn(String source) {
  // Most fields name no media; skip parsing them.
  if (!source.contains('{')) return const {};
  final names = <String>{};
  void walk(List<ContentNode> nodes) {
    for (final node in nodes) {
      if (node is! MarkNode) continue;
      if (mediaMarkKeys.contains(node.key)) names.addAll(node.args.take(1));
      walk(node.content ?? const []);
    }
  }

  walk(parseContent(source).nodes);
  return names;
}

/// [source], in the content format, with its references to the media file
/// [from] naming [to] instead.
String renameMediaReferences(String source, String from, String to) {
  List<ContentNode> walk(List<ContentNode> nodes) => [
    for (final node in nodes)
      switch (node) {
        MarkNode(:final key, :final args, :final content) => node.copyWith(
          args: [
            for (final (i, arg) in args.indexed)
              i == 0 && arg == from && mediaMarkKeys.contains(key) ? to : arg,
          ],
          content: content == null ? null : walk(content),
        ),
        _ => node,
      },
  ];
  return writeContent(walk(parseContent(source).nodes));
}

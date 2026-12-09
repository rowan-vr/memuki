import 'content_node.dart';
import 'content_parser.dart';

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

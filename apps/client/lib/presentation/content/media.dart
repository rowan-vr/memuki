import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../domain/content/content_node.dart';
import '../../domain/ids.dart';
import '../../domain/media_asset.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/media/media_store.dart';
import '../../storage/providers.dart';
import '../components/icons.dart';
import '../components/notice.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

/// A media file and its bytes.
typedef MediaFile = ({MediaAsset asset, Uint8List bytes});

/// The file of a collection that content names, or null when the collection
/// has no file of that name or its bytes are missing.
final mediaFileProvider = FutureProvider.autoDispose
    .family<MediaFile?, (CollectionId, String)>((ref, key) async {
      final (collection, name) = key;
      final media = ref.watch(mediaRepositoryProvider);
      final asset = await media.mediaNamed(collection, name);
      if (asset == null) return null;
      final bytes = BytesBuilder(copy: false);
      try {
        await for (final chunk in media.read(collection, asset.hash)) {
          bytes.add(chunk);
        }
      } on MediaFileNotFoundException {
        return null;
      }
      return (asset: asset, bytes: bytes.takeBytes());
    });

/// The names of the sounds in [nodes], in order.
List<String> audioNames(List<ContentNode> nodes) => [
  for (final node in nodes)
    if (node is MarkNode) ...[
      if (node.key == 'audio') ?node.args.firstOrNull,
      ...audioNames(node.content ?? const []),
    ],
];

/// What is playing, and the sounds that could not be played.
typedef AudioState = ({String? playing, Set<String> failed});

final audioPlaybackProvider = NotifierProvider<AudioPlayback, AudioState>(
  AudioPlayback.new,
);

/// Plays the sounds content names, one at a time: playing new ones stops
/// what is playing.
class AudioPlayback extends Notifier<AudioState> {
  AudioPlayer? _player;
  StreamSubscription<void>? _events;

  /// Completes when the sound playing ends or is stopped.
  Completer<void>? _done;

  /// Increased by each play and stop, so an older run of sounds stops.
  int _run = 0;

  @override
  AudioState build() {
    ref.onDispose(() {
      _events?.cancel();
      _player?.dispose();
    });
    return (playing: null, failed: const {});
  }

  /// Plays [names] of [collection] one after another. Missing files are
  /// skipped.
  Future<void> play(CollectionId collection, List<String> names) async {
    // No player until there is something to play.
    if (names.isEmpty) return stop();
    final run = ++_run;
    _finish();
    final player = _player ??= AudioPlayer();
    // Decoding fails here, after play has returned, such as for a format
    // the system can't play.
    _events ??= player.eventStream.listen((event) {
      if (event.eventType == AudioEventType.complete) _finish();
    }, onError: (Object _) => _fail());
    await player.stop();
    for (final name in names) {
      if (run != _run) return;
      final file = await ref.read(mediaFileProvider((collection, name)).future);
      if (!ref.mounted) return;
      if (file == null || run != _run) continue;
      // The system player would open a window of its own for a video.
      if (!file.asset.mimeType.startsWith('audio/')) {
        state = (playing: null, failed: {...state.failed, name});
        continue;
      }
      state = (playing: name, failed: state.failed);
      final done = _done = Completer<void>();
      try {
        // shortcut: on iOS, macOS and Linux audioplayers copies the bytes to
        // a temp file; play from the store's own file if that shows up.
        await player.play(
          BytesSource(file.bytes, mimeType: file.asset.mimeType),
        );
        await done.future;
      } on Object {
        state = (playing: null, failed: {...state.failed, name});
      }
    }
    if (ref.mounted && run == _run) {
      state = (playing: null, failed: state.failed);
    }
  }

  Future<void> stop() async {
    _run++;
    _finish();
    // Screens stop playback as they go, which can be after the app has.
    if (!ref.mounted) return;
    state = (playing: null, failed: state.failed);
    await _player?.stop();
  }

  /// Marks the sound playing as failed, and goes on to the next.
  void _fail() {
    if (state.playing case final name?) {
      state = (playing: null, failed: {...state.failed, name});
    }
    _finish();
  }

  void _finish() {
    if (_done case final done? when !done.isCompleted) done.complete();
  }
}

/// The collection content is shown from.
CollectionId? _collection(WidgetRef ref, BuildContext context) =>
    ref.watch(activeCollectionProvider(AppLocalizations.of(context))).value;

/// A button that plays the sound [name], in a line of text of [size].
class AudioButton extends ConsumerWidget {
  const AudioButton(this.name, {super.key, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final collection = _collection(ref, context);
    if (collection == null) return SizedBox.square(dimension: size * 1.6);
    final file = ref.watch(mediaFileProvider((collection, name)));
    final audio = ref.watch(audioPlaybackProvider);
    if (file case AsyncData(value: null) || AsyncError()) {
      return MediaProblem(name, l10n.mediaMissing);
    }
    if (audio.failed.contains(name)) {
      return MediaProblem(name, l10n.mediaUnplayable);
    }
    final playing = audio.playing == name;
    final colors = context.colors;
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      semanticLabel: playing ? l10n.mediaStop(name) : l10n.mediaPlay(name),
      borderRadius: radius,
      onPressed: file.hasValue
          ? () {
              final playback = ref.read(audioPlaybackProvider.notifier);
              playing ? playback.stop() : playback.play(collection, [name]);
            }
          : null,
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        width: size * 1.6,
        height: size * 1.6,
        decoration: BoxDecoration(
          color: playing
              ? colors.accent.soft
              : state.pressed
              ? colors.border
              : state.hovered
              ? colors.surfaceSunken
              : null,
          borderRadius: radius,
        ),
        child: Icon(
          playing ? MemukiIcons.audioStop : MemukiIcons.audio,
          size: size * (playing ? 0.9 : 1.1),
          color: playing ? colors.accent.onSoft : colors.textMuted,
        ),
      ),
    );
  }
}

/// The picture [name], as wide as it fits and no taller than a card can
/// show, described by [alt] for screen readers.
class MediaImage extends ConsumerWidget {
  const MediaImage(this.name, {super.key, this.alt});

  final String name;
  final String? alt;

  static const _maxHeight = 320.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final collection = _collection(ref, context);
    final file = collection == null
        ? null
        : ref.watch(mediaFileProvider((collection, name)));
    final problem = Center(child: MediaProblem(name, l10n.mediaMissing));
    return switch (file) {
      AsyncData(value: final file?) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _maxHeight),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Image.memory(
              file.bytes,
              fit: BoxFit.contain,
              semanticLabel: alt ?? name,
              gaplessPlayback: true,
              errorBuilder: (context, _, _) =>
                  MediaProblem(name, l10n.mediaUnreadable),
            ),
          ),
        ),
      ),
      AsyncData() || AsyncError() => problem,
      _ => const SizedBox(height: _maxHeight / 4),
    };
  }
}

/// Why the file [name] cannot be shown or played, small and muted.
class MediaProblem extends StatelessWidget {
  const MediaProblem(this.name, this.reason, {super.key});

  final String name;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = context.type.caption.copyWith(color: colors.textMuted);
    return Semantics(
      container: true,
      label: '$name: $reason',
      child: ExcludeSemantics(
        child: Tooltip(
          message: '$name: $reason',
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: Spacing.xs / 2,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceSunken,
              borderRadius: BorderRadius.circular(Radii.xs),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  MemukiIcons.warning,
                  size: style.fontSize! * 1.1,
                  color: colors.danger,
                ),
                const SizedBox(width: Spacing.xs),
                Flexible(
                  child: Text(
                    '$name · $reason',
                    style: style,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The kinds of file that can be added, by extension.
const _pickable = [
  'png', 'jpg', 'jpeg', 'gif', 'webp', 'svg', //
  'mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav', 'flac', //
  'mp4', 'm4v', 'mov', 'webm', 'mkv',
];

/// Lets the user pick pictures, sounds, and videos, adds them to the active
/// collection, and returns a mark for each: `image`, `audio`, or `video`, by its
/// name in the collection. Files that cannot be added are reported and
/// left out.
///
/// Picking can take focus away and so take [context] down, so everything
/// it gives is read first.
Future<List<MarkNode>> pickMedia(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: _pickable,
  );
  if (files.isEmpty) return const [];
  final collection = await container.read(
    activeCollectionProvider(l10n).future,
  );
  final media = container.read(mediaRepositoryProvider);
  final marks = <MarkNode>[];
  for (final file in files) {
    try {
      final asset = await media.addMedia(
        collection,
        file.readAsByteStream(),
        name: file.name,
      );
      final key = asset.mimeType.startsWith('image/')
          ? 'image'
          : asset.mimeType.startsWith('audio/')
          ? 'audio'
          : asset.mimeType.startsWith('video/')
          ? 'video'
          : null;
      if (key == null) throw FormatException('Not media', asset.mimeType);
      marks.add(
        ContentNode.mark(key, args: [asset.originalName ?? file.name])
            as MarkNode,
      );
    } on Object {
      if (messenger.mounted) {
        showNotice(
          messenger.context,
          l10n.editorAddMediaFailed(file.name),
          messenger: messenger,
        );
      }
    }
  }
  // A name that was missing may now have a file.
  container.invalidate(mediaFileProvider);
  return marks;
}

/// A media mark while editing: its kind's icon and its file's name, tinted,
/// or marked as missing when the collection has no such file.
class MediaChip extends ConsumerWidget {
  const MediaChip(this.mark, {super.key});

  final MarkNode mark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final name = mark.args.firstOrNull ?? '';
    final collection = _collection(ref, context);
    final file = collection == null
        ? null
        : ref.watch(mediaFileProvider((collection, name)));
    final missing = file is AsyncData<MediaFile?> && file.value == null;
    final tone = colors.accent;
    final style = context.type.caption.copyWith(
      color: missing ? colors.danger : tone.onSoft,
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.xs - 1,
      ),
      decoration: BoxDecoration(
        color: missing ? colors.surfaceRaised : tone.soft,
        border: missing ? Border.all(color: colors.danger) : null,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            missing
                ? MemukiIcons.warning
                : switch (mark.key) {
                    'image' => MemukiIcons.image,
                    'video' => MemukiIcons.video,
                    _ => MemukiIcons.audio,
                  },
            size: style.fontSize! * 1.2,
            color: style.color,
          ),
          const SizedBox(width: Spacing.xs),
          Text(name, style: style),
        ],
      ),
    );
  }
}

/// Whether videos under it start playing, muted, as they are shown. Off
/// unless a screen asks for it, so previews and editors stay still.
class MediaAutoplay extends InheritedWidget {
  const MediaAutoplay({
    super.key,
    required this.autoplay,
    required super.child,
  });

  final bool autoplay;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MediaAutoplay>()?.autoplay ??
      false;

  @override
  bool updateShouldNotify(MediaAutoplay old) => old.autoplay != autoplay;
}

/// The video [name] with its controls: play and pause, a bar to seek, and
/// sound on and off. Under [MediaAutoplay] it starts muted.
class MediaVideo extends ConsumerStatefulWidget {
  const MediaVideo(this.name, {super.key});

  final String name;

  @override
  ConsumerState<MediaVideo> createState() => _MediaVideoState();
}

class _MediaVideoState extends ConsumerState<MediaVideo> {
  VideoPlayerController? _controller;
  ContentHash? _loaded;
  var _failed = false;

  static const _maxHeight = 320.0;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open(MediaFile file, {required bool autoplay}) async {
    if (_loaded == file.asset.hash) return;
    _loaded = file.asset.hash;
    final previous = _controller;
    _controller = null;
    await previous?.dispose();
    try {
      final controller = VideoPlayerController.file(await _localFile(file));
      await controller.initialize();
      if (!mounted || _loaded != file.asset.hash) {
        await controller.dispose();
        return;
      }
      if (autoplay) {
        await controller.setVolume(0);
        await controller.play();
      }
      setState(() => _controller = controller);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// [file] on disk, as video_player plays files rather than bytes.
  // shortcut: copies the bytes to the temp folder once per file and never
  // cleans up; give the media store a path to its own files when that
  // matters, and a blob URL on web, which has no files.
  static Future<File> _localFile(MediaFile file) async {
    final dir = Directory(
      p.join((await getTemporaryDirectory()).path, 'memuki-media'),
    );
    final out = File(
      p.join(
        dir.path,
        '${file.asset.hash.value}${p.extension(file.asset.originalName ?? '')}',
      ),
    );
    if (!out.existsSync()) {
      await dir.create(recursive: true);
      await out.writeAsBytes(file.bytes, flush: true);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = _collection(ref, context);
    final file = collection == null
        ? null
        : ref.watch(mediaFileProvider((collection, widget.name)));
    final problem = switch (file) {
      AsyncData(value: null) || AsyncError() => l10n.mediaMissing,
      _ when _failed => l10n.mediaUnplayable,
      _ => null,
    };
    if (problem != null) {
      return Center(child: MediaProblem(widget.name, problem));
    }
    if (file case AsyncData(value: final file?)) {
      unawaited(_open(file, autoplay: MediaAutoplay.of(context)));
    }
    final controller = _controller;
    if (controller == null) return const SizedBox(height: _maxHeight / 4);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _maxHeight),
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                VideoPlayer(controller),
                _VideoControls(controller, name: widget.name),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Play and pause, the position to seek in, and sound on and off, along the
/// bottom of a video.
class _VideoControls extends StatelessWidget {
  const _VideoControls(this.controller, {required this.name});

  final VideoPlayerController controller;
  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final playing = value.isPlaying;
        final muted = value.volume == 0;
        return Container(
          color: Colors.black54,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
          child: Row(
            children: [
              _VideoButton(
                icon: playing ? MemukiIcons.pause : MemukiIcons.study,
                label: playing ? l10n.mediaPause(name) : l10n.mediaPlay(name),
                onPressed: () {
                  if (playing) {
                    controller.pause();
                  } else {
                    if (value.position >= value.duration) {
                      controller.seekTo(Duration.zero);
                    }
                    controller.play();
                  }
                },
              ),
              Expanded(
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                  colors: VideoProgressColors(
                    playedColor: colors.accent.base,
                    bufferedColor: Colors.white38,
                    backgroundColor: Colors.white24,
                  ),
                ),
              ),
              _VideoButton(
                icon: muted ? MemukiIcons.muted : MemukiIcons.audio,
                label: muted ? l10n.mediaUnmute : l10n.mediaMute,
                onPressed: () => controller.setVolume(muted ? 1 : 0),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VideoButton extends StatelessWidget {
  const _VideoButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    semanticLabel: label,
    borderRadius: BorderRadius.circular(Radii.sm),
    onPressed: onPressed,
    builder: (context, state) => Padding(
      padding: const EdgeInsets.all(Spacing.sm),
      child: Icon(
        icon,
        size: 18,
        color: state.hovered ? Colors.white : Colors.white70,
      ),
    ),
  );
}

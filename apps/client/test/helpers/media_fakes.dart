import 'dart:async';
import 'dart:io';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Plays nothing, records what it is asked to play, and ends or fails a
/// sound when told to.
class FakeAudioPlatform extends AudioplayersPlatformInterface {
  final _events = <String, StreamController<AudioEvent>>{};

  /// The bytes of each sound set, in order.
  final sources = <Uint8List>[];

  /// How many times playing was started, and stopped.
  var resumed = 0;
  var stopped = 0;

  StreamController<AudioEvent> _player(String id) =>
      _events.putIfAbsent(id, StreamController.broadcast);

  /// Ends the sound playing.
  void complete() {
    for (final events in _events.values) {
      events.add(const AudioEvent(eventType: AudioEventType.complete));
    }
  }

  /// Fails the sound playing, as when the system can't decode it.
  void fail() {
    for (final events in _events.values) {
      events.addError(PlatformException(code: 'LinuxAudioError'));
    }
  }

  @override
  Future<void> create(String playerId) async => _player(playerId);

  @override
  Stream<AudioEvent> getEventStream(String playerId) =>
      _player(playerId).stream;

  @override
  Future<void> setSourceBytes(
    String playerId,
    Uint8List bytes, {
    String? mimeType,
  }) async {
    sources.add(bytes);
    _player(playerId).add(
      const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true),
    );
  }

  @override
  Future<void> resume(String playerId) async => resumed++;

  @override
  Future<void> stop(String playerId) async => stopped++;

  @override
  Future<int?> getDuration(String playerId) async => null;

  @override
  Future<int?> getCurrentPosition(String playerId) async => null;

  @override
  Future<void> dispose(String playerId) async {
    await _events.remove(playerId)?.close();
  }

  // The settings audioplayers passes on, such as the volume, do nothing.
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class FakeGlobalAudioPlatform extends GlobalAudioplayersPlatformInterface {
  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// Plays videos of [size] and [duration] that show as an empty box, and
/// records what it is asked to do.
class FakeVideoPlatform extends VideoPlayerPlatform {
  FakeVideoPlatform({
    this.size = const Size(640, 360),
    this.duration = const Duration(seconds: 5),
    this.fails = false,
  });

  final Size size;
  final Duration duration;

  /// Whether opening a video fails, as for a format that can't be played.
  final bool fails;

  final calls = <String>[];
  final volumes = <double>[];
  var _next = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    calls.add('create ${dataSource.uri}');
    return _next++;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => fails
      ? Stream.error(PlatformException(code: 'VideoError', message: 'no'))
      : Stream.value(
          VideoEvent(
            eventType: VideoEventType.initialized,
            size: size,
            duration: duration,
          ),
        );

  @override
  Future<void> play(int playerId) async => calls.add('play');

  @override
  Future<void> pause(int playerId) async => calls.add('pause');

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      volumes.add(volume);

  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      calls.add('seek $position');

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Widget buildView(int playerId) => const SizedBox.expand();

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> dispose(int playerId) async {}
}

/// Keeps temporary files, and app support files, in [root].
class FakePathProvider extends PathProviderPlatform {
  FakePathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getTemporaryPath() async => root.path;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

/// Picks [files] each time, or nothing when empty, and [directory] when a
/// folder is asked for.
class FakeFilePicker extends FilePickerPlatform {
  FakeFilePicker(this.files, {this.directory});

  final List<FakeFile> files;
  final String? directory;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => directory;

  /// The extensions offered by the last pick.
  List<String>? offered;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    offered = allowedExtensions;
    return files;
  }
}

/// A picked file named [name], holding [bytes].
final class FakeFile extends PlatformFile {
  FakeFile(this.name, List<int> bytes, {this.path})
    : bytes = Uint8List.fromList(bytes);

  @override
  final String name;

  /// Where the file is on disk, for code that opens it by path.
  @override
  final String? path;
  final Uint8List bytes;

  @override
  Uri get uri => Uri.parse('memory:$name');

  @override
  Never get xFile => throw UnsupportedError('Read the bytes instead');

  @override
  int? lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

/// The smallest PNG: one transparent pixel.
const onePixelPng = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

/// The first bytes of an MP3 file with an ID3 tag, enough to be taken for
/// one.
const mp3Header = [0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00];

import 'dart:io';

import 'package:audioplayers/audioplayers.dart' show AudioLogLevel, AudioLogger;
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/content/content_node.dart';
import 'package:memuki/domain/content/content_parser.dart';
import 'package:memuki/domain/content/content_writer.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/pressable.dart';
import 'package:memuki/presentation/content/content_view.dart';
import 'package:memuki/presentation/content/field_controller.dart';
import 'package:memuki/presentation/content/field_editor.dart';
import 'package:memuki/presentation/content/media.dart';
import 'package:memuki/presentation/theme/app_theme.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/providers.dart';
import 'package:memuki/storage/repositories/media_repository.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../helpers/media_fakes.dart';
import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late IoMediaStore store;
  late MediaRepository media;
  late CollectionId collection;
  late FakeAudioPlatform audio;
  late Directory temp;

  setUp(() async {
    // A new one each test: audioplayers initializes again for a new one,
    // instead of awaiting a future of an earlier test's zone.
    GlobalAudioplayersPlatformInterface.instance = FakeGlobalAudioPlatform();
    audio = FakeAudioPlatform();
    AudioplayersPlatformInterface.instance = audio;
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('memuki_media_widgets');
    store = await IoMediaStore.open(Directory('${temp.path}/store'));
    PathProviderPlatform.instance = FakePathProvider(temp);
    media = MediaRepository(db, store);
    collection = (await Repositories(db).seedCollection()).id;
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  Future<void> add(WidgetTester tester, String name, List<int> bytes) =>
      tester.runAsync(
        () => media.addMedia(collection, Stream.value(bytes), name: name),
      );

  /// Lets files load in between frames.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
  }

  /// Pumps until [finder] matches, for widgets that wait on real file I/O,
  /// which can outlast [settle] on a busy machine. Gives up after 5 s.
  Future<Finder> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 250 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    return finder;
  }

  /// A test that ends by taking the widgets down, so nothing is left
  /// loading or playing when it ends, even when it fails.
  void mediaTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      });

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          mediaStoreProvider.overrideWithValue(store),
          devicePreferencesProvider.overrideWithValue(
            MemoryDevicePreferences(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Center(child: child)),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> show(WidgetTester tester, String source) =>
      pump(tester, ContentView(parseContent(source).nodes));

  /// The button labelled [label]. Inside text its semantics join the
  /// text's, so it is found by its widget.
  Finder labelled(String label) =>
      find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(await waitFor(tester, labelled(label)));
    await settle(tester);
  }

  AudioPlayback playback(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold)))
          .read(audioPlaybackProvider.notifier);

  test('audio names are found in order, inside other marks too', () {
    expect(
      audioNames(
        parseContent('{audio a.mp3}{sense | {audio b.mp3}}{audio}{image c.png}')
            .nodes,
      ),
      ['a.mp3', 'b.mp3'],
    );
  });

  group('audio', () {
    mediaTest('plays from its button, then stops', (tester) async {
      await add(tester, 'chime.mp3', mp3Header);
      await show(tester, 'neko {audio chime.mp3}');

      await tap(tester, 'Play chime.mp3');
      expect(audio.sources.single, mp3Header);
      expect(audio.resumed, 1);
      expect(labelled('Stop chime.mp3'), findsOneWidget);

      await tap(tester, 'Stop chime.mp3');
      expect(audio.stopped, greaterThan(0));
      expect(labelled('Play chime.mp3'), findsOneWidget);
    });

    mediaTest('plays several one after another, skipping missing ones', (
      tester,
    ) async {
      await add(tester, 'a.mp3', [...mp3Header, 1]);
      await add(tester, 'b.mp3', [...mp3Header, 2]);
      await show(tester, '{audio a.mp3}{audio b.mp3}');

      final play = playback(tester)
          .play(collection, ['a.mp3', 'gone.mp3', 'b.mp3']);
      await settle(tester);
      expect(labelled('Stop a.mp3'), findsOneWidget);
      audio.complete();
      await settle(tester);
      expect(labelled('Stop b.mp3'), findsOneWidget);
      audio.complete();
      await settle(tester);
      await tester.runAsync(() => play);
      expect(audio.sources.map((s) => s.last), [1, 2]);
      expect(labelled('Play b.mp3'), findsOneWidget);
    });

    mediaTest('says when a sound cannot be played', (tester) async {
      // The player logs the failure it is made to have; keep the output clean.
      final level = AudioLogger.logLevel;
      AudioLogger.logLevel = AudioLogLevel.none;
      addTearDown(() => AudioLogger.logLevel = level);
      await add(tester, 'chime.mp3', mp3Header);
      await show(tester, '{audio chime.mp3}');

      await tap(tester, 'Play chime.mp3');
      audio.fail();
      await settle(tester);
      expect(
        await waitFor(tester, find.text("chime.mp3 · can't play")),
        findsOneWidget,
      );
    });

    mediaTest('does not play a file that is not a sound', (tester) async {
      await add(tester, 'kanji.png', onePixelPng);
      await show(tester, '{audio kanji.png}');

      await tap(tester, 'Play kanji.png');
      expect(audio.sources, isEmpty);
      expect(
        await waitFor(tester, find.text("kanji.png · can't play")),
        findsOneWidget,
      );
    });

    mediaTest('says when the file is missing', (tester) async {
      await show(tester, '{audio gone.mp3}');
      expect(
        await waitFor(tester, find.text('gone.mp3 · missing')),
        findsOneWidget,
      );
    });

    mediaTest('plays nothing for an empty list', (tester) async {
      await show(tester, 'neko');
      await tester.runAsync(() => playback(tester).play(collection, []));
      expect(audio.sources, isEmpty);
    });
  });

  group('images', () {
    mediaTest('show the picture, described for screen readers', (tester) async {
      await add(tester, 'kanji.png', onePixelPng);
      await show(tester, '{image kanji.png alt="A kanji"}');
      expect(tester.widget<Image>(find.byType(Image)).semanticLabel, 'A kanji');
    });

    mediaTest('say when the file is missing', (tester) async {
      await show(tester, '{image gone.png}');
      expect(
        await waitFor(tester, find.text('gone.png · missing')),
        findsOneWidget,
      );
    });

    mediaTest('say when the file is not a picture', (tester) async {
      await add(tester, 'broken.png', [1, 2, 3, 4]);
      await show(tester, '{image broken.png}');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(
        await waitFor(tester, find.text("broken.png · can't show")),
        findsOneWidget,
      );
    });
  });

  group('videos', () {
    late FakeVideoPlatform video;

    void useVideo({bool fails = false}) =>
        VideoPlayerPlatform.instance = video = FakeVideoPlatform(fails: fails);

    mediaTest('autoplay muted, with controls to pause and unmute', (
      tester,
    ) async {
      useVideo();
      await add(tester, 'clip.mp4', [0, 1, 2]);
      await pump(
        tester,
        MediaAutoplay(
          autoplay: true,
          child: ContentView(parseContent('{video clip.mp4}').nodes),
        ),
      );
      await waitFor(tester, labelled('Unmute'));
      expect(video.calls, contains('play'));
      expect(video.volumes.last, 0);
      expect(
        video.calls.first,
        endsWith('${ContentHash.of([0, 1, 2]).value}.mp4'),
        reason: 'played from a copy of the file',
      );

      await tap(tester, 'Unmute');
      expect(video.volumes.last, 1);
      await tap(tester, 'Pause clip.mp4');
      expect(video.calls.last, 'pause');
    });

    mediaTest('stay still until played', (tester) async {
      useVideo();
      await add(tester, 'clip.mp4', [0, 1, 2]);
      await show(tester, '{video clip.mp4}');
      expect(video.calls, isNot(contains('play')));

      await tap(tester, 'Play clip.mp4');
      expect(video.calls.last, 'play');
    });

    mediaTest('say when a video cannot be played', (tester) async {
      useVideo(fails: true);
      await add(tester, 'clip.mp4', [0, 1, 2]);
      await show(tester, '{video clip.mp4}');
      expect(
        await waitFor(tester, find.text("clip.mp4 · can't play")),
        findsOneWidget,
      );
    });

    mediaTest('say when the file is missing', (tester) async {
      useVideo();
      await show(tester, '{video gone.mp4}');
      expect(
        await waitFor(tester, find.text('gone.mp4 · missing')),
        findsOneWidget,
      );
    });
  });

  group('while editing', () {
    mediaTest('media marks are chips by kind, marked when missing', (
      tester,
    ) async {
      await add(tester, 'clip.mp4', [0, 1, 2]);
      await pump(
        tester,
        const Column(
          children: [
            MediaChip(MarkNode('video', args: ['clip.mp4'])),
            MediaChip(MarkNode('audio', args: ['gone.mp3'])),
          ],
        ),
      );
      expect(find.byIcon(MemukiIcons.video), findsOneWidget);
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(find.byIcon(MemukiIcons.warning), findsOneWidget);
    });

    mediaTest('picked files go in at the cursor, by kind', (tester) async {
      final picker = FakeFilePicker([
        FakeFile('kanji.png', onePixelPng),
        FakeFile('chime.mp3', mp3Header),
        FakeFile('clip.mp4', [0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70]),
        FakeFile('notes.txt', [0x61]),
      ]);
      FilePickerPlatform.instance = picker;
      final field = FieldController(parseContent('猫').nodes);
      addTearDown(field.dispose);
      await pump(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: FieldEditor(controller: field, toolsOnFocus: true),
        ),
      );
      await tester.tap(find.byType(TextField).first);
      await tester.pump();

      await tester.tap(find.byTooltip('Add picture, sound, or video'));
      // Each file is stored before the next.
      for (var i = 0; i < 4; i++) {
        await settle(tester);
      }
      expect(picker.offered, containsAll(['png', 'mp3', 'mp4', 'webm']));
      expect(
        writeContent(field.nodes),
        '猫{image kanji.png}{audio chime.mp3}{video clip.mp4}',
      );
      expect(find.text("Couldn't add notes.txt"), findsOneWidget);
      expect(
        (await tester.runAsync(() => media.mediaNamed(collection, 'clip.mp4')))!
            .mimeType,
        'video/mp4',
      );
    });

    mediaTest('picking nothing changes nothing', (tester) async {
      FilePickerPlatform.instance = FakeFilePicker([]);
      final field = FieldController(parseContent('猫').nodes);
      addTearDown(field.dispose);
      await pump(tester, FieldEditor(controller: field));
      await tester.tap(find.byTooltip('Add picture, sound, or video'));
      await settle(tester);
      expect(writeContent(field.nodes), '猫');
    });
  });
}

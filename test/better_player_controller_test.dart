// ignore_for_file: unawaited_futures, cascade_invocations

import 'dart:async';
import 'dart:io';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/video_player/video_player_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'better_player_mock_controller.dart';
import 'better_player_test_utils.dart';
import 'mock_method_channel.dart';
import 'mock_video_player_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final MockMethodChannel mockMethodChannel = MockMethodChannel();

  group('BetterPlayerController tests', () {
    setUp(
      () => {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          mockMethodChannel.channel,
          mockMethodChannel.handle,
        ),
      },
    );

    test('Create controller without data source', () {
      final BetterPlayerMockController betterPlayerMockController = BetterPlayerMockController(
        const BetterPlayerConfiguration(),
      );
      expect(betterPlayerMockController.betterPlayerDataSource, null);
      expect(betterPlayerMockController.videoPlayerController, null);
    });

    test('picture in picture the platform opens gets the full-screen, controls-free layout', () async {
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());
      final events = <BetterPlayerEventType?>[];
      controller.addEventsListener((event) => events.add(event.betterPlayerEventType));
      try {
        await controller.setupDataSource(BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl));
        final video = controller.videoPlayerController!;
        expect(controller.isFullScreen, isFalse);

        video.handleEventForTesting(VideoEvent(eventType: VideoEventType.pipStart, key: null));
        expect(controller.isFullScreen, isTrue);
        expect(controller.controlsEnabled, isFalse);
        expect(events, contains(BetterPlayerEventType.pipStart));

        video.handleEventForTesting(VideoEvent(eventType: VideoEventType.pipStop, key: null));
        expect(controller.isFullScreen, isFalse);
        expect(controller.controlsEnabled, isTrue);
        expect(events, contains(BetterPlayerEventType.pipStop));
      } finally {
        controller.dispose();
      }
    });

    test('auto picture in picture reaches the platform once the player exists', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        mockMethodChannel.channel,
        (call) {
          calls.add(call);
          return mockMethodChannel.handle(call);
        },
      );
      List<Object?> requested() => calls
          .where((call) => call.method == 'setAutoPictureInPicture')
          .map((call) => (call.arguments as Map<Object?, Object?>)['enabled'])
          .toList();
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());
      try {
        await controller.setAutoPictureInPicture(true);
        expect(requested(), isEmpty);

        await controller.setupDataSource(BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl));
        await Future<void>.delayed(Duration.zero);
        expect(requested(), <Object?>[true]);

        await controller.setAutoPictureInPicture(false);
        expect(requested(), <Object?>[true, false]);
      } finally {
        controller.dispose();
      }
    });

    test('pausing for unplugged headphones is asked of the platform only when configured', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        mockMethodChannel.channel,
        (call) {
          calls.add(call);
          return mockMethodChannel.handle(call);
        },
      );
      for (final configured in <bool>[false, true]) {
        calls.clear();
        final controller = BetterPlayerMockController(
          const BetterPlayerConfiguration().copyWith(pauseOnAudioBecomingNoisy: configured),
        );
        await controller.setupDataSource(BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl));
        await Future<void>.delayed(Duration.zero);
        final asked = calls.where((call) => call.method == 'setPauseOnAudioBecomingNoisy');
        expect(asked.map((call) => (call.arguments as Map<Object?, Object?>)['enabled']), <Object?>[
          if (configured) true,
        ]);
        controller.dispose();
      }
    });

    test('a pause the platform made by itself shows as paused and is announced', () async {
      final video = MockVideoPlayerController();
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration())..videoPlayerController = video;
      final events = <BetterPlayerEventType>[];
      controller.addEventsListener((event) => events.add(event.betterPlayerEventType));
      try {
        await controller.setupDataSource(BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl));
        await controller.play();
        events.clear();
        video.emit(VideoEvent(eventType: VideoEventType.pause, key: null));
        await Future<void>.delayed(Duration.zero);
        expect(video.value.isPlaying, isFalse);
        expect(events, contains(BetterPlayerEventType.pause));
      } finally {
        controller.dispose();
      }
    });

    test('Setup data source in controller', () async {
      final BetterPlayerMockController betterPlayerMockController = BetterPlayerMockController(
        const BetterPlayerConfiguration(),
      );
      await betterPlayerMockController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
      );
      expect(betterPlayerMockController.betterPlayerDataSource != null, true);
      expect(betterPlayerMockController.videoPlayerController != null, true);
    });

    test('forwards the native pre-roll transition event', () async {
      final videoController = MockVideoPlayerController();
      final controller = BetterPlayerTestUtils.setupBetterPlayerMockController(controller: videoController);
      final events = <BetterPlayerEvent>[];
      controller.addEventsListener(events.add);

      try {
        await controller.setupDataSource(BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl));
        videoController.videoEventStreamController.add(VideoEvent(eventType: VideoEventType.preRollEnded, key: null));
        await Future<void>.delayed(Duration.zero);

        expect(events.any((event) => event.betterPlayerEventType == BetterPlayerEventType.preRollEnded), isTrue);
      } finally {
        controller.dispose();
      }
    });

    test('initial default subtitle is ready when data source setup completes', () async {
      final subtitle = BetterPlayerSubtitlesSource(
        type: BetterPlayerSubtitlesSourceType.memory,
        selectedByDefault: true,
        content: '1\n00:00:00,000 --> 00:00:01,000\nFirst run\n\n',
      );
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());

      try {
        await controller.setupDataSource(
          BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl, subtitles: [subtitle]),
        );

        expect(controller.betterPlayerSubtitlesSource, same(subtitle));
        expect(controller.subtitlesLines.single.texts, ['First run']);
      } finally {
        controller.dispose();
      }
    });

    test('keeps a subtitle selected while adaptive tracks are loading', () async {
      final playlistResponse = Completer<void>();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await playlistResponse.future;
        request.response
          ..statusCode = HttpStatus.ok
          ..write('#EXTM3U\n');
        await request.response.close();
      });

      final subtitle = BetterPlayerSubtitlesSource(
        type: BetterPlayerSubtitlesSourceType.memory,
        name: 'English',
        content: 'WEBVTT\n\n00:00.000 --> 00:01.000\nHello',
      );
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());

      try {
        final setup = controller.setupDataSource(
          BetterPlayerDataSource.network(
            'http://${server.address.address}:${server.port}/master.m3u8',
            subtitles: [subtitle],
          ),
        );
        await controller.setupSubtitleSource(subtitle);

        playlistResponse.complete();
        await setup;

        expect(controller.betterPlayerSubtitlesSource, same(subtitle));
      } finally {
        if (!playlistResponse.isCompleted) playlistResponse.complete();
        await server.close(force: true);
        controller.dispose();
      }
    });

    test('ignores a stale subtitle response after selecting another track', () async {
      final stale = BetterPlayerSubtitlesSource(
        type: BetterPlayerSubtitlesSourceType.memory,
        content: '1\n00:00:00,000 --> 00:00:01,000\nOld\n\n',
      );
      final current = BetterPlayerSubtitlesSource(
        type: BetterPlayerSubtitlesSourceType.memory,
        content: '1\n00:00:00,000 --> 00:00:01,000\nCurrent\n\n',
      );
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());

      try {
        final staleLoad = controller.setupSubtitleSource(stale);
        await controller.setupSubtitleSource(current);
        await staleLoad;

        expect(controller.betterPlayerSubtitlesSource, same(current));
        expect(controller.subtitlesLines, hasLength(1));
        expect(controller.subtitlesLines.single.texts, ['Current']);
      } finally {
        controller.dispose();
      }
    });

    test('subtitle offset is observable and clamped to a safe range', () {
      final controller = BetterPlayerMockController(const BetterPlayerConfiguration());
      final observed = <Duration>[];
      controller.subtitleOffsetListenable.addListener(() => observed.add(controller.subtitleOffset));

      controller.setSubtitleOffset(const Duration(milliseconds: -1250));
      controller.setSubtitleOffset(const Duration(minutes: 2));

      expect(observed, <Duration>[const Duration(milliseconds: -1250), const Duration(minutes: 1)]);
      expect(controller.subtitleOffset, const Duration(minutes: 1));
      controller.dispose();
    });

    test('play should change isPlaying flag', () async {
      final BetterPlayerController betterPlayerController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerController.videoPlayerController = videoPlayerController;
      await Future.delayed(const Duration(seconds: 1), () {});
      betterPlayerController.play();
      expect(betterPlayerController.isPlaying(), true);
    });

    test('pause should change isPlaying flag', () async {
      final BetterPlayerController betterPlayerController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerController.videoPlayerController = videoPlayerController;
      await Future.delayed(const Duration(seconds: 1), () {});
      betterPlayerController.play();
      expect(betterPlayerController.isPlaying(), true);
      betterPlayerController.pause();
      expect(betterPlayerController.isPlaying(), false);
    });

    test('seekTo should change player position', () async {
      final BetterPlayerController betterPlayerController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      videoPlayerController.setDuration(const Duration(seconds: 100));
      betterPlayerController.videoPlayerController = videoPlayerController;
      betterPlayerController.seekTo(const Duration(seconds: 5));
      Duration? position = await betterPlayerController.videoPlayerController!.position;
      expect(position, const Duration(seconds: 5));
      betterPlayerController.seekTo(const Duration(seconds: 30));
      position = await betterPlayerController.videoPlayerController!.position;
      expect(position, const Duration(seconds: 30));
    });

    test('seekTo emits finished when seeking to or beyond the end', () async {
      final BetterPlayerController betterPlayerController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      videoPlayerController.setDuration(const Duration(seconds: 100));
      betterPlayerController.videoPlayerController = videoPlayerController;

      int seekEventCalls = 0;
      int finishEventCalls = 0;
      betterPlayerController.addEventsListener((event) {
        if (event.betterPlayerEventType == BetterPlayerEventType.seekTo) {
          seekEventCalls += 1;
        }
        if (event.betterPlayerEventType == BetterPlayerEventType.finished) {
          finishEventCalls += 1;
        }
      });
      await betterPlayerController.seekTo(const Duration(seconds: 5));
      expect(seekEventCalls, 1);

      await betterPlayerController.seekTo(const Duration(seconds: 100));
      expect(seekEventCalls, 2);
      expect(finishEventCalls, 1);

      await betterPlayerController.seekTo(const Duration(seconds: 150));
      expect(seekEventCalls, 3);
      expect(finishEventCalls, 2);
    });

    test('setup applies a resume position before autoplay', () async {
      final videoPlayerController = MockVideoPlayerController()..setDuration(const Duration(seconds: 100));
      final betterPlayerController = BetterPlayerMockController(const BetterPlayerConfiguration(autoPlay: true))
        ..videoPlayerController = videoPlayerController;

      await betterPlayerController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
        initialPosition: const Duration(seconds: 25),
      );

      expect(videoPlayerController.playbackOperations, <String>['seek:25000', 'play']);
    });

    test('setup does not issue a redundant zero seek after autoplay', () async {
      final videoPlayerController = MockVideoPlayerController()..setDuration(const Duration(seconds: 100));
      final betterPlayerController = BetterPlayerMockController(const BetterPlayerConfiguration(autoPlay: true))
        ..videoPlayerController = videoPlayerController;

      await betterPlayerController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
        initialPosition: Duration.zero,
      );

      expect(videoPlayerController.playbackOperations, <String>['play']);
    });

    test('pre-roll leaves the content start position to the native sequence', () async {
      final videoPlayerController = MockVideoPlayerController()..setDuration(const Duration(seconds: 100));
      final betterPlayerController = BetterPlayerMockController(
        const BetterPlayerConfiguration(autoPlay: true, startAt: Duration(seconds: 5)),
      )..videoPlayerController = videoPlayerController;

      await betterPlayerController.setupDataSourceWithPreRoll(
        preRollDataSource: BetterPlayerDataSource.network('https://example.com/pre-roll.mp4'),
        betterPlayerDataSource: BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
        contentStartPosition: const Duration(seconds: 25),
      );

      expect(videoPlayerController.lastContentStartPosition, const Duration(seconds: 25));
      expect(videoPlayerController.playbackOperations, <String>['play']);
    });

    test('full screen and auto play should work', () async {
      final BetterPlayerMockController betterPlayerMockController = BetterPlayerMockController(
        const BetterPlayerConfiguration(fullScreenByDefault: true, autoPlay: true),
      );
      betterPlayerMockController.videoPlayerController = MockVideoPlayerController();
      await betterPlayerMockController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
      );
      await Future.delayed(const Duration(seconds: 1), () {});
      expect(betterPlayerMockController.isFullScreen, true);
      expect(betterPlayerMockController.isPlaying(), true);
    });

    test('exitFullScreen should exit full screen', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController(controller: MockVideoPlayerController());
      expect(betterPlayerMockController.isFullScreen, false);
      betterPlayerMockController.exitFullScreen();
      expect(betterPlayerMockController.isFullScreen, false);
    });

    test('enterFullScreen should enter full screen', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      await betterPlayerMockController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
      );
      expect(betterPlayerMockController.isFullScreen, false);
      betterPlayerMockController.enterFullScreen();
      expect(betterPlayerMockController.isFullScreen, true);
    });

    test('toggleFullScreen should change full screen state', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      await betterPlayerMockController.setupDataSource(
        BetterPlayerDataSource.network(BetterPlayerTestUtils.forBiggerBlazesUrl),
      );

      expect(betterPlayerMockController.isFullScreen, false);
      betterPlayerMockController.toggleFullScreen();
      expect(betterPlayerMockController.isFullScreen, true);
      betterPlayerMockController.toggleFullScreen();
      expect(betterPlayerMockController.isFullScreen, false);
    });

    test('setLooping changes looping state', () async {
      final mockVideoPlayerController = MockVideoPlayerController();
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      mockVideoPlayerController.setNetworkDataSource(BetterPlayerTestUtils.bugBuckBunnyVideoUrl);

      betterPlayerMockController.videoPlayerController = mockVideoPlayerController;
      expect(mockVideoPlayerController.isLoopingState, false);
      betterPlayerMockController.setLooping(true);
      expect(mockVideoPlayerController.isLoopingState, true);
      betterPlayerMockController.setLooping(false);
      expect(mockVideoPlayerController.isLoopingState, false);
    });

    test('setControlsVisibility updates controlVisiblityStream', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      var showCalls = 0;
      var hideCalls = 0;
      betterPlayerMockController.controlsVisibilityStream.listen((event) {
        if (event) {
          showCalls += 1;
        } else {
          hideCalls += 1;
        }
      });
      betterPlayerMockController.setControlsVisibility(false);
      betterPlayerMockController.setControlsVisibility(false);
      betterPlayerMockController.setControlsVisibility(true);
      betterPlayerMockController.setControlsVisibility(true);
      betterPlayerMockController.setControlsVisibility(false);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(hideCalls, 3);
      expect(showCalls, 2);
    });

    test('setControlsEnabled updates values correctly', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      var hideCalls = 0;
      betterPlayerMockController.controlsVisibilityStream.listen((event) {
        hideCalls += 1;
      });
      betterPlayerMockController.setControlsEnabled(false);
      betterPlayerMockController.setControlsEnabled(false);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(hideCalls, 2);
      expect(betterPlayerMockController.controlsEnabled, false);
      betterPlayerMockController.setControlsEnabled(true);
      expect(betterPlayerMockController.controlsEnabled, true);
    });

    test('toggleControlsVisibility sends correct events', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      var controlsVisibleEventCount = 0;
      var controlsHiddenEventCount = 0;
      betterPlayerMockController.addEventsListener((event) {
        if (event.betterPlayerEventType == BetterPlayerEventType.controlsVisible) {
          controlsVisibleEventCount += 1;
        }
        if (event.betterPlayerEventType == BetterPlayerEventType.controlsHiddenEnd) {
          controlsHiddenEventCount += 1;
        }
      });
      betterPlayerMockController.toggleControlsVisibility(false);
      betterPlayerMockController.toggleControlsVisibility(true);
      betterPlayerMockController.toggleControlsVisibility(true);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(controlsVisibleEventCount, 2);
      expect(controlsHiddenEventCount, 1);
    });

    test('postEvent sends events to listeners', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();

      int firstEventCounter = 0;
      int secondEventCounter = 0;

      betterPlayerMockController.addEventsListener((event) {
        firstEventCounter++;
      });
      betterPlayerMockController.addEventsListener((event) {
        secondEventCounter++;
      });
      betterPlayerMockController.postEvent(BetterPlayerEvent(BetterPlayerEventType.play));
      betterPlayerMockController.postEvent(BetterPlayerEvent(BetterPlayerEventType.progress));

      betterPlayerMockController.postEvent(BetterPlayerEvent(BetterPlayerEventType.pause));
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(firstEventCounter, 3);
      expect(secondEventCounter, 3);
    });

    test('addEventsListener update list of event listener', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      betterPlayerMockController.addEventsListener((event) {});
      betterPlayerMockController.addEventsListener((event) {});
      expect(betterPlayerMockController.eventListeners.length, 2);
    });

    void dummyEventListener(BetterPlayerEvent event) {}

    test('removeEventsListener update list of event listener', () async {
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      betterPlayerMockController.addEventsListener(dummyEventListener);
      betterPlayerMockController.addEventsListener((event) {});
      expect(betterPlayerMockController.eventListeners.length, 2);
      betterPlayerMockController.removeEventsListener(dummyEventListener);
      expect(betterPlayerMockController.eventListeners.length, 1);
    });

    test('setVolume changes volume', () async {
      final mockVideoPlayerController = MockVideoPlayerController();
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      mockVideoPlayerController.setNetworkDataSource(BetterPlayerTestUtils.bugBuckBunnyVideoUrl);
      betterPlayerMockController.videoPlayerController = mockVideoPlayerController;
      betterPlayerMockController.setVolume(1);
      expect(mockVideoPlayerController.volume, 1.0);
      betterPlayerMockController.setVolume(0.5);
      expect(mockVideoPlayerController.volume, 0.5);
    });

    test('setVolume should send event', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerMockController.videoPlayerController = videoPlayerController;

      int setVolumeCalls = 0;
      betterPlayerMockController.addEventsListener((event) {
        if (event.betterPlayerEventType == BetterPlayerEventType.setVolume) {
          setVolumeCalls += 1;
        }
      });
      betterPlayerMockController.setVolume(1);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(setVolumeCalls, 1);
      betterPlayerMockController.setVolume(1);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(setVolumeCalls, 2);
    });

    test('setSpeed changes speed', () async {
      final mockVideoPlayerController = MockVideoPlayerController();
      final BetterPlayerMockController betterPlayerMockController =
          BetterPlayerTestUtils.setupBetterPlayerMockController();
      mockVideoPlayerController.setNetworkDataSource(BetterPlayerTestUtils.bugBuckBunnyVideoUrl);
      betterPlayerMockController.videoPlayerController = mockVideoPlayerController;
      betterPlayerMockController.setSpeed(1.1);
      expect(mockVideoPlayerController.speed, 1.1);
      betterPlayerMockController.setSpeed(0.5);
      expect(mockVideoPlayerController.speed, 0.5);
      expect(() => betterPlayerMockController.setSpeed(2.5), throwsA(isA<ArgumentError>()));
      expect(mockVideoPlayerController.speed, 0.5);
      expect(() => betterPlayerMockController.setSpeed(0), throwsA(isA<ArgumentError>()));
      expect(mockVideoPlayerController.speed, 0.5);
    });

    test('setSpeed should send event', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerMockController.videoPlayerController = videoPlayerController;

      int setSpeedCalls = 0;
      betterPlayerMockController.addEventsListener((event) {
        if (event.betterPlayerEventType == BetterPlayerEventType.setSpeed) {
          setSpeedCalls += 1;
        }
      });
      betterPlayerMockController.setSpeed(1.5);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(setSpeedCalls, 1);
      betterPlayerMockController.setSpeed(1);
      await Future.delayed(const Duration(milliseconds: 100), () {});
      expect(setSpeedCalls, 2);
    });

    test('isBuffering returns valid value', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerMockController.videoPlayerController = videoPlayerController;
      videoPlayerController.setBuffering(false);
      expect(betterPlayerMockController.isBuffering(), false);
      videoPlayerController.setBuffering(true);
      expect(betterPlayerMockController.isBuffering(), true);
    });

    test('isLiveStream returns valid value', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      expect(betterPlayerMockController.isLiveStream, throwsA(isA<StateError>()));
      betterPlayerMockController.setupDataSource(
        BetterPlayerDataSource(
          BetterPlayerDataSourceType.network,
          BetterPlayerTestUtils.forBiggerBlazesUrl,
          liveStream: true,
        ),
      );
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerMockController.videoPlayerController = videoPlayerController;
      expect(betterPlayerMockController.isLiveStream(), true);
    });

    test('isVideoInitalized returns valid value', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      expect(betterPlayerMockController.isVideoInitialized(), false);
      final videoPlayerController = BetterPlayerTestUtils.setupMockVideoPlayerControler();
      betterPlayerMockController.videoPlayerController = videoPlayerController;
      videoPlayerController.setDuration(const Duration(seconds: 1));
      expect(betterPlayerMockController.isVideoInitialized(), true);
    });

    test('startNextVideoTimer starts next video timer', () async {
      final BetterPlayerController betterPlayerMockController = BetterPlayerTestUtils.setupBetterPlayerMockController();
      int eventCount = 0;
      betterPlayerMockController.nextVideoTimeStream.listen((event) {
        eventCount += 1;
      });
      betterPlayerMockController.startNextVideoTimer();
      await Future.delayed(const Duration(milliseconds: 3000), () {});
      expect(eventCount, 3);
    });
  });
}

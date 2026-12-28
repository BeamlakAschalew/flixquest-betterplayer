import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'better_player_mock_controller.dart';
import 'mock_video_player_controller.dart';

void main() {
  for (final dismissWhileLoading in <bool>[false, true]) {
    testWidgets('subtitle selection shows progress${dismissWhileLoading ? ' without closing a reopened menu' : ''}', (
      tester,
    ) async {
      final controller = _DelayedSubtitleController();
      controller.videoPlayerController = MockVideoPlayerController();
      await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/video.mp4'));
      controller.betterPlayerSubtitlesSourceList.add(
        BetterPlayerSubtitlesSource(
          type: BetterPlayerSubtitlesSourceType.network,
          name: 'English',
          urls: ['https://example.com/en.srt'],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BetterPlayerTvControls(controller: controller, onControlsVisibilityChanged: (_) {}),
          ),
        ),
      );
      await tester.pump();
      final subtitleButton = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == 'Subtitles',
      );
      await tester.tap(subtitleButton);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();

      final progress = find.byKey(const Key('tv_subtitle_selection_progress'));
      expect(progress, findsOneWidget);
      expect(find.descendant(of: progress, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Better Player TV menu item 2');
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.tap(find.text('Off'));
      await tester.pump();
      expect(controller.selectionCount, 1);

      if (dismissWhileLoading) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(BetterPlayerTvMenu), findsNothing);
        await tester.tap(subtitleButton);
        await tester.pump(const Duration(milliseconds: 200));
      }

      controller.selection.complete(controller.betterPlayerSubtitlesSourceList.last);
      await tester.pumpAndSettle();
      expect(progress, findsNothing);
      expect(find.byType(BetterPlayerTvMenu), dismissWhileLoading ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('TV playback errors use the configured recovery view', (tester) async {
    String? receivedError;
    final video = MockVideoPlayerController();
    final controller = BetterPlayerMockController(
      BetterPlayerConfiguration(
        errorBuilder: (context, error) {
          receivedError = error;
          return const Center(child: Text('Choose another provider'));
        },
      ),
    );
    controller.videoPlayerController = video;
    await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/video.mp4'));
    video.value = VideoPlayerValue.erroneous('androidx.media3.exoplayer.ExoPlaybackException: Source error');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BetterPlayerTvControls(controller: controller, onControlsVisibilityChanged: (_) {}),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Choose another provider'), findsOneWidget);
    expect(receivedError, contains('ExoPlaybackException'));
    expect(find.text('Playback failed'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an app action with no use for now is left out', (tester) async {
    var useful = false;
    final videoController = MockVideoPlayerController();
    final controller = BetterPlayerMockController(
      BetterPlayerConfiguration(
        controlsConfiguration: BetterPlayerControlsConfiguration(
          showControlsOnInitialize: true,
          controlsHideTime: const Duration(minutes: 1),
          quickActions: [
            BetterPlayerOverflowMenuItem(Icons.swap_horiz, 'Switch provider', () {}),
            BetterPlayerOverflowMenuItem(Icons.hearing, 'Replay', () {}, isVisible: () => useful),
          ],
        ),
      ),
    );
    controller.videoPlayerController = videoController;
    await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/video.mp4'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BetterPlayerTvControls(
            controller: controller,
            controlsController: BetterPlayerTvControlsController(),
            onControlsVisibilityChanged: (_) {},
          ),
        ),
      ),
    );
    for (final (second, shown) in [false, true, false].indexed) {
      useful = shown;
      videoController.value = VideoPlayerValue(
        duration: const Duration(minutes: 2),
        position: Duration(seconds: second + 1),
        isPlaying: true,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byIcon(Icons.swap_horiz), findsOneWidget);
      expect(find.byIcon(Icons.hearing), shown ? findsOneWidget : findsNothing);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('remote navigation keeps every TV control visible', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final videoController = MockVideoPlayerController();
    final controller = BetterPlayerMockController(
      BetterPlayerConfiguration(
        controlsConfiguration: BetterPlayerControlsConfiguration(
          showControlsOnInitialize: true,
          controlsHideTime: const Duration(minutes: 1),
          enableSubtitles: true,
          enableAudioTracks: true,
          enableQualities: true,
          enableCrop: true,
          enableEpisodeSelection: true,
          onEpisodeListTap: () {},
          enableMovieRecommendations: true,
          onMovieRecommendationsTap: () {},
          quickActions: [BetterPlayerOverflowMenuItem(Icons.swap_horiz, 'Switch provider', () {})],
        ),
      ),
    );
    controller.videoPlayerController = videoController;
    final controlsController = BetterPlayerTvControlsController();
    await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/video.mp4'));
    videoController.value = VideoPlayerValue(duration: const Duration(minutes: 2), isPlaying: true);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BetterPlayerTvControls(
            controller: controller,
            controlsController: controlsController,
            onControlsVisibilityChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    controlsController.show();
    await tester.pump();
    // Playback first, then what the title offers, then the settings.
    const order = <String>[
      'rewind',
      'forward',
      'quick_0',
      'episodes',
      'recommendations',
      'subtitles',
      'audio',
      'quality',
      'crop',
      'settings',
    ];
    for (final id in order) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV $id');
      // Every control stays on screen; nothing scrolls out of reach.
      final rect = FocusManager.instance.primaryFocus!.rect;
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(960));
    }
    // Only the focused control names itself.
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Audio'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV settings');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Player settings'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Player settings'), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV settings');
    expect(find.byType(BetterPlayerTvControls), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live TV controls reach settings and restore focus after channels', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var channelsOpened = false;
    Future<void> openChannels() async {
      channelsOpened = true;
    }

    final videoController = MockVideoPlayerController();
    final controller = BetterPlayerMockController(
      BetterPlayerConfiguration(
        controlsConfiguration: BetterPlayerControlsConfiguration(
          showControlsOnInitialize: true,
          controlsHideTime: const Duration(minutes: 1),
          enableSubtitles: true,
          enableAudioTracks: true,
          enableQualities: true,
          enableCrop: true,
          overflowMenuCustomItems: <BetterPlayerOverflowMenuItem>[
            BetterPlayerOverflowMenuItem(Icons.live_tv, 'Channels', openChannels),
          ],
        ),
      ),
    );
    controller.videoPlayerController = videoController;
    final controlsController = BetterPlayerTvControlsController();
    await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/live.mp4'));
    videoController.value = VideoPlayerValue(duration: const Duration(hours: 1), isPlaying: true);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BetterPlayerTvControls(
            controller: controller,
            controlsController: controlsController,
            onControlsVisibilityChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    controlsController.show();
    await tester.pump();

    for (var index = 0; index < 7; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(FocusManager.instance.primaryFocus, isNotNull);
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV settings');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Player settings'), findsOneWidget);
    expect(find.text('Channels'), findsOneWidget);

    expect(controlsController.handleBack(), isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Player settings'), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV settings');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Player settings'), findsOneWidget);

    for (var index = 0; index < 4; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(channelsOpened, isTrue);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV settings');
    expect(tester.takeException(), isNull);
  });

  Future<(BetterPlayerController, MockVideoPlayerController)> pumpControls(
    WidgetTester tester, {
    bool live = false,
    String name = '',
    String? subtitle,
    int? timeMode,
  }) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final videoController = MockVideoPlayerController();
    final controller = BetterPlayerMockController(
      BetterPlayerConfiguration(
        controlsConfiguration: BetterPlayerControlsConfiguration(
          showControlsOnInitialize: false,
          controlsHideTime: const Duration(seconds: 4),
          name: name,
          subtitle: subtitle,
          playerTimeMode: timeMode,
        ),
      ),
    );
    controller.videoPlayerController = videoController;
    await controller.setupDataSource(
      BetterPlayerDataSource.network('https://example.com/video.m3u8', liveStream: live),
    );
    videoController.value = VideoPlayerValue(
      duration: const Duration(minutes: 40),
      position: const Duration(minutes: 10),
      isPlaying: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BetterPlayerTvControls(controller: controller, onControlsVisibilityChanged: (_) {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    return (controller as BetterPlayerController, videoController);
  }

  testWidgets('Right on a bare picture scrubs, and seeks once the remote rests', (tester) async {
    final (_, video) = await pumpControls(tester);
    video.playbackOperations.clear();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV timeline');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // The landing time shows over the knob and as the elapsed time; nothing
    // has seeked yet.
    expect(find.text('10:20'), findsNWidgets(2));
    expect(video.playbackOperations.where((op) => op.startsWith('seek')), isEmpty);

    await tester.pump(const Duration(seconds: 1));
    expect(video.lastSeekPosition, const Duration(minutes: 10, seconds: 20));
    // Elapsed time sits before the bar, and time left is counted down after it.
    expect(find.text('10:20'), findsOneWidget);
    expect(find.text('-29:40'), findsOneWidget);
  });

  for (final (key, name, landing) in <(LogicalKeyboardKey, String, Duration)>[
    (LogicalKeyboardKey.mediaFastForward, 'Fast-forward', const Duration(minutes: 10, seconds: 30)),
    (LogicalKeyboardKey.mediaSkipForward, 'Skip forward', const Duration(minutes: 10, seconds: 30)),
    (LogicalKeyboardKey.mediaRewind, 'Rewind', const Duration(minutes: 9, seconds: 30)),
    (LogicalKeyboardKey.mediaSkipBackward, 'Skip back', const Duration(minutes: 9, seconds: 30)),
  ]) {
    testWidgets('$name scrubs, held down too, and seeks once the remote rests', (tester) async {
      final (_, video) = await pumpControls(tester);
      video.playbackOperations.clear();

      // Pressed on a bare picture and held for two repeats.
      // Android's skip keys have no physical key of their own to simulate.
      const physicalKey = PhysicalKeyboardKey.mediaPlayPause;
      await tester.sendKeyDownEvent(key, physicalKey: physicalKey);
      await tester.pump();
      await tester.sendKeyRepeatEvent(key, physicalKey: physicalKey);
      await tester.sendKeyRepeatEvent(key, physicalKey: physicalKey);
      expect(await tester.sendKeyUpEvent(key, physicalKey: physicalKey), isTrue);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV timeline');
      expect(video.playbackOperations, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(video.playbackOperations, <String>['seek:${landing.inMilliseconds}']);
      expect(video.value.isPlaying, isTrue);
    });
  }

  testWidgets('Play and Pause each do only what they say', (tester) async {
    final (_, video) = await pumpControls(tester);
    video.playbackOperations.clear();

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlay);
    await tester.pump();
    expect(video.playbackOperations, isEmpty, reason: 'already playing');

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.pump();
    expect(video.playbackOperations, <String>['pause']);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV play pause');

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlay);
    await tester.pump();
    expect(video.playbackOperations, <String>['pause', 'play']);
  });

  testWidgets('holding Play/Pause toggles once', (tester) async {
    final (_, video) = await pumpControls(tester);
    video.playbackOperations.clear();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.pump();
    expect(video.playbackOperations, <String>['pause']);
  });

  testWidgets('media keys leave the focus in an open menu', (tester) async {
    final (_, video) = await pumpControls(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.tap(find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'Subtitles'));
    await tester.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, startsWith('Better Player TV menu item'));
    video.playbackOperations.clear();

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaFastForward);
    await tester.pump(const Duration(seconds: 1));
    expect(video.playbackOperations, <String>['pause']);
    expect(find.byType(BetterPlayerTvMenu), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, focused);
  });

  testWidgets('a panel over the player can pass its media keys on', (tester) async {
    final video = MockVideoPlayerController();
    final controller = BetterPlayerMockController(const BetterPlayerConfiguration())..videoPlayerController = video;
    await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/video.mp4'));
    video.value = VideoPlayerValue(duration: const Duration(minutes: 40), isPlaying: true);
    final controls = BetterPlayerTvControlsController();
    final panel = FocusNode(debugLabel: 'panel', onKeyEvent: (_, event) => controls.handleMediaKey(event));
    addTearDown(panel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              BetterPlayerTvControls(
                controller: controller,
                controlsController: controls,
                onControlsVisibilityChanged: (_) {},
              ),
              Focus(focusNode: panel, child: const SizedBox()),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    panel.requestFocus();
    await tester.pump();
    video.playbackOperations.clear();

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaRewind);
    await tester.pump(const Duration(seconds: 1));
    expect(video.playbackOperations, <String>['pause']);
    expect(panel.hasPrimaryFocus, isTrue);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyA), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a live stream pauses with the remote but does not seek', (tester) async {
    final (_, video) = await pumpControls(tester, live: true);
    video.playbackOperations.clear();
    // Claimed all the same, or Android would send it to another app's music.
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.mediaFastForward), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(video.playbackOperations, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.pump();
    expect(video.playbackOperations, <String>['pause']);
  });

  testWidgets('the timeline shows the full length when the time setting asks for it', (tester) async {
    await pumpControls(tester, timeMode: BetterPlayerControlsConfiguration.timeModeTotal);

    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('40:00'), findsOneWidget);
    expect(find.text('-30:00'), findsNothing);
  });

  testWidgets('Back while scrubbing cancels without seeking', (tester) async {
    final (_, video) = await pumpControls(tester);
    video.playbackOperations.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(seconds: 2));
    expect(video.playbackOperations.where((op) => op.startsWith('seek')), isEmpty);
  });

  testWidgets('Up on a bare picture brings the controls back on Play', (tester) async {
    await pumpControls(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV play pause');
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('OK on a bare picture shows the controls without pausing', (tester) async {
    final (_, video) = await pumpControls(tester);
    video.playbackOperations.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV play pause');
    expect(find.text('Pause'), findsOneWidget);
    expect(video.playbackOperations, isNot(contains('pause')));
  });

  testWidgets('the episode name shows under the series name', (tester) async {
    await pumpControls(tester, name: 'Severance', subtitle: 'S2:E1 · Hello, Ms. Cobel');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final series = tester.getTopLeft(find.text('Severance'));
    final episode = tester.getTopLeft(find.text('S2:E1 · Hello, Ms. Cobel'));
    expect(episode.dx, series.dx);
    expect(episode.dy, greaterThan(series.dy));
  });

  testWidgets('hiding the controls leaves focus in a sheet opened over them', (tester) async {
    final (_, video) = await pumpControls(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV play pause');

    final sheetFocus = FocusNode(debugLabel: 'sheet button');
    addTearDown(sheetFocus.dispose);
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.byType(BetterPlayerTvControls)),
        builder: (_) =>
            TextButton(focusNode: sheetFocus, autofocus: true, onPressed: () {}, child: const Text('Later')),
      ),
    );
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, sheetFocus);

    // The controls' hide timer runs out while the sheet is up.
    await tester.pump(const Duration(seconds: 5));
    expect(FocusManager.instance.primaryFocus, sheetFocus);

    video.playbackOperations.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 1));
    expect(video.playbackOperations.where((op) => op.startsWith('seek')), isEmpty);
  });

  testWidgets('the TV menu follows a light theme', (tester) async {
    final theme = ThemeData(colorScheme: const ColorScheme.light(), scaffoldBackgroundColor: const Color(0xFFF5F5F5));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: BetterPlayerTvMenu(
            title: 'Player settings',
            items: <BetterPlayerTvMenuItem>[
              BetterPlayerTvMenuItem(label: 'Playback speed', icon: Icons.speed, onSelected: () {}),
              BetterPlayerTvMenuItem(label: 'Subtitles', icon: Icons.subtitles, onSelected: () {}),
            ],
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    final colors = BetterPlayerTvPanelColors.fromTheme(theme);

    final panel = tester.widget<Container>(
      find.ancestor(of: find.text('Player settings'), matching: find.byType(Container)).first,
    );
    expect(panel.color, colors.panel);
    expect(panel.color!.computeLuminance(), greaterThan(.8));
    expect(tester.widget<Text>(find.text('Player settings')).style!.color, colors.foreground);

    // The focused row is filled with dark ink and written in white.
    expect(tester.widget<Text>(find.text('Playback speed')).style!.color, Colors.white);
    expect(tester.widget<Text>(find.text('Subtitles')).style!.color, colors.foreground);
  });

  testWidgets('a live stream has no timeline or seeking', (tester) async {
    await pumpControls(tester, live: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump();
    expect(find.byType(BetterPlayerTvProgressBar), findsNothing);
    expect(find.text('LIVE'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BetterPlayer TV play pause');
  });
}

class _DelayedSubtitleController extends BetterPlayerMockController {
  _DelayedSubtitleController()
    : super(
        const BetterPlayerConfiguration(
          controlsConfiguration: BetterPlayerControlsConfiguration(
            showControlsOnInitialize: true,
            controlsHideTime: Duration(minutes: 1),
          ),
        ),
      );

  final selection = Completer<BetterPlayerSubtitlesSource>();
  int selectionCount = 0;

  @override
  Future<BetterPlayerSubtitlesSource> selectSubtitlesSource(
    BetterPlayerSubtitlesSource subtitlesSource, {
    List<BetterPlayerSubtitlesSource>? fallbacks,
  }) {
    selectionCount++;
    return selection.future;
  }
}

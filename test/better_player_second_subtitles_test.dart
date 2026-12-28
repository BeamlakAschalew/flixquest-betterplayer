import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/subtitles/better_player_subtitles_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'better_player_mock_controller.dart';
import 'mock_video_player_controller.dart';

BetterPlayerSubtitlesSource _source(String text) => BetterPlayerSubtitlesSource(
  type: BetterPlayerSubtitlesSourceType.memory,
  name: text,
  content: 'WEBVTT\n\n00:00:00.000 --> 00:01:00.000\n$text',
);

void main() {
  testWidgets('second subtitles go under the main ones, and off with them', (tester) async {
    final video = MockVideoPlayerController();
    final controller = BetterPlayerMockController(const BetterPlayerConfiguration())..videoPlayerController = video;
    await controller.setupSubtitleSource(_source('Good morning'));
    expect(await controller.showSecondSubtitles(_source('Buenos dias')), isTrue);
    final visibility = StreamController<bool>.broadcast();
    addTearDown(visibility.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BetterPlayerSubtitlesDrawer(
          subtitles: controller.subtitlesLines,
          betterPlayerController: controller,
          playerVisibilityStream: visibility.stream,
        ),
      ),
    );
    Future<void> playTo(int seconds) async {
      video.value = VideoPlayerValue(
        duration: const Duration(minutes: 2),
        position: Duration(seconds: seconds),
        isPlaying: true,
      );
      await tester.pump();
    }

    await playTo(1);
    final main = find.textContaining('Good morning', findRichText: true);
    final second = find.textContaining('Buenos dias', findRichText: true);
    expect(tester.getTopLeft(second.first).dy, greaterThan(tester.getTopLeft(main.first).dy));

    await controller.setupSubtitleSource(BetterPlayerSubtitlesSource(type: BetterPlayerSubtitlesSourceType.none));
    await playTo(2);
    expect(main, findsNothing);
    expect(second, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('second subtitles with nothing in them count as failed', (tester) async {
    final controller = BetterPlayerMockController(const BetterPlayerConfiguration());
    final empty = BetterPlayerSubtitlesSource(type: BetterPlayerSubtitlesSourceType.memory, content: 'nothing');
    expect(await controller.showSecondSubtitles(empty), isFalse);
    expect(controller.secondSubtitlesSource, isNull);
    expect(controller.subtitlesSourceHasFailed(empty), isTrue);
  });
}

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/core/better_player_with_controls.dart';
import 'package:better_player_plus/src/video_player/chroma_swap.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'better_player_mock_controller.dart';
import 'mock_video_player_controller.dart';

List<double> _apply(List<double> rgb) => [
  for (int row = 0; row < 3; row++)
    chromaSwapMatrix[row * 5] * rgb[0] +
        chromaSwapMatrix[row * 5 + 1] * rgb[1] +
        chromaSwapMatrix[row * 5 + 2] * rgb[2] +
        chromaSwapMatrix[row * 5 + 4],
];

/// What a faulty driver shows for [rgb]: BT.709 with Cb and Cr exchanged.
List<double> _faulty(List<double> rgb) {
  final y = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
  final cb = (rgb[2] - y) / 1.8556;
  final cr = (rgb[0] - y) / 1.5748;
  return [y + 1.5748 * cb, y - 0.18732 * cr - 0.46812 * cb, y + 1.8556 * cr];
}

Matcher _near(List<double> rgb) => pairwiseCompare<double, double>(rgb, (a, b) => (a - b).abs() < 0.1, 'is close to');

Future<void> _pump(WidgetTester tester, BetterPlayerConfiguration configuration) async {
  final controller = BetterPlayerMockController(configuration)..videoPlayerController = MockVideoPlayerController();
  await controller.setupDataSource(BetterPlayerDataSource.network('https://example.com/film.mp4'));
  await tester.pumpWidget(
    MaterialApp(
      home: BetterPlayerControllerProvider(
        controller: controller,
        child: BetterPlayerWithControls(controller: controller),
      ),
    ),
  );
}

void main() {
  test('the filter undoes a driver that exchanges the colour channels', () {
    for (final rgb in <List<double>>[
      [224, 172, 140], // skin
      [150, 40, 50],
      [40, 90, 160],
      [240, 200, 90],
    ]) {
      expect(_apply(_faulty(rgb)), _near(rgb));
      expect(_apply(_apply(rgb)), _near(rgb));
    }
  });

  test('greys and opacity stay as they are', () {
    for (final level in <double>[0, 128, 255]) {
      expect(_apply([level, level, level]), _near([level, level, level]));
    }
    expect(chromaSwapMatrix.sublist(15), [0, 0, 0, 1, 0]);
  });

  test('is off unless asked for, and copyable', () {
    const configuration = BetterPlayerConfiguration();
    expect(configuration.swapVideoChroma, isFalse);
    final swapped = configuration.copyWith(swapVideoChroma: true);
    expect(swapped.swapVideoChroma, isTrue);
    expect(swapped.copyWith().swapVideoChroma, isTrue);
  });

  testWidgets('filters the video and nothing around it', (tester) async {
    await _pump(tester, const BetterPlayerConfiguration(showPlaceholderUntilPlay: false, swapVideoChroma: true));
    final filter = find.byWidgetPredicate(
      (widget) => widget is ColorFiltered && widget.colorFilter == chromaSwapFilter,
    );
    expect(filter, findsOneWidget);
    expect(find.descendant(of: filter, matching: find.byType(VideoPlayer)), findsOneWidget);
    expect(tester.widget<ColorFiltered>(filter).child, isA<VideoPlayer>());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('leaves the video alone by default', (tester) async {
    await _pump(tester, const BetterPlayerConfiguration(showPlaceholderUntilPlay: false));
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(find.ancestor(of: find.byType(VideoPlayer), matching: find.byType(ColorFiltered)), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

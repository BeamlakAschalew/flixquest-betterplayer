import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Requests and failures that arrive while no source is ready.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('better_player_channel');
  const events = EventChannel('better_player_channel/videoEvents1');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockStreamHandler(events, null);
  });

  test('a seek from the controls is ignored until the source is ready', () async {
    final controller = BetterPlayerController(const BetterPlayerConfiguration());
    await controller.requestSeekTo(const Duration(seconds: 10));
    controller.dispose();
  });

  test('becoming visible or hidden without a source changes nothing', () async {
    final controller = BetterPlayerController(const BetterPlayerConfiguration());
    await controller.onPlayerVisibilityChanged(0);
    await controller.onPlayerVisibilityChanged(1);
    controller.dispose();
  });

  test('a source that fails at once is reported only to its caller', () async {
    MockStreamHandlerEventSink? sink;
    final accepted = Completer<void>();
    messenger
      ..setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'create') return <String, dynamic>{'textureId': 1};
        if (call.method == 'setDataSource') await accepted.future;
        return null;
      })
      ..setMockStreamHandler(events, MockStreamHandler.inline(onListen: (_, s) => sink = s));

    final uncaught = <Object>[];
    Object? caught;
    await runZonedGuarded(() async {
      final controller = VideoPlayerController();
      await pumpEventQueue();
      final loading = controller
          .setNetworkDataSource('https://video.test/gone.m3u8')
          .then<void>((_) {}, onError: (Object error) => caught = error);
      await pumpEventQueue();
      sink!.error(code: 'VideoError', message: 'Source error');
      await pumpEventQueue();
      accepted.complete();
      await loading;
      await controller.dispose();
    }, (error, _) => uncaught.add(error));

    expect(caught, isA<PlatformException>());
    expect(uncaught, isEmpty);
  });
}

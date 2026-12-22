import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Leaving while a source loads disposes the player before its setup ends by
/// choosing a track, and Android rejects calls for a player it has let go.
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

  test('choosing a track is ignored once the player is disposed', () async {
    final tracks = <Object?>[];
    var released = false;
    messenger
      ..setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'create') return <String, dynamic>{'textureId': 1};
        if (call.method == 'dispose') released = true;
        if (call.method == 'setTrackParameters') {
          if (released) throw PlatformException(code: 'Unknown textureId');
          tracks.add((call.arguments as Map)['height']);
        }
        return null;
      })
      ..setMockStreamHandler(events, MockStreamHandler.inline(onListen: (_, _) {}));

    final controller = VideoPlayerController();
    await pumpEventQueue();
    await controller.setTrackParameters(1280, 720, 0);
    expect(tracks, [720]);

    await controller.dispose();
    await controller.setTrackParameters(1920, 1080, 0);
    expect(tracks, [720]);
  });
}

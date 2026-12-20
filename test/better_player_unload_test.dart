import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taking a source away before its replacement is known, as when changing
/// live channels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('better_player_channel');
  const events = EventChannel('better_player_channel/videoEvents1');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late bool supportsUnload;
  MockStreamHandlerEventSink? sink;

  setUp(() {
    calls = <MethodCall>[];
    supportsUnload = true;
    messenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'create' => <String, dynamic>{'textureId': 1},
          'unload' => supportsUnload ? true : throw MissingPluginException(),
          'position' => 0,
          _ => null,
        };
      })
      ..setMockStreamHandler(events, MockStreamHandler.inline(onListen: (_, s) => sink = s));
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockStreamHandler(events, null);
  });

  List<String> sent(String method) => [
    for (final call in calls)
      if (call.method == method) call.method,
  ];

  String keyOf(int index) {
    final sources = calls.where((call) => call.method == 'setDataSource').toList();
    return ((sources[index].arguments as Map)['dataSource'] as Map)['key'] as String;
  }

  Future<void> report(String event, int source, [Map<String, Object?> more = const {}]) async {
    sink!.success(<String, Object?>{'event': event, 'key': keyOf(source), ...more});
    await pumpEventQueue();
  }

  Future<void> load(VideoPlayerController controller, String url) async {
    final loaded = controller.setNetworkDataSource(url);
    await pumpEventQueue();
    await report('initialized', calls.where((c) => c.method == 'setDataSource').length - 1, <String, Object?>{
      'duration': 1000,
      'width': 1280,
      'height': 720,
    });
    await loaded;
  }

  test('an unloaded source reports nothing more and cannot be played', () async {
    final controller = VideoPlayerController();
    await load(controller, 'https://live.test/old.m3u8');
    await controller.play();
    expect(controller.value.isPlaying, isTrue);

    await controller.unload();
    expect(sent('unload'), hasLength(1));
    expect(controller.isUnloaded, isTrue);
    expect(controller.value.isPlaying, isFalse);
    expect(controller.value.initialized, isFalse);
    expect(controller.value.isBuffering, isTrue);

    final plays = sent('play').length;
    await controller.play();
    expect(sent('play'), hasLength(plays));
    sink!.error(code: 'VideoError', message: 'the old source failed');
    await report('bufferingEnd', 0);
    expect(controller.value.hasError, isFalse);
    expect(controller.value.isBuffering, isTrue);
    await controller.dispose();
  });

  test('the old picture stays hidden until the new source draws', () async {
    final controller = VideoPlayerController();
    await load(controller, 'https://live.test/old.m3u8');
    expect(controller.value.awaitingFirstFrame, isFalse);
    await controller.unload();
    await load(controller, 'https://live.test/new.m3u8');
    expect(controller.isUnloaded, isFalse);
    expect(controller.value.initialized, isTrue);
    expect(controller.value.awaitingFirstFrame, isTrue);

    await report('firstFrame', 0);
    expect(controller.value.awaitingFirstFrame, isTrue, reason: 'that was the old source');
    await report('firstFrame', 1);
    expect(controller.value.awaitingFirstFrame, isFalse);
    await controller.dispose();
  });

  test('a source with sound only is not waited for, and the old picture stays hidden', () async {
    final controller = VideoPlayerController();
    await load(controller, 'https://live.test/old.m3u8');
    await controller.unload();
    final loaded = controller.setNetworkDataSource('https://live.test/radio.m3u8');
    await pumpEventQueue();
    expect(controller.value.isLoadingFirstFrame, isTrue);
    await report('initialized', 1, <String, Object?>{'duration': 1000});
    await loaded;
    expect(controller.value.awaitingFirstFrame, isTrue);
    expect(controller.value.isLoadingFirstFrame, isFalse);
    await controller.dispose();
  });

  test('a platform without unload pauses, and never hides the picture', () async {
    supportsUnload = false;
    final controller = VideoPlayerController();
    await load(controller, 'https://live.test/old.m3u8');
    await controller.unload();
    expect(sent('pause'), isNotEmpty);
    expect(controller.value.awaitingFirstFrame, isFalse);
    await controller.dispose();
  });
}

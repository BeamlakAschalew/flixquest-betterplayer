import 'dart:io';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A source loaded, paused, before the page that plays it exists.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('better_player_channel');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const film = 'https://films.test/film.mp4';
  late List<MethodCall> calls;
  late Map<int, MockStreamHandlerEventSink> sinks;
  late int players;

  setUp(() {
    calls = <MethodCall>[];
    sinks = {};
    players = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'create':
          final id = ++players;
          messenger.setMockStreamHandler(
            EventChannel('better_player_channel/videoEvents$id'),
            MockStreamHandler.inline(
              onListen: (_, sink) {
                sinks[id] = sink;
              },
            ),
          );
          return <String, dynamic>{'textureId': id};
        case 'position':
          return 0;
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  List<Map<Object?, Object?>> sent(String method) => [
    for (final call in calls)
      if (call.method == method) call.arguments as Map<Object?, Object?>,
  ];
  List<String> order(Set<String> methods) => [
    for (final call in calls)
      if (methods.contains(call.method)) call.method,
  ];

  BetterPlayerDataSource network(String url, {Map<String, String>? headers}) =>
      BetterPlayerDataSource(BetterPlayerDataSourceType.network, url, headers: headers);

  Future<void> report(String event, [Map<String, Object?> more = const {}, int player = 1]) async {
    final source = sent('setDataSource').last['dataSource']! as Map;
    sinks[player]!.success(<String, Object?>{'event': event, 'key': source['key'], ...more});
    await pumpEventQueue();
  }

  Future<void> ready([int player = 1]) =>
      report('initialized', {'duration': 600000, 'width': 1280, 'height': 720}, player);

  BetterPlayerController open(List<BetterPlayerEventType> events) {
    final controller = BetterPlayerController(const BetterPlayerConfiguration(autoPlay: true));
    controller.addEventsListener((event) => events.add(event.betterPlayerEventType));
    return controller;
  }

  test('loads paused from where playback starts, and the page plays on from it', () async {
    const start = Duration(minutes: 5);
    final warmUp = BetterPlayerWarmUp(network(film, headers: {'Referer': 'https://a.test/'}), startPosition: start);
    await pumpEventQueue();
    await ready();
    expect(sent('setDataSource'), hasLength(1));
    expect(sent('seekTo').single['location'], start.inMilliseconds);
    expect(sent('play'), isEmpty);

    final events = <BetterPlayerEventType>[];
    final controller = open(events);
    await controller.setupDataSource(
      network(film, headers: {'Referer': 'https://a.test/'}),
      initialPosition: start,
      warmUp: warmUp,
    );
    expect(warmUp.used, isTrue);
    expect(players, 1);
    expect(sent('setDataSource'), hasLength(1), reason: 'nothing is loaded twice');
    expect(sent('seekTo'), hasLength(1));
    expect(sent('play'), isNotEmpty);
    expect(controller.videoPlayerController!.value.position, start);
    expect(events.where((event) => event == BetterPlayerEventType.initialized), hasLength(1));

    // Taken over: the loader's own clean-up leaves it alone.
    warmUp.dispose();
    await pumpEventQueue();
    expect(sent('dispose'), isEmpty);
    controller.dispose(forceDispose: true);
    await pumpEventQueue();
    expect(sent('dispose'), hasLength(1));
  });

  test('a page that starts over does not keep the place it was loaded from', () async {
    final warmUp = BetterPlayerWarmUp(network(film), startPosition: const Duration(minutes: 5));
    await pumpEventQueue();
    await ready();
    final controller = open([]);
    await controller.setupDataSource(network(film), initialPosition: Duration.zero, warmUp: warmUp);
    expect(warmUp.used, isTrue);
    expect(sent('seekTo').last['location'], 0);
    expect(controller.networkBytesTransferred, isNull, reason: 'the platform measured none');
    controller.dispose(forceDispose: true);
  });

  test('a page that opens before it is ready waits for the same load', () async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await pumpEventQueue();
    final controller = open([]);
    final opened = controller.setupDataSource(network(film), warmUp: warmUp);
    await pumpEventQueue();
    expect(sent('play'), isEmpty);
    await ready();
    await opened;
    expect(players, 1);
    expect(sent('setDataSource'), hasLength(1));
    expect(sent('play'), isNotEmpty);
    controller.dispose(forceDispose: true);
  });

  test('a load that failed is made again by the page, with no error shown', () async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await pumpEventQueue();
    sinks[1]!.error(code: 'VideoError', message: 'HTTP 403');
    await pumpEventQueue();

    final events = <BetterPlayerEventType>[];
    final controller = open(events);
    final opened = controller.setupDataSource(network(film), warmUp: warmUp);
    await pumpEventQueue();
    await ready(2);
    await opened;
    expect(warmUp.used, isFalse);
    expect(players, 2);
    expect(sent('dispose').single['textureId'], 1);
    expect(events, isNot(contains(BetterPlayerEventType.exception)));
    expect(sent('play').last['textureId'], 2);
    controller.dispose(forceDispose: true);
  });

  test('one that breaks after the page took it over fails as any source does', () async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await pumpEventQueue();
    final events = <BetterPlayerEventType>[];
    final controller = open(events);
    final opened = expectLater(controller.setupDataSource(network(film), warmUp: warmUp), throwsA(anything));
    await pumpEventQueue();
    sinks[1]!.error(code: 'VideoError', message: 'HTTP 403', details: {'recoverable': false});
    await opened;
    expect(events, contains(BetterPlayerEventType.exception));
    controller.dispose(forceDispose: true);
  });

  for (final (what, other) in [
    ('another link', network('https://films.test/other.mp4')),
    ('other headers', network(film, headers: {'Referer': 'https://b.test/'})),
  ]) {
    test('$what is loaded afresh', () async {
      final warmUp = BetterPlayerWarmUp(network(film));
      await pumpEventQueue();
      await ready();
      final controller = open([]);
      final opened = controller.setupDataSource(other, warmUp: warmUp);
      await pumpEventQueue();
      await ready(2);
      await opened;
      expect(warmUp.used, isFalse);
      expect(sent('dispose').single['textureId'], 1);
      expect((sent('setDataSource').last['dataSource']! as Map)['uri'], other.url);
      controller.dispose(forceDispose: true);
    });
  }

  test('the data it used counts toward the session', () async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await pumpEventQueue();
    await ready();
    await report('networkUsage', {'bytes': 3000});
    final controller = open([]);
    await controller.setupDataSource(network(film), warmUp: warmUp);
    expect(controller.networkBytesTransferred, 3000);
    await report('networkUsage', {'bytes': 500});
    expect(controller.networkBytesTransferred, 3500);
    controller.dispose(forceDispose: true);
  });

  testWidgets('is dropped when nothing takes it over', (tester) async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await tester.pump(BetterPlayerWarmUp.maxAge - const Duration(seconds: 1));
    expect(sent('dispose'), isEmpty);
    await tester.pump(const Duration(seconds: 1));
    // Cancelling a stream answers in real time only.
    await tester.runAsync(pumpEventQueue);
    expect(sent('dispose'), hasLength(1));
    warmUp.dispose();
    await tester.runAsync(pumpEventQueue);
    expect(sent('dispose'), hasLength(1));
  });

  group('an adaptive source', () {
    late HttpServer server;
    late String url;
    setUp(() async {
      server = await HttpOverrides.runWithHttpOverrides(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        _RealHttp(),
      );
      url = 'http://${server.address.host}:${server.port}/master.m3u8';
      server.listen((request) {
        request.response
          ..write(
            '#EXTM3U\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080\n1080.m3u8\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=854x480\n480.m3u8\n',
          )
          ..close();
      });
    });
    tearDown(() => server.close(force: true));

    Future<void> settle(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    test('is held to the chosen quality before anything loads, and stays there', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final warmUp = BetterPlayerWarmUp(
          network(url),
          pinTrack: (tracks) => tracks.firstWhere((track) => track.height == 480),
        );
        await settle(() => sent('setDataSource').isNotEmpty);
        expect(order({'setTrackParameters', 'setDataSource'}), ['setTrackParameters', 'setDataSource']);
        await ready();
        final controller = open([]);
        await controller.setupDataSource(network(url), warmUp: warmUp);
        expect(warmUp.used, isTrue);
        expect(controller.betterPlayerAsmsTrack?.height, 480);
        for (final pin in sent('setTrackParameters')) {
          expect((pin['width'], pin['height'], pin['bitrate']), (854, 480, 1200000));
        }
        controller.dispose(forceDispose: true);
      }, _RealHttp());
    });

    test('left on automatic, it loads at once', () async {
      final warmUp = BetterPlayerWarmUp(network(url));
      await pumpEventQueue();
      expect(sent('setDataSource'), hasLength(1));
      expect(sent('setTrackParameters'), isEmpty);
      warmUp.dispose();
      await pumpEventQueue();
    });

    test('a page that opens while the quality is looked up loads it itself', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final warmUp = BetterPlayerWarmUp(network(url), pinTrack: (tracks) => tracks.last);
        final controller = open([]);
        final opened = controller.setupDataSource(network(url), warmUp: warmUp);
        await settle(() => sent('setDataSource').isNotEmpty);
        await ready(2);
        await opened;
        await settle(() => false);
        expect(warmUp.used, isFalse);
        expect(sent('setDataSource'), hasLength(1));
        controller.dispose(forceDispose: true);
      }, _RealHttp());
    });
  });

  test('a player taken over is the one the page draws', () async {
    final warmUp = BetterPlayerWarmUp(network(film));
    await pumpEventQueue();
    await ready();
    final controller = open([]);
    await controller.setupDataSource(network(film), warmUp: warmUp);
    expect(controller.videoPlayerController, isA<VideoPlayerController>());
    expect(controller.videoPlayerController!.textureId, 1);
    controller.dispose(forceDispose: true);
  });
}

class _RealHttp extends HttpOverrides {}

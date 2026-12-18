import 'dart:io';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'better_player_mock_controller.dart';
import 'mock_video_player_controller.dart';

const _high = 'https://example.com/1080.mp4';
const _low = 'https://example.com/720.mp4';

BetterPlayerSubtitlesSource _subtitle(String name) => BetterPlayerSubtitlesSource(
  type: BetterPlayerSubtitlesSourceType.memory,
  name: name,
  content: 'WEBVTT\n\n00:00.000 --> 00:01.000\n$name',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BetterPlayerMockController controller;

  setUp(() {
    controller = BetterPlayerMockController(const BetterPlayerConfiguration());
    controller.videoPlayerController = MockVideoPlayerController();
  });

  List<String?> listedNames() => [
    for (final source in controller.betterPlayerSubtitlesSourceList)
      if (source.type != BetterPlayerSubtitlesSourceType.none) source.name,
  ];

  int offEntries() => controller.betterPlayerSubtitlesSourceList
      .where((source) => source.type == BetterPlayerSubtitlesSourceType.none)
      .length;

  Future<void> setUpSource(List<BetterPlayerSubtitlesSource> subtitles) => controller.setupDataSource(
    BetterPlayerDataSource(
      BetterPlayerDataSourceType.network,
      _high,
      subtitles: subtitles,
      resolutions: const {'1080p': _high, '720p': _low},
      selectedResolution: '1080p',
    ),
  );

  test('a quality switch keeps subtitles added during playback', () async {
    await setUpSource([_subtitle('Supplied')]);
    final active = _subtitle('Added active');
    controller.betterPlayerSubtitlesSourceList.addAll([_subtitle('Added idle'), active]);
    await controller.setupSubtitleSource(active);

    await controller.setResolution(_low, name: '720p');
    expect(listedNames(), ['Supplied', 'Added idle', 'Added active']);
    expect(controller.betterPlayerSubtitlesSource, same(active));
    expect(controller.subtitlesLines.single.texts, ['Added active']);

    await controller.setResolution(_high, name: '1080p');
    expect(listedNames(), ['Supplied', 'Added idle', 'Added active']);
    expect(offEntries(), 1);
  });

  test('a quality switch does not bring back a removed subtitle', () async {
    await setUpSource([_subtitle('Supplied')]);
    final added = _subtitle('Added');
    controller.betterPlayerSubtitlesSourceList.add(added);
    await controller.setResolution(_low, name: '720p');

    controller.betterPlayerSubtitlesSourceList.remove(added);
    await controller.setResolution(_high, name: '1080p');
    expect(listedNames(), ['Supplied']);
  });

  test('a new data source does not inherit added subtitles', () async {
    await setUpSource([_subtitle('Supplied')]);
    controller.betterPlayerSubtitlesSourceList.add(_subtitle('Added'));

    await setUpSource([_subtitle('Other')]);
    expect(listedNames(), ['Other']);
  });

  test('stream subtitles of the previous quality are not carried over', () async {
    await HttpOverrides.runZoned(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final quality = request.uri.pathSegments.first;
        if (request.uri.path.endsWith('master.m3u8')) {
          request.response.write(
            '#EXTM3U\n'
            '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="Stream $quality",LANGUAGE="en",URI="subs.m3u8"\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720,SUBTITLES="subs"\n'
            'video.m3u8\n',
          );
        } else {
          request.response.write(
            '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\nsubs.vtt\n#EXT-X-ENDLIST\n',
          );
        }
        await request.response.close();
      });
      final base = 'http://${server.address.address}:${server.port}';
      final high = '$base/high/master.m3u8';
      final low = '$base/low/master.m3u8';

      try {
        await controller.setupDataSource(
          BetterPlayerDataSource(
            BetterPlayerDataSourceType.network,
            high,
            subtitles: [_subtitle('Supplied')],
            resolutions: {'1080p': high, '720p': low},
            selectedResolution: '1080p',
          ),
        );
        final added = _subtitle('Added');
        controller.betterPlayerSubtitlesSourceList.add(added);
        await controller.setupSubtitleSource(added);
        expect(listedNames(), ['Supplied', 'Stream high', 'Added']);

        await controller.setResolution(low, name: '720p');
        expect(listedNames(), ['Supplied', 'Added', 'Stream low']);
        expect(offEntries(), 1);

        await controller.setResolution(high, name: '1080p');
        expect(listedNames(), ['Supplied', 'Added', 'Stream high']);
      } finally {
        await server.close(force: true);
      }
    }, createHttpClient: (context) => _RealHttpOverrides().createHttpClient(context));
  });
}

class _RealHttpOverrides extends HttpOverrides {}

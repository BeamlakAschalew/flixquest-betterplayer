import 'dart:async';

import 'package:better_player_plus/src/configuration/better_player_buffering_configuration.dart';
import 'package:better_player_plus/src/core/better_player_utils.dart';
import 'package:better_player_plus/src/video_player/video_player_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const MethodChannel _channel = MethodChannel('better_player_channel');

/// An implementation of [VideoPlayerPlatform] that uses method channels.
class MethodChannelVideoPlayer extends VideoPlayerPlatform {
  @override
  Future<void> init() => _channel.invokeMethod<void>('init');

  @override
  Future<void> dispose(int? textureId) =>
      _channel.invokeMethod<void>('dispose', <String, dynamic>{'textureId': textureId});

  @override
  Future<int?> create({BetterPlayerBufferingConfiguration? bufferingConfiguration}) async {
    late final Map<String, dynamic>? response;
    if (bufferingConfiguration == null) {
      response = await _channel.invokeMapMethod<String, dynamic>('create');
    } else {
      final responseLinkedHashMap = await _channel.invokeMethod<Map?>('create', <String, dynamic>{
        'minBufferMs': bufferingConfiguration.minBufferMs,
        'maxBufferMs': bufferingConfiguration.maxBufferMs,
        'bufferForPlaybackMs': bufferingConfiguration.bufferForPlaybackMs,
        'bufferForPlaybackAfterRebufferMs': bufferingConfiguration.bufferForPlaybackAfterRebufferMs,
        'backBufferDurationMs': bufferingConfiguration.backBufferDurationMs,
        'retainBackBufferFromKeyframe': bufferingConfiguration.retainBackBufferFromKeyframe,
        'prioritizeTimeOverSizeThresholds': bufferingConfiguration.prioritizeTimeOverSizeThresholds,
      });

      response = responseLinkedHashMap != null ? Map<String, dynamic>.from(responseLinkedHashMap) : null;
    }
    return response?['textureId'] as int?;
  }

  @override
  Future<void> setDataSource(int? textureId, DataSource dataSource) async {
    await _channel.invokeMethod<void>('setDataSource', <String, dynamic>{
      'textureId': textureId,
      'dataSource': _dataSourceDescription(dataSource),
    });
  }

  Map<String, dynamic> _dataSourceDescription(DataSource dataSource) {
    Map<String, dynamic>? dataSourceDescription;
    switch (dataSource.sourceType) {
      case DataSourceType.asset:
        dataSourceDescription = <String, dynamic>{
          'key': dataSource.key,
          'asset': dataSource.asset,
          'package': dataSource.package,
          'useCache': false,
          'maxCacheSize': 0,
          'maxCacheFileSize': 0,
          'showNotification': dataSource.showNotification,
          'title': dataSource.title,
          'author': dataSource.author,
          'imageUrl': dataSource.imageUrl,
          'notificationChannelName': dataSource.notificationChannelName,
          'overriddenDuration': dataSource.overriddenDuration?.inMilliseconds,
          'activityName': dataSource.activityName,
        };
      case DataSourceType.network:
        dataSourceDescription = <String, dynamic>{
          'key': dataSource.key,
          'uri': dataSource.uri,
          'formatHint': dataSource.rawFormalHint,
          'headers': dataSource.headers,
          'useCache': dataSource.useCache,
          'maxCacheSize': dataSource.maxCacheSize,
          'maxCacheFileSize': dataSource.maxCacheFileSize,
          'cacheKey': dataSource.cacheKey,
          'showNotification': dataSource.showNotification,
          'title': dataSource.title,
          'author': dataSource.author,
          'imageUrl': dataSource.imageUrl,
          'notificationChannelName': dataSource.notificationChannelName,
          'overriddenDuration': dataSource.overriddenDuration?.inMilliseconds,
          'licenseUrl': dataSource.licenseUrl,
          'certificateUrl': dataSource.certificateUrl,
          'drmHeaders': dataSource.drmHeaders,
          'activityName': dataSource.activityName,
          'clearKey': dataSource.clearKey,
          'videoExtension': dataSource.videoExtension,
          'isLive': dataSource.isLive,
        };
      case DataSourceType.file:
        dataSourceDescription = <String, dynamic>{
          'key': dataSource.key,
          'uri': dataSource.uri,
          'useCache': false,
          'maxCacheSize': 0,
          'maxCacheFileSize': 0,
          'showNotification': dataSource.showNotification,
          'title': dataSource.title,
          'author': dataSource.author,
          'imageUrl': dataSource.imageUrl,
          'notificationChannelName': dataSource.notificationChannelName,
          'overriddenDuration': dataSource.overriddenDuration?.inMilliseconds,
          'activityName': dataSource.activityName,
          'clearKey': dataSource.clearKey,
        };
    }
    final preRoll = dataSource.preRollDataSource;
    if (preRoll != null) {
      dataSourceDescription['preRollDataSource'] = _dataSourceDescription(preRoll);
      dataSourceDescription['contentStartPosition'] = dataSource.contentStartPosition?.inMilliseconds ?? 0;
    }
    return dataSourceDescription;
  }

  @override
  Future<void> configureCast(int? textureId, Map<String, Object?> configuration) => _channel.invokeMethod<void>(
    'configureCast',
    <String, Object?>{'textureId': textureId, 'configuration': configuration},
  );

  @override
  Future<void> setLooping(int? textureId, bool looping) =>
      _channel.invokeMethod<void>('setLooping', <String, dynamic>{'textureId': textureId, 'looping': looping});

  @override
  Future<void> play(int? textureId) => _channel.invokeMethod<void>('play', <String, dynamic>{'textureId': textureId});

  @override
  Future<void> pause(int? textureId) => _channel.invokeMethod<void>('pause', <String, dynamic>{'textureId': textureId});

  @override
  Future<void> skipPreRoll(int? textureId) =>
      _channel.invokeMethod<void>('skipPreRoll', <String, dynamic>{'textureId': textureId});

  @override
  Future<bool> unload(int? textureId) async {
    try {
      return await _channel.invokeMethod<bool>('unload', <String, dynamic>{'textureId': textureId}) ?? false;
    } on MissingPluginException {
      // Platforms that only pause, such as iOS.
      await pause(textureId);
      return false;
    }
  }

  @override
  Future<void> setVolume(int? textureId, double volume) =>
      _channel.invokeMethod<void>('setVolume', <String, dynamic>{'textureId': textureId, 'volume': volume});

  @override
  Future<void> setSpeed(int? textureId, double speed) =>
      _channel.invokeMethod<void>('setSpeed', <String, dynamic>{'textureId': textureId, 'speed': speed});

  @override
  Future<void> setTrackParameters(int? textureId, int? width, int? height, int? bitrate) => _channel.invokeMethod<void>(
    'setTrackParameters',
    <String, dynamic>{'textureId': textureId, 'width': width, 'height': height, 'bitrate': bitrate},
  );

  @override
  Future<void> seekTo(int? textureId, Duration? position) => _channel.invokeMethod<void>('seekTo', <String, dynamic>{
    'textureId': textureId,
    'location': position!.inMilliseconds,
  });

  @override
  Future<Duration> getPosition(int? textureId) async => Duration(
    milliseconds: await _channel.invokeMethod<int>('position', <String, dynamic>{'textureId': textureId}) ?? 0,
  );

  @override
  Future<int?> flushNetworkUsage(int? textureId) async {
    try {
      final bytes = await _channel.invokeMethod<num>('flushNetworkUsage', <String, dynamic>{'textureId': textureId});
      return bytes?.toInt();
    } on MissingPluginException {
      // Platforms that do not measure network usage, such as iOS.
      return null;
    }
  }

  @override
  Future<Map<Object?, Object?>?> playbackStats(int? textureId) async {
    try {
      return await _channel.invokeMethod<Map<Object?, Object?>>('playbackStats', <String, dynamic>{
        'textureId': textureId,
      });
    } on MissingPluginException {
      // Platforms that do not measure playback, such as iOS.
      return null;
    }
  }

  @override
  Future<DateTime?> getAbsolutePosition(int? textureId) async {
    final int milliseconds =
        await _channel.invokeMethod<int>('absolutePosition', <String, dynamic>{'textureId': textureId}) ?? 0;

    // ExoPlayer reports TIME_UNSET (and can overflow when it is combined with
    // the current position) when the stream has no absolute timeline.
    // DateTime only accepts this bounded range, so treat invalid values as
    // unavailable rather than allowing a platform sentinel to crash Dart.
    if (milliseconds <= 0 || milliseconds.abs() > 8640000000000000) {
      return null;
    }

    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  @override
  Future<void> enablePictureInPicture(int? textureId, double? top, double? left, double? width, double? height) async =>
      _channel.invokeMethod<void>('enablePictureInPicture', <String, dynamic>{
        'textureId': textureId,
        'top': top,
        'left': left,
        'width': width,
        'height': height,
      });

  @override
  Future<bool?> isPictureInPictureEnabled(int? textureId) =>
      _channel.invokeMethod<bool>('isPictureInPictureSupported', <String, dynamic>{'textureId': textureId});

  @override
  Future<void> disablePictureInPicture(int? textureId) =>
      _channel.invokeMethod<bool>('disablePictureInPicture', <String, dynamic>{'textureId': textureId});

  @override
  Future<void> setAudioTrack(int? textureId, String? name, int? index) => _channel.invokeMethod<void>(
    'setAudioTrack',
    <String, dynamic>{'textureId': textureId, 'name': name, 'index': index},
  );

  @override
  Future<void> setAutoPictureInPicture(int? textureId, bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setAutoPictureInPicture', <String, dynamic>{
        'textureId': textureId,
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Platforms that only open PiP on request, such as iOS.
    }
  }

  @override
  Future<void> setPauseOnAudioBecomingNoisy(int? textureId, bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setPauseOnAudioBecomingNoisy', <String, dynamic>{
        'textureId': textureId,
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Android only for now.
    }
  }

  @override
  Future<void> setMixWithOthers(int? textureId, bool mixWithOthers) => _channel.invokeMethod<void>(
    'setMixWithOthers',
    <String, dynamic>{'textureId': textureId, 'mixWithOthers': mixWithOthers},
  );

  @override
  Future<void> clearCache() => _channel.invokeMethod<void>('clearCache', <String, dynamic>{});

  @override
  Future<void> preCache(DataSource dataSource, int preCacheSize) {
    final Map<String, dynamic> dataSourceDescription = <String, dynamic>{
      'key': dataSource.key,
      'uri': dataSource.uri,
      'certificateUrl': dataSource.certificateUrl,
      'headers': dataSource.headers,
      'maxCacheSize': dataSource.maxCacheSize,
      'maxCacheFileSize': dataSource.maxCacheFileSize,
      'preCacheSize': preCacheSize,
      'cacheKey': dataSource.cacheKey,
      'videoExtension': dataSource.videoExtension,
    };
    return _channel.invokeMethod<void>('preCache', <String, dynamic>{'dataSource': dataSourceDescription});
  }

  @override
  Future<void> stopPreCache(String url, String? cacheKey) =>
      _channel.invokeMethod<void>('stopPreCache', <String, dynamic>{'url': url, 'cacheKey': cacheKey});

  @override
  Stream<VideoEvent> videoEventsFor(int? textureId) =>
      _eventChannelFor(textureId).receiveBroadcastStream().map((event) {
        late Map<dynamic, dynamic> map;
        if (event is Map) {
          map = event;
        }
        final String? eventType = map['event'] as String?;
        final String? key = map['key'] as String?;
        switch (eventType) {
          case 'initialized':
            double width = 0;
            double height = 0;

            try {
              if (map.containsKey('width')) {
                final num widthNum = map['width'] as num;
                width = widthNum.toDouble();
              }
              if (map.containsKey('height')) {
                final num heightNum = map['height'] as num;
                height = heightNum.toDouble();
              }
            } on Exception catch (exception) {
              BetterPlayerUtils.log(exception.toString());
            }

            final Size size = Size(width, height);

            return VideoEvent(
              eventType: VideoEventType.initialized,
              key: key,
              duration: Duration(milliseconds: map['duration'] as int),
              size: size,
            );
          case 'videoSizeChanged':
            final num? width = map['width'] as num?;
            final num? height = map['height'] as num?;
            if (width == null || height == null) {
              return VideoEvent(eventType: VideoEventType.unknown, key: key);
            }
            return VideoEvent(
              eventType: VideoEventType.videoSizeChanged,
              key: key,
              size: Size(width.toDouble(), height.toDouble()),
            );
          case 'preRollEnded':
            return VideoEvent(
              eventType: VideoEventType.preRollEnded,
              key: key,
              preRollEndReason: map['reason'] as String? ?? 'completed',
            );
          case 'firstFrame':
            return VideoEvent(eventType: VideoEventType.firstFrame, key: key);
          case 'completed':
            return VideoEvent(eventType: VideoEventType.completed, key: key);
          case 'bufferingUpdate':
            final List<dynamic> values = map['values'] as List;

            return VideoEvent(
              eventType: VideoEventType.bufferingUpdate,
              key: key,
              buffered: values.map<DurationRange>(_toDurationRange).toList(),
            );
          case 'bufferingStart':
            return VideoEvent(eventType: VideoEventType.bufferingStart, key: key);
          case 'bufferingEnd':
            return VideoEvent(eventType: VideoEventType.bufferingEnd, key: key);

          case 'play':
            return VideoEvent(eventType: VideoEventType.play, key: key);

          case 'pause':
            return VideoEvent(eventType: VideoEventType.pause, key: key);

          case 'seek':
            return VideoEvent(
              eventType: VideoEventType.seek,
              key: key,
              position: Duration(milliseconds: map['position'] as int),
            );

          case 'pipStart':
            return VideoEvent(eventType: VideoEventType.pipStart, key: key);

          case 'pipStop':
            return VideoEvent(eventType: VideoEventType.pipStop, key: key);

          case 'networkUsage':
            return VideoEvent(
              eventType: VideoEventType.networkUsage,
              key: key,
              bytesTransferred: (map['bytes'] as num?)?.toInt() ?? 0,
            );

          case 'connectivityChanged':
            return VideoEvent(
              eventType: VideoEventType.connectivityChanged,
              key: key,
              isNetworkAvailable: map['online'] as bool? ?? true,
            );

          default:
            return VideoEvent(eventType: VideoEventType.unknown, key: key);
        }
      });

  @override
  Widget buildView(int? textureId) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return UiKitView(
        viewType: 'com.jhomlala/better_player',
        creationParamsCodec: const StandardMessageCodec(),
        creationParams: {'textureId': textureId!},
      );
    } else {
      return Texture(textureId: textureId!);
    }
  }

  EventChannel _eventChannelFor(int? textureId) => EventChannel('better_player_channel/videoEvents$textureId');

  DurationRange _toDurationRange(dynamic value) {
    final List<dynamic> pair = value as List;
    return DurationRange(Duration(milliseconds: pair[0] as int), Duration(milliseconds: pair[1] as int));
  }
}

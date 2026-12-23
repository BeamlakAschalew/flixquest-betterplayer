import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/core/better_player_source_loading.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:better_player_plus/src/video_player/video_player_platform_interface.dart';
import 'package:flutter/foundation.dart';

/// Loads a network source, paused and without a picture on screen, before the
/// page that plays it exists, so that its first segments and decoder are
/// ready when that page opens.
///
/// Give it to [BetterPlayerController.setupDataSource], which plays on from
/// it if it holds the same source, whether or not it has finished loading. If
/// it failed, that setup loads the source as usual. [dispose] it when it is
/// not needed after all; once taken over, that does nothing.
class BetterPlayerWarmUp {
  BetterPlayerWarmUp(this.dataSource, {this.startPosition = Duration.zero, this.pinTrack})
    : _player = VideoPlayerController(bufferingConfiguration: dataSource.bufferingConfiguration) {
    _expiry = Timer(maxAge, dispose);
    _usage = _player.videoEventStreamController.stream.listen((event) {
      if (event.eventType == VideoEventType.networkUsage) _networkBytes += event.bytesTransferred ?? 0;
    });
    _loaded = _load();
    // Whoever takes this over awaits it; until then a failure is only noted.
    _loaded.then<void>((_) {}, onError: (Object _) => _failed = true);
  }

  /// Dropped if nothing has taken it over by then: links expire, and the
  /// memory is worth more elsewhere.
  static const maxAge = Duration(minutes: 2);

  final BetterPlayerDataSource dataSource;

  /// Where playback will start, and so where loading does.
  final Duration startPosition;

  /// The one of an adaptive source's tracks the player will be held to, if
  /// any. Media loaded at another quality would be thrown away. Not asked
  /// when [dataSource]'s selected resolution stands for a track by itself.
  final BetterPlayerAsmsTrack? Function(List<BetterPlayerAsmsTrack> tracks)? pinTrack;

  final VideoPlayerController _player;
  late final Future<void> _loaded;
  late final Timer _expiry;
  late final StreamSubscription<VideoEvent> _usage;
  BetterPlayerAsmsTrack? _pinnedTrack;
  int _networkBytes = 0;
  bool _loading = false;
  bool _failed = false;
  bool _taken = false;
  bool _used = false;
  bool _disposed = false;

  /// Whether a controller plays on from this instead of loading afresh.
  bool get used => _used;

  Future<void> _load() async {
    final track = await _trackToPin();
    await _player.created;
    if (_disposed) return;
    if (track != null) {
      _pinnedTrack = track;
      await _player.setTrackParameters(track.width, track.height, track.bitrate);
      if (_disposed) return;
    }
    _loading = true;
    await dataSource.loadInto(_player);
    if (startPosition > Duration.zero) await _player.seekTo(startPosition);
  }

  Future<BetterPlayerAsmsTrack?> _trackToPin() async {
    final source = dataSource;
    if (!source.isAsms || (pinTrack == null && !source.hasResolutionVariants)) return null;
    final playlist = await BetterPlayerAsmsUtils.getDataFromUrl(source.url, source.requestHeaders);
    if (playlist == null) return null;
    final tracks = (await BetterPlayerAsmsUtils.parse(playlist, source.url)).tracks ?? const [];
    return source.variantTrack(source.selectedResolution, tracks) ?? pinTrack?.call(tracks);
  }

  bool _holds(BetterPlayerDataSource other) {
    final source = dataSource;
    final (cache, otherCache) = (source.cacheConfiguration, other.cacheConfiguration);
    final (buffer, otherBuffer) = (source.bufferingConfiguration, other.bufferingConfiguration);
    return source.type == BetterPlayerDataSourceType.network &&
        other.type == BetterPlayerDataSourceType.network &&
        source.url == other.url &&
        mapEquals(source.requestHeaders, other.requestHeaders) &&
        source.videoFormat == other.videoFormat &&
        source.liveStream == other.liveStream &&
        source.overriddenDuration == other.overriddenDuration &&
        source.drmConfiguration == other.drmConfiguration &&
        source.notificationConfiguration == other.notificationConfiguration &&
        (cache?.useCache ?? false) == (otherCache?.useCache ?? false) &&
        cache?.key == otherCache?.key &&
        buffer.minBufferMs == otherBuffer.minBufferMs &&
        buffer.maxBufferMs == otherBuffer.maxBufferMs &&
        buffer.bufferForPlaybackMs == otherBuffer.bufferForPlaybackMs &&
        buffer.bufferForPlaybackAfterRebufferMs == otherBuffer.bufferForPlaybackAfterRebufferMs &&
        buffer.backBufferDurationMs == otherBuffer.backBufferDurationMs &&
        buffer.retainBackBufferFromKeyframe == otherBuffer.retainBackBufferFromKeyframe &&
        buffer.prioritizeTimeOverSizeThresholds == otherBuffer.prioritizeTimeOverSizeThresholds;
  }

  /// For [BetterPlayerController]: hands over the player when it is loading
  /// [source]. Otherwise, as when it failed or is still finding out which
  /// track to load, disposes this and returns null.
  @internal
  VideoPlayerController? takePlayer(BetterPlayerDataSource source) {
    if (_taken || _disposed) return null;
    if (!_loading || _failed || _player.value.hasError || !_holds(source)) {
      dispose();
      return null;
    }
    _taken = _used = true;
    _expiry.cancel();
    return _player;
  }

  /// For the controller that took the player: completes once it has the
  /// source ready at [startPosition].
  @internal
  Future<void> get loaded => _loaded;

  /// The quality the player is already held to.
  @internal
  BetterPlayerAsmsTrack? get pinnedTrack => _pinnedTrack;

  /// The network bytes the player reported before the controller listened.
  @internal
  int takeNetworkBytes() {
    unawaited(_usage.cancel());
    final bytes = _networkBytes;
    _networkBytes = 0;
    return bytes;
  }

  void dispose() {
    if (_taken || _disposed) return;
    _disposed = true;
    _expiry.cancel();
    unawaited(_usage.cancel());
    unawaited(_player.dispose());
  }
}

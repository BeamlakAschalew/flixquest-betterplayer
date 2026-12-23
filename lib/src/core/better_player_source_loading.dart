import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/core/better_player_utils.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:better_player_plus/src/video_player/video_player_platform_interface.dart';

/// How a data source is asked for and which of its variants plays, the same
/// for [BetterPlayerController] and [BetterPlayerWarmUp].
extension BetterPlayerSourceLoading on BetterPlayerDataSource {
  bool get isAsms =>
      BetterPlayerAsmsUtils.isDataSourceAsms(url) ||
      videoFormat == BetterPlayerVideoFormat.hls ||
      videoFormat == BetterPlayerVideoFormat.dash;

  Map<String, String?> get requestHeaders => <String, String?>{
    ...?headers,
    if (drmConfiguration?.drmType == BetterPlayerDrmType.token && drmConfiguration?.token != null)
      'Authorization': drmConfiguration!.token,
  };

  /// See [BetterPlayerController.hasResolutionVariantsForCurrentStream].
  bool get hasResolutionVariants =>
      resolutions != null && isAsms && resolutions!.values.where((other) => other == url).length > 1;

  /// The one of [tracks] that resolution [name] stands for, when it is one of
  /// the [hasResolutionVariants] entries. An "Auto" entry, or one without a
  /// height, is the adaptive track. A height the stream lacks falls back to
  /// the closest variant below it, or the lowest one.
  BetterPlayerAsmsTrack? variantTrack(String? name, List<BetterPlayerAsmsTrack> tracks) {
    if (name == null || !hasResolutionVariants) return null;
    if (resolutions![name] != url) return null;
    final label = resolutionDisplayNames?[name] ?? name;
    final height = BetterPlayerUtils.isAutomaticQualityLabel(label)
        ? null
        : BetterPlayerUtils.resolutionHeightFromLabel(label);
    if (height == null) return BetterPlayerAsmsTrack.defaultTrack();

    final variants = tracks.where((track) => (track.height ?? 0) > 0).toList();
    if (variants.isEmpty) return BetterPlayerAsmsTrack.defaultTrack();
    BetterPlayerAsmsTrack best(Iterable<BetterPlayerAsmsTrack> tracks, int Function(BetterPlayerAsmsTrack) score) =>
        tracks.reduce((a, b) => score(b) > score(a) ? b : a);
    final exact = variants.where((track) => track.height == height);
    if (exact.isNotEmpty) return best(exact, (track) => track.bitrate ?? 0);
    final below = variants.where((track) => track.height! < height);
    if (below.isNotEmpty) return best(below, (track) => track.height! * 100000000 + (track.bitrate ?? 0));
    return best(variants, (track) => -(track.height! * 100000000) + (track.bitrate ?? 0));
  }

  /// Has [player] load this network source, after [preRoll] when given.
  Future<void> loadInto(
    VideoPlayerController player, {
    BetterPlayerDataSource? preRoll,
    Duration contentStartPosition = Duration.zero,
  }) {
    final isLive = liveStream == true;
    final notification = notificationConfiguration;
    return player.setNetworkDataSource(
      url,
      headers: requestHeaders,
      // Live manifests are mutable and must always be reloaded upstream.
      useCache: !isLive && (cacheConfiguration?.useCache ?? false),
      maxCacheSize: cacheConfiguration?.maxCacheSize ?? 0,
      maxCacheFileSize: cacheConfiguration?.maxCacheFileSize ?? 0,
      // Android uses the FlixQuest offline cache key to select a local
      // Media3 source. Never let a live source accidentally select it.
      cacheKey: isLive ? null : cacheConfiguration?.key,
      showNotification: notification?.showNotification,
      title: notification?.title,
      author: notification?.author,
      imageUrl: notification?.imageUrl,
      notificationChannelName: notification?.notificationChannelName,
      overriddenDuration: overriddenDuration,
      formatHint: _formatOf(videoFormat),
      licenseUrl: drmConfiguration?.licenseUrl,
      certificateUrl: drmConfiguration?.certificateUrl,
      drmHeaders: drmConfiguration?.headers,
      activityName: notification?.activityName,
      clearKey: drmConfiguration?.clearKey,
      videoExtension: videoExtension,
      isLive: isLive,
      preRollDataSource: preRoll == null
          ? null
          : DataSource(
              sourceType: DataSourceType.network,
              uri: preRoll.url,
              formatHint: _formatOf(preRoll.videoFormat),
              headers: preRoll.headers,
              useCache: preRoll.cacheConfiguration?.useCache ?? false,
              maxCacheSize: preRoll.cacheConfiguration?.maxCacheSize,
              maxCacheFileSize: preRoll.cacheConfiguration?.maxCacheFileSize,
              cacheKey: preRoll.cacheConfiguration?.key,
              videoExtension: preRoll.videoExtension,
            ),
      contentStartPosition: contentStartPosition,
    );
  }

  static VideoFormat? _formatOf(BetterPlayerVideoFormat? format) => switch (format) {
    null => null,
    BetterPlayerVideoFormat.dash => VideoFormat.dash,
    BetterPlayerVideoFormat.hls => VideoFormat.hls,
    BetterPlayerVideoFormat.ss => VideoFormat.ss,
    BetterPlayerVideoFormat.other => VideoFormat.other,
  };
}

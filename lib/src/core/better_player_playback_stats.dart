/// How the picture has played, read once from the platform player when the
/// app reports a session. Unknown values are null; platforms that do not
/// measure them (iOS) give no stats at all.
class BetterPlayerPlaybackStats {
  const BetterPlayerPlaybackStats({
    this.droppedFrames,
    this.renderedFrames,
    this.videoBitrate,
    this.videoCodec,
    this.frameRate,
    this.bandwidthEstimate,
  });

  /// Reads the platform's answer, ignoring anything of the wrong type.
  factory BetterPlayerPlaybackStats.fromMap(Map<Object?, Object?> map) {
    int? integer(String key) => switch (map[key]) {
          final int value => value,
          final double value => value.round(),
          _ => null,
        };
    final codec = map['videoCodec'];
    final frameRate = map['frameRate'];
    return BetterPlayerPlaybackStats(
      droppedFrames: integer('droppedFrames'),
      renderedFrames: integer('renderedFrames'),
      videoBitrate: integer('videoBitrate'),
      videoCodec: codec is String && codec.isNotEmpty ? codec : null,
      frameRate: frameRate is num ? frameRate.toDouble() : null,
      bandwidthEstimate: integer('bandwidthEstimate'),
    );
  }

  /// Frames the decoder dropped or rendered, over every source the player
  /// has had.
  final int? droppedFrames, renderedFrames;

  /// The playing video track's declared bitrate, in bits per second.
  final int? videoBitrate;

  /// The playing video track's MIME type, such as `video/hevc`.
  final String? videoCodec;

  /// The playing video track's frame rate.
  final double? frameRate;

  /// The player's estimate of the network's bandwidth, in bits per second.
  final int? bandwidthEstimate;
}

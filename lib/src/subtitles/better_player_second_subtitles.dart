import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/core/better_player_utils.dart';
import 'package:better_player_plus/src/subtitles/better_player_subtitle.dart';
import 'package:better_player_plus/src/subtitles/better_player_subtitles_factory.dart';

/// The second subtitles, drawn under the ones the viewer picked, for watching
/// in two languages.
class BetterPlayerSecondSubtitles {
  BetterPlayerSubtitlesSource? _source;
  final List<BetterPlayerSubtitle> lines = [];
  final Set<String> _loadedSegments = {};
  bool _loadingSegments = false;

  /// Lets a newer choice drop what an older one was still loading.
  int _generation = 0;

  BetterPlayerSubtitlesSource? get source => _source;

  /// Shows [source] and returns whether it has anything to show. Segmented
  /// sources load as they play, so for those there is nothing to tell yet.
  Future<bool> show(BetterPlayerSubtitlesSource source) async {
    clear();
    _source = source;
    if (source.asmsIsSegmented ?? false) return true;
    final generation = _generation;
    var loaded = <BetterPlayerSubtitle>[];
    try {
      loaded = await BetterPlayerSubtitlesFactory.parseSubtitles(source);
    } on Exception catch (exception) {
      BetterPlayerUtils.log('Second subtitles failed: $exception');
    }
    if (generation != _generation) return true;
    if (loaded.isEmpty) {
      clear();
      return false;
    }
    lines.addAll(loaded);
    return true;
  }

  void clear() {
    _generation++;
    _source = null;
    lines.clear();
    _loadedSegments.clear();
    _loadingSegments = false;
  }

  /// Loads the segments of a segmented source around [position].
  Future<void> loadAround(Duration position) async {
    final source = _source;
    if (source == null || _loadingSegments || !(source.asmsIsSegmented ?? false)) return;
    final urls = source.segmentUrlsAround(position, except: _loadedSegments);
    if (urls.isEmpty) return;
    _loadingSegments = true;
    final generation = _generation;
    try {
      // One at a time, so the lines being spoken now do not wait for later ones.
      for (final url in urls) {
        final loaded = await BetterPlayerSubtitlesFactory.parseSubtitles(
          BetterPlayerSubtitlesSource(type: source.type, headers: source.headers, urls: [url]),
        );
        if (generation != _generation) return;
        lines.addAll(loaded);
        _loadedSegments.add(url);
      }
    } on Exception catch (exception) {
      BetterPlayerUtils.log('Second subtitles failed: $exception');
    } finally {
      if (generation == _generation) _loadingSegments = false;
    }
  }
}

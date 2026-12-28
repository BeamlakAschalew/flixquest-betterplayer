import 'dart:async';
import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/subtitles/better_player_subtitle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

class BetterPlayerSubtitlesDrawer extends StatefulWidget {
  const BetterPlayerSubtitlesDrawer({
    super.key,
    required this.subtitles,
    required this.betterPlayerController,
    this.betterPlayerSubtitlesConfiguration,
    required this.playerVisibilityStream,
    this.isFullScreen = false,
  });
  final List<BetterPlayerSubtitle> subtitles;
  final BetterPlayerController betterPlayerController;
  final BetterPlayerSubtitlesConfiguration? betterPlayerSubtitlesConfiguration;
  final Stream<bool> playerVisibilityStream;
  final bool isFullScreen;

  @override
  State<BetterPlayerSubtitlesDrawer> createState() => _BetterPlayerSubtitlesDrawerState();
}

class _BetterPlayerSubtitlesDrawerState extends State<BetterPlayerSubtitlesDrawer> {
  final RegExp htmlRegExp =
      // ignore: unnecessary_raw_strings
      RegExp(r'<[^>]*>', multiLine: true);
  late TextStyle _innerTextStyle;
  late TextStyle _outerTextStyle;

  VideoPlayerValue? _latestValue;
  BetterPlayerSubtitlesConfiguration? _configuration;
  bool _playerVisible = false;

  ///Stream used to detect if play controls are visible or not
  late StreamSubscription _visibilityStreamSubscription;

  @override
  void initState() {
    _visibilityStreamSubscription = widget.playerVisibilityStream.listen((state) {
      setState(() {
        _playerVisible = state;
      });
    });

    if (widget.betterPlayerSubtitlesConfiguration != null) {
      _configuration = widget.betterPlayerSubtitlesConfiguration;
    } else {
      _configuration = setupDefaultConfiguration();
    }

    widget.betterPlayerController.videoPlayerController!.addListener(_updateState);
    widget.betterPlayerController.subtitleOffsetListenable.addListener(_updateSubtitleOffset);

    _outerTextStyle = TextStyle(
      fontSize: _configuration!.fontSize,
      fontFamily: _configuration!.fontFamily,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _configuration!.outlineSize
        ..color = _configuration!.outlineColor,
    );

    _innerTextStyle = TextStyle(
      fontFamily: _configuration!.fontFamily,
      color: _configuration!.fontColor,
      fontSize: _configuration!.fontSize,
    );

    super.initState();
  }

  @override
  void dispose() {
    widget.betterPlayerController.videoPlayerController!.removeListener(_updateState);
    widget.betterPlayerController.subtitleOffsetListenable.removeListener(_updateSubtitleOffset);
    _visibilityStreamSubscription.cancel();
    super.dispose();
  }

  void _updateSubtitleOffset() {
    if (mounted) setState(() {});
  }

  ///Called when player state has changed, i.e. new player position, etc.
  void _updateState() {
    if (mounted) {
      setState(() {
        _latestValue = widget.betterPlayerController.videoPlayerController!.value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Picture in Picture shows the video alone.
    if (_latestValue?.isPip ?? false) {
      widget.betterPlayerController.renderedSubtitle = null;
      return const SizedBox.shrink();
    }

    final BetterPlayerSubtitle? subtitle = _cueNow(widget.betterPlayerController.subtitlesLines);
    widget.betterPlayerController.renderedSubtitle = subtitle;
    final second = _mainSubtitlesOn ? _cueNow(widget.betterPlayerController.secondSubtitlesLines) : null;
    final List<Widget> textWidgets = [
      for (final text in subtitle?.texts ?? const <String>[]) _buildSubtitleTextWidget(text),
      for (final text in second?.texts ?? const <String>[]) _buildSubtitleTextWidget(text, second: true),
    ];

    // Calculate bottom padding
    final double bottomPadding = _playerVisible && widget.isFullScreen
        ? _configuration!.bottomPadding + 70
        : _playerVisible && !widget.isFullScreen
        ? _configuration!.bottomPadding + 25
        : _configuration!.bottomPadding;

    return SizedBox(
      height: double.infinity,
      width: double.infinity,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: bottomPadding,
          left: _configuration!.leftPadding,
          right: _configuration!.rightPadding,
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: textWidgets),
      ),
    );
  }

  bool get _mainSubtitlesOn {
    final source = widget.betterPlayerController.betterPlayerSubtitlesSource;
    return source != null && source.type != BetterPlayerSubtitlesSourceType.none;
  }

  BetterPlayerSubtitle? _cueNow(List<BetterPlayerSubtitle> lines) {
    if (_latestValue == null) {
      return null;
    }

    // Moving the cue timeline backwards delays subtitles; moving it forwards
    // shows them earlier.
    final Duration position = _latestValue!.position - widget.betterPlayerController.subtitleOffset;
    for (final BetterPlayerSubtitle subtitle in lines) {
      if (subtitle.start! <= position && subtitle.end! >= position) {
        return subtitle;
      }
    }
    return null;
  }

  Widget _buildSubtitleTextWidget(String subtitleText, {bool second = false}) => Row(
    children: [
      Expanded(
        child: Align(alignment: _configuration!.alignment, child: _getTextWithStroke(subtitleText, second)),
      ),
    ],
  );

  Widget _getTextWithStroke(String subtitleText, bool second) => ColoredBox(
    color: _configuration!.backgroundColor,
    child: Stack(
      children: [
        if (_configuration!.outlineEnabled) _buildHtmlWidget(subtitleText, _outerTextStyle) else const SizedBox(),
        _buildHtmlWidget(
          subtitleText,
          second ? _innerTextStyle.copyWith(color: _configuration!.secondFontColor) : _innerTextStyle,
        ),
      ],
    ),
  );

  Widget _buildHtmlWidget(String text, TextStyle textStyle) => HtmlWidget(text, textStyle: textStyle);

  BetterPlayerSubtitlesConfiguration setupDefaultConfiguration() => const BetterPlayerSubtitlesConfiguration();
}

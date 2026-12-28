import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/core/better_player_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class BetterPlayerTvControlsController {
  _BetterPlayerTvControlsState? _state;

  bool get controlsVisible => _state?._visible ?? false;

  bool handleBack() => _state?._handleExternalBack() ?? false;

  /// For a panel the app shows over the player, which keeps the remote's keys
  /// from the controls: plays or pauses on the remote's media keys and leaves
  /// the panel its focus. Seeking keys are claimed but do nothing.
  KeyEventResult handleMediaKey(KeyEvent event) {
    final state = _state;
    if (state == null || !state._isMediaKey(event.logicalKey)) return KeyEventResult.ignored;
    state._handleMediaKey(event, covered: true);
    return KeyEventResult.handled;
  }

  void show({bool restorePreviousFocus = false}) =>
      _state?._showFromController(restorePreviousFocus: restorePreviousFocus);

  void hide({bool preserveFocus = false}) => _state?._hideFromController(preserveFocus: preserveFocus);
}

class BetterPlayerTvControls extends StatefulWidget {
  const BetterPlayerTvControls({
    required this.controller,
    required this.onControlsVisibilityChanged,
    this.accentColor,
    this.controlsController,
    this.onExit,
    super.key,
  });

  final BetterPlayerController controller;
  final Function(bool) onControlsVisibilityChanged;
  final Color? accentColor;
  final BetterPlayerTvControlsController? controlsController;
  final VoidCallback? onExit;

  @override
  State<BetterPlayerTvControls> createState() => _BetterPlayerTvControlsState();
}

class _BetterPlayerTvControlsState extends State<BetterPlayerTvControls> {
  late final FocusNode _rootFocus;
  late final FocusNode _playFocus;
  late final FocusNode _timelineFocus;
  final GlobalKey<BetterPlayerTvProgressBarState> _timeline = GlobalKey<BetterPlayerTvProgressBarState>();
  final Map<String, FocusNode> _buttonFocusNodes = <String, FocusNode>{};
  List<FocusNode> _buttonOrder = const <FocusNode>[];
  Timer? _hideTimer;
  VideoPlayerValue _value = VideoPlayerValue.uninitialized();
  _TvMenuData? _menu;
  _TvMenuData? _loadingSubtitleMenu;
  int? _loadingSubtitleIndex;
  final List<_TvMenuData> _menuHistory = <_TvMenuData>[];
  ValueNotifier<VideoPlayerValue>? _attachedVideoController;
  FocusNode? _menuReturnFocus;
  FocusNode? _overlayReturnFocus;
  bool _visible = true;
  bool _timelineEditing = false;

  BetterPlayerControlsConfiguration get _configuration => widget.controller.betterPlayerControlsConfiguration;

  BetterPlayerControlsStrings get _strings => _configuration.strings;

  Color get _accent => widget.accentColor ?? _configuration.progressBarPlayedColor;

  @override
  void initState() {
    super.initState();
    _rootFocus = FocusNode(debugLabel: 'BetterPlayer TV controls root');
    _playFocus = FocusNode(debugLabel: 'BetterPlayer TV play pause');
    _timelineFocus = FocusNode(debugLabel: 'BetterPlayer TV timeline');
    widget.controlsController?._state = this;
    _visible = _configuration.showControlsOnInitialize;
    widget.controller.addEventsListener(_onPlayerEvent);
    _attachVideoListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _setVisibility(_visible);
      if (_visible) _playFocus.requestFocus();
      _restartHideTimer();
    });
  }

  @override
  void didUpdateWidget(BetterPlayerTvControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controlsController, widget.controlsController)) {
      if (identical(oldWidget.controlsController?._state, this)) {
        oldWidget.controlsController?._state = null;
      }
      widget.controlsController?._state = this;
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeEventsListener(_onPlayerEvent);
      _attachedVideoController?.removeListener(_onVideoValue);
      _attachedVideoController = null;
      widget.controller.addEventsListener(_onPlayerEvent);
      _attachVideoListener();
    }
  }

  void _attachVideoListener() {
    final controller = widget.controller.videoPlayerController;
    if (identical(_attachedVideoController, controller)) return;
    _attachedVideoController?.removeListener(_onVideoValue);
    _attachedVideoController = controller;
    controller?.addListener(_onVideoValue);
    _onVideoValue();
  }

  void _onPlayerEvent(BetterPlayerEvent event) {
    _attachVideoListener();
    if (mounted) _onVideoValue();
  }

  void _onVideoValue() {
    final value = _attachedVideoController?.value;
    if (value != null && mounted) setState(() => _value = value);
  }

  FocusNode _buttonNode(String id) =>
      _buttonFocusNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'BetterPlayer TV $id'));

  KeyEventResult _handleButtonKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final direction = event.logicalKey == LogicalKeyboardKey.arrowRight
        ? 1
        : event.logicalKey == LogicalKeyboardKey.arrowLeft
        ? -1
        : 0;
    if (direction == 0) return KeyEventResult.ignored;
    _restartHideTimer();
    final focusedNode = FocusManager.instance.primaryFocus;
    final index = _buttonOrder.indexOf(focusedNode ?? node);
    final targetIndex = index + direction;
    if (index < 0 || targetIndex < 0 || targetIndex >= _buttonOrder.length) {
      return KeyEventResult.handled;
    }
    _buttonOrder[targetIndex].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.controller.removeEventsListener(_onPlayerEvent);
    _attachedVideoController?.removeListener(_onVideoValue);
    _rootFocus.dispose();
    _playFocus.dispose();
    _timelineFocus.dispose();
    for (final node in _buttonFocusNodes.values) {
      if (!identical(node, _playFocus)) node.dispose();
    }
    if (identical(widget.controlsController?._state, this)) {
      widget.controlsController?._state = null;
    }
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (_isMediaKey(event.logicalKey)) {
      _handleMediaKey(event, covered: _menu != null);
      // Claimed whole, key up and repeats too: Android passes a media key the
      // app leaves alone to whichever other app played last.
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (_isBack(key)) {
      if (!_handleExternalBack()) {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }

    if (!_visible && _isActivate(key) && _configuration.introDbSkipAvailable?.call() == true) {
      final onSkip = _configuration.onIntroDbSkip;
      if (onSkip != null) {
        onSkip();
        return KeyEventResult.handled;
      }
    }
    // OK on a bare picture only brings the controls back; pausing takes a
    // second press on the focused Play button, or the remote's play key.
    if (!_visible && _isActivate(key)) {
      _setVisibility(true);
      _requestPlayFocus();
      return KeyEventResult.handled;
    }
    // The app may claim a direction (or channel) key first: a live player
    // zaps with Up and Down.
    if (!_visible &&
        (_isDirectional(key) || key == LogicalKeyboardKey.channelUp || key == LogicalKeyboardKey.channelDown) &&
        _configuration.onHiddenTvKey?.call(key) == true) {
      return KeyEventResult.handled;
    }
    // Left and Right from a bare picture scrub straight away, the way a
    // Netflix remote does; Up and Down only bring the controls back.
    final seekable = !_isLive && (_value.duration ?? Duration.zero) > Duration.zero;
    if (!_visible && seekable && (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight)) {
      _scrub(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (!_visible && _isDirectional(key)) {
      _setVisibility(true);
      _requestPlayFocus();
      return KeyEventResult.handled;
    }
    if (_visible) _restartHideTimer();
    return KeyEventResult.ignored;
  }

  bool _isMediaKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.mediaPlayPause ||
      key == LogicalKeyboardKey.mediaPlay ||
      key == LogicalKeyboardKey.mediaPause ||
      _mediaSeekSteps(key) != 0;

  /// Which way a remote's transport key seeks, or 0 when it does not.
  int _mediaSeekSteps(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.mediaRewind || key == LogicalKeyboardKey.mediaSkipBackward) return -1;
    if (key == LogicalKeyboardKey.mediaFastForward || key == LogicalKeyboardKey.mediaSkipForward) return 1;
    return 0;
  }

  /// While the picture is [covered] by a menu or panel, that keeps the focus
  /// and only play and pause act.
  void _handleMediaKey(KeyEvent event, {required bool covered}) {
    final key = event.logicalKey;
    final steps = _mediaSeekSteps(key);
    if (steps != 0) {
      // Held down, it keeps scrubbing, as Left and Right do on the timeline.
      if (event is! KeyUpEvent && !covered) _scrub(steps);
      return;
    }
    if (event is! KeyDownEvent) return;
    final play = key == LogicalKeyboardKey.mediaPlayPause ? !_value.isPlaying : key == LogicalKeyboardKey.mediaPlay;
    if (play != _value.isPlaying) unawaited(_togglePlayback());
    if (covered) return;
    _setVisibility(true);
    _requestPlayFocus();
  }

  /// Shows the controls and moves the timeline's preview by [steps].
  void _scrub(int steps) {
    if (_isLive || (_value.duration ?? Duration.zero) <= Duration.zero) return;
    _setVisibility(true);
    // The timeline leaves the focus tree with the controls, so it can only
    // take focus once they are back.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        _timelineFocus.requestFocus();
        _timeline.currentState?.nudge(steps);
      })
      ..ensureVisualUpdate();
  }

  bool _isBack(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.browserBack;

  bool _isActivate(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.gameButtonA;

  bool _isDirectional(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight;

  bool _handleExternalBack() {
    if (_menu != null) {
      _handleMenuBack();
      return true;
    }
    if (_visible) {
      _setVisibility(false);
      return true;
    }
    return false;
  }

  void _showFromController({required bool restorePreviousFocus}) {
    _setVisibility(true);
    final target = restorePreviousFocus ? _overlayReturnFocus : null;
    _overlayReturnFocus = null;
    _requestControlFocus(target);
  }

  void _hideFromController({required bool preserveFocus}) {
    if (preserveFocus && _visible && _overlayReturnFocus == null) {
      final currentFocus = FocusManager.instance.primaryFocus;
      if (currentFocus != null && currentFocus != _rootFocus && currentFocus.context != null) {
        _overlayReturnFocus = currentFocus;
      }
    }
    _setVisibility(false);
  }

  void _requestPlayFocus() {
    _requestControlFocus(_playFocus);
  }

  void _requestControlFocus(FocusNode? preferred) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = preferred != null && preferred.context != null && preferred.canRequestFocus
          ? preferred
          : _playFocus;
      target.requestFocus();
    });
  }

  void _setVisibility(bool visible) {
    if (_visible != visible && mounted) setState(() => _visible = visible);
    widget.onControlsVisibilityChanged(visible);
    widget.controller.toggleControlsVisibility(visible);
    if (!visible) {
      _hideTimer?.cancel();
      // A sheet or dialog the app opened over the player owns the remote;
      // taking focus back under it would leave the D-pad driving the picture.
      if (!mounted || (ModalRoute.isCurrentOf(context) ?? true)) _rootFocus.requestFocus();
    } else {
      _restartHideTimer();
    }
  }

  void _restartHideTimer() {
    _hideTimer?.cancel();
    if (!_visible || _menu != null || _timelineEditing) return;
    // Long enough to read at a distance, short enough to get out of the way.
    final configured = _configuration.controlsHideTime;
    final duration = configured < const Duration(seconds: 3) ? const Duration(seconds: 3) : configured;
    _hideTimer = Timer(duration, () {
      if (mounted && _menu == null && !_timelineEditing) {
        _setVisibility(false);
      }
    });
  }

  Future<void> _togglePlayback() async {
    if (_value.isPlaying) {
      await widget.controller.requestPause();
    } else {
      await widget.controller.requestPlay();
    }
    _restartHideTimer();
  }

  Future<void> _seekBy(Duration delta) async {
    final duration = _value.duration;
    if (duration == null) return;
    final targetMs = (_value.position + delta).inMilliseconds.clamp(0, duration.inMilliseconds);
    await widget.controller.requestSeekTo(Duration(milliseconds: targetMs));
    _restartHideTimer();
  }

  void _openMenu(String title, List<BetterPlayerTvMenuItem> items, {bool nested = false}) {
    _hideTimer?.cancel();
    if (_menu == null) {
      _menuReturnFocus = FocusManager.instance.primaryFocus;
      _menuHistory.clear();
    } else if (nested) {
      _menuHistory.add(_menu!);
    } else {
      _menuHistory.clear();
    }
    setState(() => _menu = _TvMenuData(title, items));
  }

  void _handleMenuBack() {
    if (_menuHistory.isEmpty) {
      _closeMenu();
      return;
    }
    setState(() => _menu = _menuHistory.removeLast());
  }

  void _closeMenu({bool restoreFocus = true}) {
    final returnFocus = _menuReturnFocus;
    _menuReturnFocus = null;
    _menuHistory.clear();
    setState(() => _menu = null);
    if (restoreFocus) _requestControlFocus(returnFocus);
    _restartHideTimer();
  }

  void _openSettings() {
    final items = <BetterPlayerTvMenuItem>[
      if (_configuration.enablePlaybackSpeed)
        BetterPlayerTvMenuItem(
          label: _strings.playbackSpeed,
          subtitle: '${_value.speed}×',
          icon: PhosphorIcons.gauge(),
          showsNext: true,
          onSelected: () => _openSpeedMenu(nested: true),
        ),
      if (_configuration.enableSubtitles)
        BetterPlayerTvMenuItem(
          label: _strings.subtitles,
          subtitle: _subtitleLabel(),
          icon: PhosphorIcons.closedCaptioning(),
          showsNext: true,
          onSelected: () => _openSubtitlesMenu(nested: true),
        ),
      if (_configuration.enableAudioTracks)
        BetterPlayerTvMenuItem(
          label: _strings.audioTrack,
          subtitle: _audioLabel(),
          icon: PhosphorIcons.waveform(),
          showsNext: true,
          onSelected: () => _openAudioMenu(nested: true),
        ),
      if (_configuration.enableQualities)
        BetterPlayerTvMenuItem(
          label: _strings.quality,
          subtitle: _qualityLabel(),
          icon: PhosphorIcons.highDefinition(),
          showsNext: true,
          onSelected: () => _openQualityMenu(nested: true),
        ),
      for (final item in _configuration.overflowMenuCustomItems)
        BetterPlayerTvMenuItem(
          label: item.title,
          icon: item.icon,
          showsNext: true,
          onSelected: () async {
            final returnFocus = _menuReturnFocus;
            _closeMenu(restoreFocus: false);
            _overlayReturnFocus = returnFocus;
            final result = item.onClicked();
            if (result is Future<dynamic>) {
              _hideTimer?.cancel();
              try {
                await result;
              } finally {
                _restoreOverlayFocus();
              }
            }
          },
        ),
    ];
    _openMenu(_strings.playerSettings, items);
  }

  void _restoreOverlayFocus() {
    if (!mounted || _menu != null) return;
    final target = _overlayReturnFocus;
    _overlayReturnFocus = null;
    _setVisibility(true);
    _requestControlFocus(target);
  }

  void _openSpeedMenu({bool nested = false}) {
    final current = _value.speed;
    _openMenu(
      _strings.playbackSpeed,
      _configuration.playbackSpeeds
          .where((speed) => speed > 0 && speed <= 2)
          .map(
            (speed) => BetterPlayerTvMenuItem(
              label: '${_number(speed)}×',
              icon: speed == 1 ? PhosphorIcons.play() : PhosphorIcons.gauge(),
              selected: speed == current,
              onSelected: () {
                widget.controller.requestSetSpeed(speed);
                _closeMenu();
              },
            ),
          )
          .toList(growable: false),
      nested: nested,
    );
  }

  void _openSubtitlesMenu({bool nested = false}) {
    final selected = widget.controller.betterPlayerSubtitlesSource;
    final sources = <BetterPlayerSubtitlesSource>[
      BetterPlayerSubtitlesSource(type: BetterPlayerSubtitlesSourceType.none),
      ...widget.controller.betterPlayerSubtitlesSourceList.where(
        (source) => source.type != BetterPlayerSubtitlesSourceType.none,
      ),
    ];
    _openMenu(
      _strings.subtitles,
      sources
          .asMap()
          .entries
          .map((entry) {
            final source = entry.value;
            final off = source.type == BetterPlayerSubtitlesSourceType.none;
            final isSelected = off
                ? selected == null || selected.type == BetterPlayerSubtitlesSourceType.none
                : identical(source, selected) || source == selected;
            return BetterPlayerTvMenuItem(
              label: off
                  ? _strings.off
                  : source.name?.trim().isNotEmpty == true && source.name != 'Default subtitles'
                  ? source.name!.trim()
                  : _strings.subtitleBy(entry.key),
              icon: off ? PhosphorIcons.subtitlesSlash() : PhosphorIcons.closedCaptioning(),
              selected: isSelected,
              onSelected: () async {
                if (_loadingSubtitleIndex != null) return;
                final menu = _menu;
                setState(() {
                  _loadingSubtitleMenu = menu;
                  _loadingSubtitleIndex = entry.key;
                });
                try {
                  await widget.controller.selectSubtitlesSource(source);
                  // Back can dismiss the picker while the request is pending.
                  if (mounted && identical(_menu, menu)) _closeMenu();
                } finally {
                  if (mounted) {
                    setState(() {
                      _loadingSubtitleMenu = null;
                      _loadingSubtitleIndex = null;
                    });
                  }
                }
              },
            );
          })
          .toList(growable: false),
      nested: nested,
    );
  }

  void _openAudioMenu({bool nested = false}) {
    final tracks = widget.controller.betterPlayerAsmsAudioTracks ?? const [];
    final selected = widget.controller.betterPlayerAsmsAudioTrack;
    _openMenu(
      _strings.audioTrack,
      tracks.isEmpty
          ? <BetterPlayerTvMenuItem>[
              BetterPlayerTvMenuItem(
                label: _strings.defaultAudio,
                icon: PhosphorIcons.waveform(),
                selected: true,
                onSelected: _closeMenu,
              ),
            ]
          : tracks
                .map(
                  (track) => BetterPlayerTvMenuItem(
                    label: track.label?.trim().isNotEmpty == true
                        ? track.label!.trim()
                        : track.language?.toUpperCase() ?? _strings.audioTrack,
                    subtitle: track.language,
                    icon: PhosphorIcons.waveform(),
                    selected:
                        identical(track, selected) ||
                        (track.id == selected?.id && track.language == selected?.language),
                    onSelected: () {
                      widget.controller.setAudioTrack(track);
                      _closeMenu();
                    },
                  ),
                )
                .toList(growable: false),
      nested: nested,
    );
  }

  void _openQualityMenu({bool nested = false}) {
    final items = <BetterPlayerTvMenuItem>[];
    final controller = widget.controller;
    // Sources that pin this stream's variants already list every row it has.
    final tracks = controller.hasResolutionVariantsForCurrentStream
        ? const <BetterPlayerAsmsTrack>[]
        : controller.betterPlayerAsmsTracks;
    final selectedTrack = controller.betterPlayerAsmsTrack;
    final listedSource = _listedSourceName;
    final listedSourceIsAuto =
        listedSource != null &&
        BetterPlayerUtils.isAutomaticQualityLabel(
          controller.betterPlayerDataSource?.resolutionDisplayNames?[listedSource] ?? listedSource,
        );
    for (final track in tracks) {
      final automatic = (track.width ?? 0) == 0 && (track.height ?? 0) == 0 && (track.bitrate ?? 0) == 0;
      // A listed "Auto" source already stands for adaptive playback.
      if (automatic && listedSourceIsAuto) continue;
      final selected =
          listedSource == null &&
          (automatic ? selectedTrack == null || selectedTrack == track : selectedTrack == track);
      items.add(
        BetterPlayerTvMenuItem(
          label: automatic
              ? _strings.automatic
              : (track.height ?? 0) > 0
              ? '${track.height}p'
              : '${((track.bitrate ?? 0) / 1000).round()} kbps',
          subtitle: automatic || (track.bitrate ?? 0) <= 0
              ? null
              : '${((track.bitrate ?? 0) / 1000000).toStringAsFixed(1)} Mbps',
          icon: automatic ? PhosphorIcons.magicWand() : PhosphorIcons.monitorPlay(),
          selected: selected,
          onSelected: () {
            widget.controller.setTrack(track);
            _closeMenu();
          },
        ),
      );
    }
    widget.controller.betterPlayerDataSource?.resolutions?.forEach((name, url) {
      final selected = name == widget.controller.betterPlayerResolutionName;
      final displayName = widget.controller.betterPlayerDataSource?.resolutionDisplayNames?[name] ?? name;
      final description = widget.controller.betterPlayerDataSource?.resolutionDescriptions?[name];
      final detectedDetails = selected && BetterPlayerUtils.resolutionHeightFromLabel(displayName) == null
          ? _detectedQualityDetails()
          : null;
      final subtitleParts = <String>[
        if (description?.trim().isNotEmpty == true) description!.trim(),
        if (detectedDetails != null) detectedDetails,
      ];
      items.add(
        BetterPlayerTvMenuItem(
          label: displayName,
          subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' • '),
          icon: PhosphorIcons.monitorPlay(),
          selected: selected,
          onSelected: () async {
            try {
              await widget.controller.setResolution(url, name: name);
            } catch (_) {
              // Shown as the player's error.
            }
            if (mounted) _closeMenu();
          },
        ),
      );
    });
    if (items.isEmpty) {
      items.add(
        BetterPlayerTvMenuItem(
          label: _qualityLabel(),
          icon: widget.controller.betterPlayerResolutionName == null
              ? PhosphorIcons.magicWand()
              : PhosphorIcons.monitorPlay(),
          selected: true,
          onSelected: _closeMenu,
        ),
      );
    }
    _openMenu(_strings.videoQuality, items, nested: nested);
  }

  void _openCropMenu({bool nested = false}) {
    final current = widget.controller.getFit();
    _openMenu(_strings.cropAndFit, <BetterPlayerTvMenuItem>[
      BetterPlayerTvMenuItem(
        label: _strings.fit,
        subtitle: _strings.fitDescription,
        icon: PhosphorIcons.arrowsIn(),
        selected: current == BoxFit.contain,
        onSelected: () => _selectCropMode(BoxFit.contain),
      ),
      BetterPlayerTvMenuItem(
        label: _strings.cropToFill,
        subtitle: _strings.cropToFillDescription,
        icon: PhosphorIcons.crop(),
        selected: current == BoxFit.cover,
        onSelected: () => _selectCropMode(BoxFit.cover),
      ),
      BetterPlayerTvMenuItem(
        label: _strings.stretch,
        subtitle: _strings.stretchDescription,
        icon: PhosphorIcons.arrowsOut(),
        selected: current == BoxFit.fill,
        onSelected: () => _selectCropMode(BoxFit.fill),
      ),
    ], nested: nested);
  }

  void _selectCropMode(BoxFit fit) {
    widget.controller.setOverriddenFit(fit);
    _closeMenu();
  }

  String _subtitleLabel() {
    final source = widget.controller.betterPlayerSubtitlesSource;
    if (source == null || source.type == BetterPlayerSubtitlesSourceType.none) {
      return _strings.off;
    }
    return source.name?.trim().isNotEmpty == true && source.name != 'Default subtitles'
        ? source.name!.trim()
        : _strings.on;
  }

  String _audioLabel() {
    final track = widget.controller.betterPlayerAsmsAudioTrack;
    return track?.label?.trim().isNotEmpty == true
        ? track!.label!.trim()
        : track?.language?.toUpperCase() ?? _strings.defaultLabel;
  }

  /// The selected provider source, when it is one of the listed sources. A
  /// lone source is not listed, so the stream's own rows stand in for it.
  String? get _listedSourceName {
    final name = widget.controller.betterPlayerResolutionName;
    if (name == null || name.trim().isEmpty) return null;
    return widget.controller.betterPlayerDataSource?.resolutions?.containsKey(name) == true ? name : null;
  }

  String _qualityLabel() {
    final detectedHeight = BetterPlayerUtils.detectedVideoHeight(widget.controller.videoPlayerController?.value.size);
    // A lone adaptive source is described by its stream rows, not its name.
    final resolutionName =
        _listedSourceName ??
        (widget.controller.betterPlayerAsmsTracks.isEmpty ? widget.controller.betterPlayerResolutionName : null);
    if (resolutionName?.trim().isNotEmpty == true) {
      final displayName =
          widget.controller.betterPlayerDataSource?.resolutionDisplayNames?[resolutionName] ?? resolutionName!;
      if (detectedHeight != null && BetterPlayerUtils.resolutionHeightFromLabel(displayName) == null) {
        return '${displayName.trim()} • ${detectedHeight}p';
      }
      return displayName.trim();
    }
    final track = widget.controller.betterPlayerAsmsTrack;
    if (track == null || (track.height ?? 0) == 0) {
      return detectedHeight == null ? _strings.automatic : '${_strings.automatic} • ${detectedHeight}p';
    }
    return '${track.height}p';
  }

  String? _detectedQualityDetails() {
    final size = widget.controller.videoPlayerController?.value.size;
    final height = BetterPlayerUtils.detectedVideoHeight(size);
    final dimensions = BetterPlayerUtils.detectedVideoDimensions(size);
    if (height == null || dimensions == null) return null;
    return _strings.detectedQualityDetails(height, dimensions);
  }

  String _number(double value) => value % 1 == 0 ? value.toStringAsFixed(0) : value.toString();

  bool get _isLive => widget.controller.isLiveStream();

  bool get _loading =>
      _value.isBuffering || _recovering || (_value.isLoadingFirstFrame && _value.isPlaying && !_value.hasError);

  Duration get _bufferedEnd {
    if (_value.buffered.isEmpty) return Duration.zero;
    return _value.buffered.last.end;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _rootFocus,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _setVisibility(true);
          _requestPlayFocus();
        },
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildControls(),
            // A failure the player is still recovering from shows as loading.
            if (_loading)
              const Center(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                ),
              ),
            if (!_value.isNetworkAvailable && widget.controller.streamsOverNetwork && _loading) _buildNetworkWait(),
            if (_value.hasError && !_recovering) _buildError(),
            if (_menu case final menu?)
              BetterPlayerTvMenu(
                title: menu.title,
                strings: _strings,
                items: menu.items,
                onClose: _closeMenu,
                onBack: _handleMenuBack,
                loadingIndex: identical(menu, _loadingSubtitleMenu) ? _loadingSubtitleIndex : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    final live = _isLive;
    final leading = <_TvButtonSpec>[
      _TvButtonSpec(
        id: 'play',
        label: _value.isPlaying ? _strings.pause : _strings.play,
        icon: _value.isPlaying
            ? PhosphorIcons.pause(PhosphorIconsStyle.fill)
            : PhosphorIcons.play(PhosphorIconsStyle.fill),
        onPressed: _togglePlayback,
      ),
      if (!live) ...<_TvButtonSpec>[
        _TvButtonSpec(
          id: 'rewind',
          label: _strings.seekBackBy(_configuration.backwardSkipTimeInMilliseconds ~/ 1000),
          icon: PhosphorIcons.arrowCounterClockwise(),
          onPressed: () => _seekBy(Duration(milliseconds: -_configuration.backwardSkipTimeInMilliseconds)),
        ),
        _TvButtonSpec(
          id: 'forward',
          label: _strings.seekForwardBy(_configuration.forwardSkipTimeInMilliseconds ~/ 1000),
          icon: PhosphorIcons.arrowClockwise(),
          onPressed: () => _seekBy(Duration(milliseconds: _configuration.forwardSkipTimeInMilliseconds)),
        ),
      ],
    ];
    final trailing = <_TvButtonSpec>[
      // The app's own frequent actions lead, as they do on the phone bar.
      for (final (index, action) in _configuration.quickActions.indexed)
        if (action.isVisible?.call() ?? true)
          _TvButtonSpec(
            id: 'quick_$index',
            label: action.title,
            icon: action.icon,
            onPressed: () => action.onClicked(),
          ),
      if (_configuration.enableEpisodeSelection && _configuration.onEpisodeListTap != null)
        _TvButtonSpec(
          id: 'episodes',
          label: _strings.episodes,
          icon: PhosphorIcons.cardsThree(),
          onPressed: _configuration.onEpisodeListTap!,
        ),
      if (_configuration.enableMovieRecommendations && _configuration.onMovieRecommendationsTap != null)
        _TvButtonSpec(
          id: 'recommendations',
          label: _strings.moreLikeThis,
          icon: PhosphorIcons.squaresFour(),
          onPressed: _configuration.onMovieRecommendationsTap!,
        ),
      if (_configuration.enableSubtitles)
        _TvButtonSpec(
          id: 'subtitles',
          label: _strings.subtitles,
          icon: PhosphorIcons.closedCaptioning(),
          onPressed: _openSubtitlesMenu,
        ),
      if (_configuration.enableAudioTracks)
        _TvButtonSpec(id: 'audio', label: _strings.audio, icon: PhosphorIcons.waveform(), onPressed: _openAudioMenu),
      if (_configuration.enableQualities)
        _TvButtonSpec(
          id: 'quality',
          label: _strings.quality,
          icon: PhosphorIcons.highDefinition(),
          onPressed: _openQualityMenu,
        ),
      if (_configuration.enableCrop)
        _TvButtonSpec(id: 'crop', label: _strings.cropAndFit, icon: _configuration.cropIcon, onPressed: _openCropMenu),
      // Quiet actions (Report a problem) sit last, out of the way of the
      // ones used while watching.
      for (final (index, action) in _configuration.topBarActions.indexed)
        _TvButtonSpec(id: 'top_$index', label: action.title, icon: action.icon, onPressed: () => action.onClicked()),
      _TvButtonSpec(id: 'settings', label: _strings.settings, icon: PhosphorIcons.gearSix(), onPressed: _openSettings),
    ];
    _buttonOrder = <FocusNode>[
      for (final spec in <_TvButtonSpec>[...leading, ...trailing])
        spec.id == 'play' ? _playFocus : _buttonNode(spec.id),
    ];

    Widget button(_TvButtonSpec spec) => _TvControlButton(
      focusNode: spec.id == 'play' ? _playFocus : _buttonNode(spec.id),
      onKeyEvent: _handleButtonKey,
      label: spec.label,
      icon: spec.icon,
      onPressed: spec.onPressed,
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Light scrims top and bottom only, so the picture stays the picture.
        _hideWithControls(
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xcc000000)],
                stops: <double>[0, 0.24, 0.55, 1],
              ),
            ),
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(48, 30, 48, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _hideWithControls(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            _configuration.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (live) ...<Widget>[const SizedBox(width: 14), _LiveBadge(label: _strings.live)],
                      ],
                    ),
                    if (_configuration.subtitle case final subtitle? when subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 16),
                        ),
                      ),
                  ],
                ),
              ),
              const Spacer(),
              // Outside the fade: the skip window closes on its own, so the
              // button has to survive the overlay's auto-hide. The faded
              // timeline below still holds its space, so the button stays put.
              if (_configuration.introDbSkipButtonBuilder case final builder?) _buildIntroDbSkipSlot(builder),
              _hideWithControls(
                FocusTraversalGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (!live)
                        BetterPlayerTvProgressBar(
                          key: _timeline,
                          strings: _strings,
                          focusNode: _timelineFocus,
                          showRemainingTime:
                              widget.controller.playerTimeMode != BetterPlayerControlsConfiguration.timeModeTotal,
                          position: _value.position,
                          duration: _value.duration ?? Duration.zero,
                          buffered: _bufferedEnd,
                          seekStep: Duration(milliseconds: _configuration.forwardSkipTimeInMilliseconds),
                          // The played part is the player's one touch of the
                          // brand colour.
                          playedColor: _accent,
                          bufferedColor: const Color(0x4dffffff),
                          backgroundColor: const Color(0x33ffffff),
                          onSeek: widget.controller.requestSeekTo,
                          onEditingChanged: (editing) {
                            _timelineEditing = editing;
                            if (editing) {
                              _hideTimer?.cancel();
                            } else {
                              _restartHideTimer();
                            }
                          },
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          for (final spec in leading) button(spec),
                          const Spacer(),
                          for (final spec in trailing) button(spec),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Fades a piece of the control surface with the overlay, and takes it out of
  /// the focus tree while it is gone.
  Widget _hideWithControls(Widget child) => IgnorePointer(
    ignoring: !_visible,
    child: ExcludeFocus(
      excluding: !_visible,
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: child,
      ),
    ),
  );

  /// The app's IntroDB skip action, kept on screen after the overlay hides.
  /// While it is the only thing showing, the select key fires it instead of
  /// waking the controls, which is what the focus-style ring signals.
  Widget _buildIntroDbSkipSlot(Widget Function(BuildContext context) builder) {
    if (_configuration.introDbSkipAvailable?.call() == false) {
      return const SizedBox.shrink();
    }
    final armed = !_visible && _configuration.onIntroDbSkip != null;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: armed ? Colors.white : Colors.transparent, width: 3),
          ),
          child: builder(context),
        ),
      ),
    );
  }

  bool get _recovering => widget.controller.isRecoveringPlayback;

  /// Up top, clear of the spinner; it drops below the title while the
  /// overlay shows.
  Widget _buildNetworkWait() {
    final hasSubtitle = _configuration.subtitle?.isNotEmpty == true;
    return SafeArea(
      child: BetterPlayerTopBanner(
        key: const Key('better_player_tv_network_wait'),
        icon: PhosphorIcons.wifiSlash(),
        label: _strings.waitingForNetwork,
        topOffset: _visible ? (hasSubtitle ? 100 : 76) : 30,
        fontSize: 16,
        fontFamily: _configuration.emphasisFontFamily,
      ),
    );
  }

  Widget _buildError() {
    final custom = widget.controller.betterPlayerConfiguration.errorBuilder;
    if (custom != null) {
      return custom(context, _value.errorDescription);
    }
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(PhosphorIconsRegular.warningCircle, color: Colors.white, size: 48),
            const SizedBox(height: 14),
            Text(
              _configuration.strings.playbackFailed,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontFamily: _configuration.emphasisFontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            _TvControlButton(
              label: _strings.retry,
              icon: PhosphorIcons.arrowClockwise(),
              showLabel: true,
              autofocus: true,
              onPressed: widget.controller.retryDataSource,
            ),
          ],
        ),
      ),
    );
  }
}

class _TvMenuData {
  const _TvMenuData(this.title, this.items);

  final String title;
  final List<BetterPlayerTvMenuItem> items;
}

class _TvButtonSpec {
  const _TvButtonSpec({required this.id, required this.label, required this.icon, required this.onPressed});

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

/// "LIVE", where a timeline would otherwise be.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white70, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.4),
      ),
    );
  }
}

/// A control: an icon on its own at rest, a white pill naming itself under
/// focus. Only the focused control says what it is, which keeps the row
/// quiet over the picture.
class _TvControlButton extends StatefulWidget {
  const _TvControlButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    this.onKeyEvent,
    this.showLabel = false,
    this.autofocus = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent;

  /// Names the control even without focus, for a lone button.
  final bool showLabel;
  final bool autofocus;

  @override
  State<_TvControlButton> createState() => _TvControlButtonState();
}

class _TvControlButtonState extends State<_TvControlButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final foreground = _focused ? Colors.black : Colors.white;
    final labelled = _focused || widget.showLabel;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Semantics(
        button: true,
        label: widget.label,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: widget.onKeyEvent,
          child: FocusableActionDetector(
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            onFocusChange: (focused) => setState(() => _focused = focused),
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onPressed();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              onTap: widget.onPressed,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: 44,
                constraints: const BoxConstraints(minWidth: 44),
                padding: EdgeInsets.symmetric(horizontal: labelled ? 14 : 0),
                decoration: BoxDecoration(
                  color: _focused ? const Color(0xf2ffffff) : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(widget.icon, color: foreground, size: 24),
                    if (labelled) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        widget.label,
                        maxLines: 1,
                        style: TextStyle(color: foreground, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

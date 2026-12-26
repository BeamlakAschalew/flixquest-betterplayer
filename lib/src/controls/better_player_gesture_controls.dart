import 'dart:async';

import 'package:better_player_plus/src/controls/better_player_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Configuration for gesture-based controls
class BetterPlayerGestureConfiguration {
  const BetterPlayerGestureConfiguration({
    this.enableVolumeSwipe = true,
    this.enableBrightnessSwipe = true,
    this.enableSeekSwipe = true,
    this.enableDoubleTapSeek = false,
    this.volumeSwipeSensitivity = 0.5,
    this.brightnessSwipeSensitivity = 0.5,
    this.seekSwipeSensitivity = 1.0,
    this.minimumSwipeDistance = 10.0,
    this.feedbackDuration = const Duration(milliseconds: 800),
    this.swipeAreaWidthPercentage = 0.2, // Reduced from 0.35 to 0.2 (20% each side)
    this.doubleTapSeekAreaWidthPercentage = 0.35,
    this.doubleTapSeekAreaWidthPercentageNonFullscreen = 0.2,
    this.fastHoldSpeed,
    this.slowHoldSpeed,
  });

  /// Enable volume control via vertical swipe on right side
  final bool enableVolumeSwipe;

  /// Enable brightness control via vertical swipe on left side
  final bool enableBrightnessSwipe;

  /// Enable seek control via horizontal swipe
  final bool enableSeekSwipe;

  /// Enable double-tap seeking on the left and right edges.
  final bool enableDoubleTapSeek;

  /// Volume swipe sensitivity (0.1 - 2.0)
  final double volumeSwipeSensitivity;

  /// Brightness swipe sensitivity (0.1 - 2.0)
  final double brightnessSwipeSensitivity;

  /// Seek swipe sensitivity (0.1 - 2.0)
  final double seekSwipeSensitivity;

  /// Minimum distance to trigger swipe gesture
  final double minimumSwipeDistance;

  /// Duration to show feedback overlay
  final Duration feedbackDuration;

  /// Width percentage of left/right swipe areas (0.2 - 0.5)
  final double swipeAreaWidthPercentage;

  /// Width of each double-tap seek edge as a fraction of the player width.
  final double doubleTapSeekAreaWidthPercentage;

  /// Width of each double-tap seek edge when the player is not fullscreen.
  ///
  /// Inline players are much smaller than the fullscreen surface, so a smaller
  /// zone avoids accidentally triggering seeks across most of the player width.
  final double doubleTapSeekAreaWidthPercentageNonFullscreen;

  /// Speed played while the right edge is held down, the edge a double tap
  /// seeks forward on. Null turns the hold off there.
  final double? fastHoldSpeed;

  /// Speed played while the left edge is held down, the edge a double tap
  /// seeks back on. Null turns the hold off there.
  final double? slowHoldSpeed;

  bool get enableHoldSpeed => fastHoldSpeed != null || slowHoldSpeed != null;
}

/// Types of gesture feedback
enum GestureFeedbackType { volume, brightness, seekForward, seekBackward, holdSpeed }

/// Widget that handles gesture-based controls for video player
class BetterPlayerGestureHandler extends StatefulWidget {
  const BetterPlayerGestureHandler({
    required this.child,
    required this.configuration,
    required this.onVolumeChanged,
    required this.onBrightnessChanged,
    required this.onSeek,
    required this.currentVolume,
    required this.currentBrightness,
    this.backwardDoubleTapSeek = const Duration(seconds: 10),
    this.forwardDoubleTapSeek = const Duration(seconds: 10),
    this.controlsVisible = true, // Whether controls are currently visible
    this.isFullScreen = false, // Whether the player is in fullscreen mode
    this.onHoldSpeedStart,
    this.onHoldSpeedEnd,
    super.key,
  });

  final Widget child;
  final BetterPlayerGestureConfiguration configuration;
  final Function(double volume) onVolumeChanged;
  final Function(double brightness) onBrightnessChanged;
  final Function(Duration position) onSeek;
  final double currentVolume;
  final double currentBrightness;
  final Duration backwardDoubleTapSeek;
  final Duration forwardDoubleTapSeek;
  final bool controlsVisible;
  final bool isFullScreen;

  /// Plays at the given speed for as long as an edge is held. Returns whether
  /// it did, so a paused or live player shows no feedback.
  final bool Function(double speed)? onHoldSpeedStart;

  /// Puts the speed back once the hold ends.
  final VoidCallback? onHoldSpeedEnd;

  @override
  State<BetterPlayerGestureHandler> createState() => _BetterPlayerGestureHandlerState();
}

class _BetterPlayerGestureHandlerState extends State<BetterPlayerGestureHandler> {
  bool _isGestureActive = false;
  GestureFeedbackType? _currentGesture;
  double _gestureValue = 0.0;
  Offset? _dragStartPosition;
  double _initialValue = 0.0;
  Timer? _feedbackTimer;
  Offset? _lastPointerPosition;
  Size _viewportSize = Size.zero;

  // Track if we've moved enough to be considered a drag (not a tap)
  bool _hasMovedEnough = false;

  bool _holding = false;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    if (_holding) widget.onHoldSpeedEnd?.call();
    super.dispose();
  }

  void _onVerticalDragStart(DragStartDetails details, bool isLeftSide) {
    final config = widget.configuration;

    if (isLeftSide && !config.enableBrightnessSwipe) return;
    if (!isLeftSide && !config.enableVolumeSwipe) return;

    _dragStartPosition = details.localPosition;
    _hasMovedEnough = false; // Don't activate gesture until we move enough

    // CRITICAL FIX: Get the CURRENT value from widget props (which were updated by previous gestures)
    if (isLeftSide) {
      _currentGesture = GestureFeedbackType.brightness;
      _initialValue = widget.currentBrightness;
    } else {
      _currentGesture = GestureFeedbackType.volume;
      _initialValue = widget.currentVolume;
    }

    // DON'T call setState or set _isGestureActive yet - wait for actual movement
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, bool isLeftSide, double screenHeight) {
    if (_dragStartPosition == null) return;

    final config = widget.configuration;
    // FIX: Correct direction - swipe UP should increase, swipe DOWN should decrease
    final double delta = details.localPosition.dy - _dragStartPosition!.dy;

    // Check if we've moved enough to be considered a real drag (not a tap)
    if (!_hasMovedEnough) {
      if (delta.abs() < config.minimumSwipeDistance) {
        return; // Still below threshold, could be a tap
      }
      // We've moved enough - activate the gesture now!
      _hasMovedEnough = true;
      _isGestureActive = true;
      _gestureValue = _initialValue; // Start from initial value
      setState(() {});
    }

    if (!_isGestureActive) return;

    // Cancel any pending hide timer while actively dragging
    _feedbackTimer?.cancel();

    final double sensitivity = isLeftSide ? config.brightnessSwipeSensitivity : config.volumeSwipeSensitivity;

    // Negative delta = swipe UP = INCREASE value
    // Positive delta = swipe DOWN = DECREASE value
    final double normalizedDelta = -(delta / screenHeight) * sensitivity;
    final double newValue = (_initialValue + normalizedDelta).clamp(0.0, 1.0);

    setState(() {
      _gestureValue = newValue;
    });

    if (isLeftSide) {
      widget.onBrightnessChanged(newValue);
    } else {
      widget.onVolumeChanged(newValue);
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    _dragStartPosition = null;
    _hasMovedEnough = false;

    // Only hide feedback if gesture was actually activated
    if (_isGestureActive) {
      _hideFeedbackAfterDelay();
    }
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.configuration.enableSeekSwipe) return;

    _dragStartPosition = details.localPosition;
    _hasMovedEnough = false; // Don't activate until we move enough
    _currentGesture = GestureFeedbackType.seekForward; // Temporary
    _initialValue = 0.0;

    // DON'T call setState or set _isGestureActive yet - wait for actual movement
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details, double screenWidth) {
    if (_dragStartPosition == null) return;

    final config = widget.configuration;
    final double delta = details.localPosition.dx - _dragStartPosition!.dx;

    // Check if we've moved enough to be considered a real drag (not a tap)
    if (!_hasMovedEnough) {
      if (delta.abs() < config.minimumSwipeDistance) {
        return; // Still below threshold, could be a tap
      }
      // We've moved enough - activate the gesture now!
      _hasMovedEnough = true;
      _isGestureActive = true;
      _gestureValue = 0.0;
      setState(() {});
    }

    if (!_isGestureActive) return;

    // Cancel any pending hide timer while actively dragging
    _feedbackTimer?.cancel();

    final double sensitivity = config.seekSwipeSensitivity;
    final double normalizedDelta = (delta / screenWidth) * sensitivity;

    setState(() {
      _gestureValue = normalizedDelta * 100; // Convert to seconds
      _currentGesture = normalizedDelta > 0 ? GestureFeedbackType.seekForward : GestureFeedbackType.seekBackward;
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    // Only perform seek if gesture was actually activated
    if (_isGestureActive && _gestureValue != 0) {
      // Preserve the sign: positive for forward, negative for backward
      final seekSeconds = _gestureValue.round();
      final seekDuration = Duration(seconds: seekSeconds);
      widget.onSeek(seekDuration);
    }

    _dragStartPosition = null;
    _hasMovedEnough = false;

    // Only hide feedback if gesture was actually activated
    if (_isGestureActive) {
      _hideFeedbackAfterDelay();
    }
  }

  void _hideFeedbackAfterDelay() {
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(widget.configuration.feedbackDuration, () {
      if (mounted) {
        setState(() {
          _isGestureActive = false;
          _currentGesture = null;
        });
      }
    });
  }

  /// Whether [position] is on the right edge (true) or the left (false), the
  /// zones a double tap seeks and a hold changes the speed on. Null outside
  /// both, and over the top and bottom bars.
  bool? _edgeAt(Offset position) {
    final size = _viewportSize;
    if (size.isEmpty) return null;

    final edgeFraction =
        (widget.isFullScreen
                ? widget.configuration.doubleTapSeekAreaWidthPercentage
                : widget.configuration.doubleTapSeekAreaWidthPercentageNonFullscreen)
            .clamp(0.15, 0.5);
    final backward = position.dx <= size.width * edgeFraction;
    final forward = position.dx >= size.width * (1 - edgeFraction);
    if (!backward && !forward) return null;

    const topSafeZone = 80.0;
    const bottomSafeZone = 100.0;
    if (size.height > topSafeZone + bottomSafeZone &&
        (position.dy < topSafeZone || position.dy > size.height - bottomSafeZone)) {
      return null;
    }
    return forward;
  }

  void _onDoubleTapSeek() {
    if (!widget.configuration.enableDoubleTapSeek) return;

    final position = _lastPointerPosition;
    if (position == null) return;
    final forward = _edgeAt(position);
    if (forward == null) return;

    final seekDuration = forward ? widget.forwardDoubleTapSeek : widget.backwardDoubleTapSeek;
    if (seekDuration <= Duration.zero) return;

    setState(() {
      _isGestureActive = true;
      _currentGesture = forward ? GestureFeedbackType.seekForward : GestureFeedbackType.seekBackward;
      _gestureValue = seekDuration.inMilliseconds / 1000;
    });
    widget.onSeek(forward ? seekDuration : -seekDuration);
    _hideFeedbackAfterDelay();
  }

  void _onHoldStart(LongPressStartDetails details) {
    final fast = _edgeAt(details.localPosition);
    if (fast == null) return;
    final speed = fast ? widget.configuration.fastHoldSpeed : widget.configuration.slowHoldSpeed;
    if (speed == null || widget.onHoldSpeedStart?.call(speed) != true) return;

    _holding = true;
    HapticFeedback.selectionClick();
    _feedbackTimer?.cancel();
    setState(() {
      _isGestureActive = true;
      _currentGesture = GestureFeedbackType.holdSpeed;
      _gestureValue = speed;
    });
  }

  void _onHoldEnd() {
    if (!_holding) return;
    _holding = false;
    widget.onHoldSpeedEnd?.call();
    setState(() {
      _isGestureActive = false;
      _currentGesture = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final swipeAreaWidth = size.width * widget.configuration.swipeAreaWidthPercentage;

    // Define safe zones to avoid blocking control bars
    // Top bar is typically 50-80px, bottom bar is 80-100px
    const double topSafeZone = 80.0;
    const double bottomSafeZone = 100.0;

    final content = Stack(
      children: [
        // Original child (controls) - put FIRST so the gesture zones and the
        // feedback pill paint over it. The zones are translucent to hit tests,
        // so a tap still reaches whatever the controls leave on screen while
        // they are hidden (the tap area, or the IntroDB skip button).
        widget.child,

        // Left side - Brightness control (only active when controls are hidden)
        if (widget.configuration.enableBrightnessSwipe && !widget.controlsVisible)
          Positioned(
            left: 0,
            top: topSafeZone, // Don't cover top bar
            bottom: bottomSafeZone, // Don't cover bottom bar
            width: swipeAreaWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent, // Swipes only; taps fall through
              onVerticalDragStart: (details) => _onVerticalDragStart(details, true),
              onVerticalDragUpdate: (details) => _onVerticalDragUpdate(details, true, size.height),
              onVerticalDragEnd: _onVerticalDragEnd,
              child: const SizedBox.expand(),
            ),
          ),

        // Right side - Volume control (only active when controls are hidden)
        if (widget.configuration.enableVolumeSwipe && !widget.controlsVisible)
          Positioned(
            right: 0,
            top: topSafeZone, // Don't cover top bar
            bottom: bottomSafeZone, // Don't cover bottom bar
            width: swipeAreaWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent, // Swipes only; taps fall through
              onVerticalDragStart: (details) => _onVerticalDragStart(details, false),
              onVerticalDragUpdate: (details) => _onVerticalDragUpdate(details, false, size.height),
              onVerticalDragEnd: _onVerticalDragEnd,
              child: const SizedBox.expand(),
            ),
          ),

        // Bottom center - Seek control (only active when controls are hidden)
        // Small horizontal strip at the bottom for seek gestures
        if (widget.configuration.enableSeekSwipe && !widget.controlsVisible)
          Positioned(
            left: swipeAreaWidth, // Start after left gesture zone
            right: swipeAreaWidth, // End before right gesture zone
            bottom: 20, // Small strip near bottom
            height: 60, // Small height to not interfere with buttons
            child: GestureDetector(
              behavior: HitTestBehavior.translucent, // Swipes only; taps fall through
              onHorizontalDragStart: _onHorizontalDragStart,
              onHorizontalDragUpdate: (details) => _onHorizontalDragUpdate(details, size.width),
              onHorizontalDragEnd: _onHorizontalDragEnd,
              child: const SizedBox.expand(),
            ),
          ),

        // Feedback overlay (always on top)
        if (_isGestureActive && _currentGesture != null) _buildFeedbackOverlay(),
      ],
    );

    final config = widget.configuration;
    if (!config.enableDoubleTapSeek && !config.enableHoldSpeed) return content;

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportSize = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          // A double-tap recogniser holds back single taps, so only when seeking.
          onDoubleTap: config.enableDoubleTapSeek ? _onDoubleTapSeek : null,
          onLongPressStart: config.enableHoldSpeed ? _onHoldStart : null,
          onLongPressEnd: config.enableHoldSpeed ? (_) => _onHoldEnd() : null,
          onLongPressCancel: config.enableHoldSpeed ? _onHoldEnd : null,
          child: Listener(
            onPointerDown: (event) {
              _lastPointerPosition = event.localPosition;
            },
            child: content,
          ),
        );
      },
    );
  }

  Widget _buildFeedbackOverlay() {
    final gesture = _currentGesture;
    if (gesture == GestureFeedbackType.holdSpeed) {
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(padding: const EdgeInsets.only(top: 24), child: _buildFeedbackContent()),
      );
    }
    final alignment = gesture == GestureFeedbackType.seekForward
        ? const Alignment(.66, 0)
        : gesture == GestureFeedbackType.seekBackward
        ? const Alignment(-.66, 0)
        : Alignment.center;
    return Align(alignment: alignment, child: _buildFeedbackContent());
  }

  Widget _buildFeedbackContent() {
    switch (_currentGesture!) {
      case GestureFeedbackType.volume:
        final percentage = (_gestureValue * 100).round();
        return BetterPlayerGesturePill(
          icon: percentage == 0 ? PhosphorIcons.speakerSlash() : PhosphorIcons.speakerHigh(),
          label: '$percentage%',
          value: _gestureValue,
        );
      case GestureFeedbackType.brightness:
        return BetterPlayerGesturePill(
          icon: PhosphorIcons.sun(),
          label: '${(_gestureValue * 100).round()}%',
          value: _gestureValue,
        );
      case GestureFeedbackType.seekForward:
      case GestureFeedbackType.seekBackward:
        final forward = _currentGesture == GestureFeedbackType.seekForward;
        return BetterPlayerGesturePill(
          icon: forward ? PhosphorIcons.fastForward() : PhosphorIcons.rewind(),
          label: '${forward ? '+' : '-'}${_gestureValue.abs().round()}s',
        );
      case GestureFeedbackType.holdSpeed:
        return BetterPlayerGesturePill(
          icon: _gestureValue > 1 ? PhosphorIcons.personSimpleRun() : PhosphorIcons.personSimpleWalk(),
          label: BetterPlayerSpeedSelector.format(_gestureValue),
        );
    }
  }
}

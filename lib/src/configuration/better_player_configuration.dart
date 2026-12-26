import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

///Configuration of Better Player. Allows to setup general behavior of player.
///Master configuration which contains children that configure specific part
///of player.
class BetterPlayerConfiguration {
  const BetterPlayerConfiguration({
    this.aspectRatio,
    this.autoPlay = false,
    this.startAt,
    this.looping = false,
    this.fullScreenByDefault = false,
    this.placeholder,
    this.showPlaceholderUntilPlay = false,
    this.placeholderOnTop = true,
    this.overlay,
    this.overlayOnTop = false,
    this.errorBuilder,
    this.allowedScreenSleep = true,
    this.fullScreenAspectRatio,
    this.deviceOrientationsOnFullScreen = const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
    this.systemOverlaysAfterFullScreen = SystemUiOverlay.values,
    this.deviceOrientationsAfterFullScreen = const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ],
    this.routePageBuilder,
    this.eventListener,
    this.subtitlesConfiguration = const BetterPlayerSubtitlesConfiguration(),
    this.controlsConfiguration = const BetterPlayerControlsConfiguration(),
    this.fit = BoxFit.fill,
    this.rotation = 0,
    this.playerVisibilityChangedBehavior,
    this.translations,
    this.autoDetectFullscreenDeviceOrientation = false,
    this.autoDetectFullscreenAspectRatio = false,
    this.handleLifecycle = true,
    this.autoDispose = true,
    this.expandToFill = true,
    this.useRootNavigator = false,
    this.enableAmbientGlow = false,
    this.swapVideoChroma = false,
    this.pauseOnAudioBecomingNoisy = false,
    this.sourceRecoveryHandler,
  });

  /// Play the video as soon as it's displayed
  final bool autoPlay;

  /// Start video at a certain position
  final Duration? startAt;

  /// Whether or not the video should loop
  final bool looping;

  /// When the video playback runs  into an error, you can build a custom
  /// error message.
  final Widget Function(BuildContext context, String? errorMessage)? errorBuilder;

  /// The Aspect Ratio of the Video. Important to get the correct size of the
  /// video!
  ///
  /// Will fallback to fitting within the space allowed.
  final double? aspectRatio;

  /// The placeholder is displayed underneath the Video before it is initialized
  /// or played.
  final Widget? placeholder;

  /// Should the placeholder be shown until play is pressed
  final bool showPlaceholderUntilPlay;

  /// Placeholder position of player stack. If false, then placeholder will be
  /// displayed on the bottom, so user need to hide it manually. Default is
  /// true.
  final bool placeholderOnTop;

  /// A widget which is placed between the video and the controls
  final Widget? overlay;

  /// Places [overlay] above the controls when true.
  ///
  /// This is useful for modal player states, such as a custom fatal-error
  /// surface, which must both cover and block the transport controls.
  final bool overlayOnTop;

  /// Defines if the player will start in fullscreen when play is pressed
  final bool fullScreenByDefault;

  /// Defines if the player will sleep in fullscreen or not
  final bool allowedScreenSleep;

  /// Defines aspect ratio which will be used in fullscreen
  final double? fullScreenAspectRatio;

  /// Defines the set of allowed device orientations on entering fullscreen
  final List<DeviceOrientation> deviceOrientationsOnFullScreen;

  /// Defines the system overlays visible after exiting fullscreen
  final List<SystemUiOverlay> systemOverlaysAfterFullScreen;

  /// Defines the set of allowed device orientations after exiting fullscreen
  final List<DeviceOrientation> deviceOrientationsAfterFullScreen;

  /// Defines a custom RoutePageBuilder for the fullscreen
  final BetterPlayerRoutePageBuilder? routePageBuilder;

  /// Defines a event listener where video player events will be send
  final Function(BetterPlayerEvent)? eventListener;

  ///Defines subtitles configuration
  final BetterPlayerSubtitlesConfiguration subtitlesConfiguration;

  ///Defines controls configuration
  final BetterPlayerControlsConfiguration controlsConfiguration;

  ///Defines fit of the video, allows to fix video stretching, see possible
  ///values here: https://api.flutter.dev/flutter/painting/BoxFit-class.html
  final BoxFit fit;

  ///Defines rotation of the video in degrees. Default value is 0. Can be 0, 90, 180, 270.
  ///Angle will rotate only video box, controls will be in the same place.
  final double rotation;

  ///Defines function which will react on player visibility changed
  final Function(double visibilityFraction)? playerVisibilityChangedBehavior;

  ///Defines translations used in player. If null, then default english translations
  ///will be used.
  final List<BetterPlayerTranslations>? translations;

  ///Defines if player should auto detect full screen device orientation based
  ///on aspect ratio of the video. If aspect ratio of the video is < 1 then
  ///video will played in full screen in portrait mode. If aspect ratio is >= 1
  ///then video will be played horizontally. If this parameter is true, then
  ///[deviceOrientationsOnFullScreen] value will be ignored.
  final bool autoDetectFullscreenDeviceOrientation;

  ///Defines if the full screen player box should take the aspect ratio of the
  ///video instead of filling the screen. The controls and subtitles are laid out
  ///in that box, so their position then changes with the shape of the video.
  final bool autoDetectFullscreenAspectRatio;

  ///Defines flag which enables/disables lifecycle handling (pause on app closed,
  ///play on app resumed). Default value is true.
  final bool handleLifecycle;

  ///Defines flag which enabled/disabled auto dispose of
  ///[BetterPlayerController] on [BetterPlayer] dispose. When it's true and
  ///[BetterPlayerController] instance has been attached to [BetterPlayer] widget
  ///and dispose has been called on [BetterPlayer] instance, then
  ///[BetterPlayerController] will be disposed.
  ///Default value is true.
  final bool autoDispose;

  ///Flag which causes to player expand to fill all remaining space. Set to false
  ///to use minimum constraints
  final bool expandToFill;

  ///Flag which causes to player use the root navigator to open new pages.
  ///Default value is false.
  final bool useRootNavigator;

  ///Whether an Android-only blurred copy of the video should fill horizontal
  ///pillarbox gutters behind the primary video surface.
  final bool enableAmbientGlow;

  /// Exchanges the video's two colour channels, for devices whose GPU driver
  /// draws them the wrong way round (blue skin, orange sky). Leave it off
  /// elsewhere: on a healthy device it causes exactly that fault. Android only.
  final bool swapVideoChroma;

  /// Pauses when headphones are unplugged or a Bluetooth speaker drops, instead
  /// of playing on through the device's own speaker. Android only.
  ///
  /// Leave it off on a TV: Android reports a lost HDMI link the same way, and
  /// some boxes drop the link for a moment when the picture mode changes.
  final bool pauseOnAudioBecomingNoisy;

  /// Last step of automatic recovery, for a network source that still fails
  /// after the player reloaded it (or whose error rules a reload out, such as
  /// an expired link). Set up a fresh source resuming at the given position,
  /// for example a newly resolved provider link, and complete with true once
  /// it is set up; complete with false to show the error. The player keeps
  /// its loading state, not the error, while this runs. Called at most once
  /// per failure until playback recovers.
  final Future<bool> Function(Duration? position)? sourceRecoveryHandler;

  BetterPlayerConfiguration copyWith({
    double? aspectRatio,
    bool? autoPlay,
    Duration? startAt,
    bool? looping,
    bool? fullScreenByDefault,
    Widget? placeholder,
    bool? showPlaceholderUntilPlay,
    bool? placeholderOnTop,
    Widget? overlay,
    bool? overlayOnTop,
    bool? showControlsOnInitialize,
    Widget Function(BuildContext context, String? errorMessage)? errorBuilder,
    bool? allowedScreenSleep,
    double? fullScreenAspectRatio,
    List<DeviceOrientation>? deviceOrientationsOnFullScreen,
    List<SystemUiOverlay>? systemOverlaysAfterFullScreen,
    List<DeviceOrientation>? deviceOrientationsAfterFullScreen,
    BetterPlayerRoutePageBuilder? routePageBuilder,
    Function(BetterPlayerEvent)? eventListener,
    BetterPlayerSubtitlesConfiguration? subtitlesConfiguration,
    BetterPlayerControlsConfiguration? controlsConfiguration,
    BoxFit? fit,
    double? rotation,
    Function(double visibilityFraction)? playerVisibilityChangedBehavior,
    List<BetterPlayerTranslations>? translations,
    bool? autoDetectFullscreenDeviceOrientation,
    bool? autoDetectFullscreenAspectRatio,
    bool? handleLifecycle,
    bool? autoDispose,
    bool? expandToFill,
    bool? useRootNavigator,
    bool? enableAmbientGlow,
    bool? swapVideoChroma,
    bool? pauseOnAudioBecomingNoisy,
    Future<bool> Function(Duration? position)? sourceRecoveryHandler,
  }) => BetterPlayerConfiguration(
    aspectRatio: aspectRatio ?? this.aspectRatio,
    autoPlay: autoPlay ?? this.autoPlay,
    startAt: startAt ?? this.startAt,
    looping: looping ?? this.looping,
    fullScreenByDefault: fullScreenByDefault ?? this.fullScreenByDefault,
    placeholder: placeholder ?? this.placeholder,
    showPlaceholderUntilPlay: showPlaceholderUntilPlay ?? this.showPlaceholderUntilPlay,
    placeholderOnTop: placeholderOnTop ?? this.placeholderOnTop,
    overlay: overlay ?? this.overlay,
    overlayOnTop: overlayOnTop ?? this.overlayOnTop,
    errorBuilder: errorBuilder ?? this.errorBuilder,
    allowedScreenSleep: allowedScreenSleep ?? this.allowedScreenSleep,
    fullScreenAspectRatio: fullScreenAspectRatio ?? this.fullScreenAspectRatio,
    deviceOrientationsOnFullScreen: deviceOrientationsOnFullScreen ?? this.deviceOrientationsOnFullScreen,
    systemOverlaysAfterFullScreen: systemOverlaysAfterFullScreen ?? this.systemOverlaysAfterFullScreen,
    deviceOrientationsAfterFullScreen: deviceOrientationsAfterFullScreen ?? this.deviceOrientationsAfterFullScreen,
    routePageBuilder: routePageBuilder ?? this.routePageBuilder,
    eventListener: eventListener ?? this.eventListener,
    subtitlesConfiguration: subtitlesConfiguration ?? this.subtitlesConfiguration,
    controlsConfiguration: controlsConfiguration ?? this.controlsConfiguration,
    fit: fit ?? this.fit,
    rotation: rotation ?? this.rotation,
    playerVisibilityChangedBehavior: playerVisibilityChangedBehavior ?? this.playerVisibilityChangedBehavior,
    translations: translations ?? this.translations,
    autoDetectFullscreenDeviceOrientation:
        autoDetectFullscreenDeviceOrientation ?? this.autoDetectFullscreenDeviceOrientation,
    autoDetectFullscreenAspectRatio: autoDetectFullscreenAspectRatio ?? this.autoDetectFullscreenAspectRatio,
    handleLifecycle: handleLifecycle ?? this.handleLifecycle,
    autoDispose: autoDispose ?? this.autoDispose,
    expandToFill: expandToFill ?? this.expandToFill,
    useRootNavigator: useRootNavigator ?? this.useRootNavigator,
    enableAmbientGlow: enableAmbientGlow ?? this.enableAmbientGlow,
    swapVideoChroma: swapVideoChroma ?? this.swapVideoChroma,
    pauseOnAudioBecomingNoisy: pauseOnAudioBecomingNoisy ?? this.pauseOnAudioBecomingNoisy,
    sourceRecoveryHandler: sourceRecoveryHandler ?? this.sourceRecoveryHandler,
  );
}

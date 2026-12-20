///Internal events of BetterPlayerController, used in widgets to update state.
enum BetterPlayerControllerEvent {
  ///Fullscreen mode has started.
  openFullscreen,

  ///Fullscreen mode has ended.
  hideFullscreen,

  ///Subtitles changed.
  changeSubtitles,

  ///New data source has been set.
  setupDataSource,

  ///The data source was taken away; another will follow.
  unloadDataSource,

  ///Video has started.
  play,

  ///Video set fit.
  setFit,

  ///Ambient glow visibility changed.
  ambientGlow,

  ///Resolution/source metadata changed without replacing the native source.
  dataSourceMetadataChanged,
}

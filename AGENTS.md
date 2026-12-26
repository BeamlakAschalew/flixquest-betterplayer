# better_player_plus (FlixQuest edition)

A Flutter video player plugin: Dart controls over AndroidX Media3 on Android and AVPlayer on iOS. It is a fork of `better_player_plus`, itself a fork of `better_player`, and is changed freely for the FlixQuest app. It is not published to pub.dev.

This repository is public. Never add keys, private hosts, stream sources or anything else about the app's private side, in code, tests, comments or commit messages.

## Commands

Flutter is pinned by `.fvmrc`; keep it equal to the app's. Go through `fvm`.

| Task | Command |
| --- | --- |
| Install packages | `fvm flutter pub get` |
| Analyze | `fvm flutter analyze` |
| All tests (under a minute) | `fvm flutter test` |
| One test file | `fvm flutter test test/better_player_tv_controls_test.dart` |
| Format (120 columns) | `fvm dart format .` |
| Kotlin tests | see below |

A change is done when analysis, the format check and all tests pass. They all pass today, so any failure is new. Lines such as `GetDataFromUrl failed: HTTP 400` in the test output are expected.

Kotlin tests run through an app that includes the plugin. The example app is enough:

```sh
(cd example && fvm flutter build apk --config-only)   # once, creates gradlew
(cd example/android && ./gradlew :better_player_plus:testDebugUnitTest)
```

## Where things are

- `lib/better_player_plus.dart` is the public API. Anything the app needs must be exported there.
- `lib/src/core/better_player_controller.dart` is the centre: sources, tracks, retries and events.
- `lib/src/controls/` has one set of controls per interface: Material (phones), Cupertino, and `better_player_tv_controls.dart` for remotes. A new control usually belongs in Material and TV.
- `lib/src/video_player/` is the bridge to native code. `method_channel_video_player.dart` and `android/.../BetterPlayerPlugin.kt` must agree on every method name and argument.
- `android/src/main/kotlin/uz/shs/better_player_plus/` is the Android side, and `BetterPlayer.kt` owns ExoPlayer. `docs/streaming-performance.md` explains its buffering, retry and live rules, and how to measure on a device.
- `test/` uses `mock_method_channel.dart` and `mock_video_player_controller.dart` in place of a device.

## Traps

- Gradle files are Groovy. Do not add `.kts` versions beside them: Gradle reads only one of the two, so they drift apart.
- `ios/Classes/BetterPlayerPlugin.h` and `.m` register the plugin and must stay, though the rest of the iOS code is Swift. FlixQuest ships for Android only, so nobody regularly tests iOS: say so when you change it.
- The thumbnail guides in the root describe server-side thumbnails, which are a proposal. The code only previews frames it can load itself.

## iOS and macOS, for later

FlixQuest ships for Android only today, but iOS and macOS are planned. Nothing here builds for macOS yet, and the iOS code has not been compiled recently.

- Start from the Swift code in `ios/Classes/`. It is newer than the Objective-C code it replaced and has pre-rolls, which that never had.
- The old Objective-C player was deleted in December 2026. The last commit that has it is `2903027849cf179e80c12681562e38da8ce2b8df`. Use it to check how something used to behave, not as code to bring back: it declares the same class names as the Swift files.

```sh
git ls-tree --name-only 2903027 ios/Classes/
git show 2903027:ios/Classes/BetterPlayer.m
```

The same commit has the other files removed then: the unused `*.gradle.kts` files and the `doc/` folder.

## Conventions

- FlixQuest reads this package by path, from a folder beside its own, so a saved change reaches the app at once. Keep the public API compatible, or change the app in the same piece of work. Search the app for a name before renaming or removing it.
- Media can fail, stall or be replaced at any moment. After every `await`, check that the controller is not disposed and that the source is still the same one.
- New behaviour is off or unchanged by default, and is switched on through a configuration class in `lib/src/configuration/`.
- Every fix gets a test that fails without it. Put logic in plain Dart or Kotlin that can be tested without a device.
- Work goes to `main`. Commit or push only when asked, and push here before the app: its CI tests against this branch. Messages look like `fix(android): don't start a replaced source before the resume seek`.
- Other agents may share this checkout. Run `git status` first and stage only your own files by name.

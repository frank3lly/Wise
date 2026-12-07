# Wise client

The Wise client is a Flutter application for Android and Windows. It is
the reading application: it will hold the local library, the PDF and EPUB
readers, annotations and reading statistics. This version contains the
application shell, navigation, design tokens, the monochrome theme and four
placeholder sections.

## Requirements

- Flutter 3.50.2 stable, with Dart 3.14.2. Any later stable Flutter release
  should work.
- Android SDK with a device or emulator for Android builds.
- For Windows builds: a Windows host with Visual Studio 2022 and the **Desktop
  development with C++** workload.

Linux is the development host used to write this project. It is not a supported
client target. Android builds and widget tests run on Linux; the Windows
project is generated and kept buildable but must be compiled on Windows.

## Install and run

From the repository root:

```sh
cd client
flutter pub get
flutter analyze
flutter test
```

To run on an Android device or emulator:

```sh
flutter devices
flutter run -d <device-id>
```

To produce a debug Android build:

```sh
flutter build apk --debug
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

## Windows

On a Windows machine with Visual Studio installed:

```sh
cd client
flutter pub get
flutter build windows
flutter run -d windows
```

The `windows/` project is committed. It cannot be compiled on the Linux
development host, so the Windows debug build is verified on a Windows machine.

## Application shell

- Library, Reading, Statistics and Settings are the four top-level sections.
- Below 720 logical pixels wide, the shell uses a bottom navigation bar.
- At 720 logical pixels and wider, the shell uses a navigation rail.
- The selected section is preserved by an indexed navigation shell, so moving
  between sections does not reset their state.
- The application uses the dark monochrome chrome. A light theme definition is
  ready for the reading surfaces added in later stages.
- Stage 100 uses the platform monospace family for chrome. Custom font files are
  bundled with the library work, not in this stage.

## Layout

```text
client/
  lib/
    main.dart
    app/
      app.dart              Root widget and MaterialApp.router
      router.dart           go_router configuration
      shell.dart            Rail and bottom navigation shell
    design/
      tokens.dart           Colours, spacing, radii, borders and typography
      theme.dart            Dark chrome theme and light reading theme
    features/
      library/presentation/library_screen.dart
      reading/presentation/reading_screen.dart
      stats/presentation/stats_screen.dart
      settings/presentation/settings_screen.dart
    shared/
      widgets/
        section_scaffold.dart
        empty_state.dart
  test/                     Widget tests for navigation and responsive layout
  android/                  Android project
  windows/                  Windows project
```

The API contract shared with the server is in `../contracts/`.

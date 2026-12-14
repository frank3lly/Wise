# Wise client

The Wise client is a Flutter application for Android and Windows. It is
the reading application: it holds the local library, and later the PDF and
EPUB readers, annotations and reading statistics. This version contains the
application shell, navigation, design tokens, the monochrome theme and the
typefaces from the design reference.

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
- The chrome uses IBM Plex Mono and book titles use Literata.

## Typefaces

The design reference ships WOFF2 files for the web prototype. Flutter needs
TrueType or OpenType files, so the application bundles the original TTF
releases of the same families instead of converting the web files. Both
families are licensed under the SIL Open Font License 1.1.

| Family | Files | Licence |
| --- | --- | --- |
| IBM Plex Mono | `assets/fonts/IBMPlexMono-Regular.ttf`, `IBMPlexMono-Medium.ttf`, `IBMPlexMono-SemiBold.ttf` | `assets/fonts/licenses/OFL-IBM-Plex-Mono.txt` |
| Literata | `assets/fonts/Literata-Regular.ttf`, `Literata-Italic.ttf` | `assets/fonts/licenses/OFL-Literata.txt` |

The files come from the official repositories: `IBM/plex` for IBM Plex Mono
and `googlefonts/literata` for Literata. The licence files are kept in the
repository for reference; Flutter does not bundle them as application assets.
IBM Plex Mono is the chrome typeface. Literata is reserved for book titles,
cover typography and the reading surfaces added in later stages.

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
  assets/fonts/             Bundled IBM Plex Mono and Literata TTF files
  test/                     Widget tests for navigation and responsive layout
  android/                  Android project
  windows/                  Windows project
```

The API contract shared with the server is in `../contracts/`.

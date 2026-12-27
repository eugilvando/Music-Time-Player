# Build Music Time on Windows

[README](../README.md) · [Provider configuration](provider-setup.md)

## Requirements

- Windows x64.
- Flutter **3.47.7** / Dart **3.13.5**, the validated baseline. Respect `pubspec.yaml`'s Dart requirement and `pubspec.lock`.
- Visual Studio 2022 with Desktop development with C++, Windows SDK, C++ ATL for the selected MSVC toolset (needed by secure storage), and the components required by `flutter doctor`.
- Inno Setup 6 for the installer.
- Git and network access to download Flutter/Dart/native build dependencies.

Flutter is required for development, not for users of the installer. Keep the checkout and SDK in short writable paths; OneDrive/file-locking tools can interfere with native builds and cleanup.

## Build, analyze and test

From the repository root:

```powershell
flutter doctor
flutter pub get
dart analyze --fatal-infos
flutter build windows --release
Copy-Item build/windows/x64/runner/Release/data/flutter_assets/NativeAssetsManifest.json build/windows/x64/runner/Release/native_assets.json -Force
$env:MUSIC_TIME_LIBMPV = Join-Path $PWD 'build/windows/x64/runner/Release/libmpv-2.dll'
$env:PATH = (Split-Path $env:MUSIC_TIME_LIBMPV) + ';' + $env:PATH
flutter test --no-pub --concurrency=1
```

Machines without a sound device can run the native tests with `MUSIC_TIME_NULL_AUDIO=1`, which selects the silent audio output; the WASAPI output test is then skipped.

The Windows CMake recipe verifies a pinned LGPL libmpv archive and DLL by SHA256. It downloads the archive from the [`audio-runtime-2026-11-02`](https://github.com/eugilvando/Music-Time-Player/releases/tag/audio-runtime-2026-11-02) release, kept apart from the versions of the app because upstream keeps each daily archive for about 30 days. If that fails, the installer of a published version carries the same DLL: `scripts/restore-audio-runtime.ps1` (needs the GitHub CLI) takes it from there and checks it, as GitHub Actions does. Before building, point to it with `$env:MUSIC_TIME_MPV_DLL = "$env:TEMP\music-time-audio-runtime\libmpv-2.dll"`. The recipe also verifies and bundles the official x64 Vulkan loader required by libmpv; no system driver installation is needed. Keep the bundle directory on PATH when running native tests outside the application process.

Validation results are in the GitHub Actions runs. `MUSIC_TIME_LIBMPV` selects the built playback library for native tests; build it first. Test fixtures use temporary or in-memory data. Material-icon test fonts are resolved from this checkout's active Flutter SDK rather than a developer-specific absolute path.

Optional native checks use temporary validation profiles:

```powershell
.\scripts\test-windows-integration.ps1 -Executable "$PWD\build\windows\x64\runner\Release\music_time.exe"
.\scripts\test-data-restart.ps1 -Executable "$PWD\build\windows\x64\runner\Release\music_time.exe"
```

Do not use an active personal profile for reset/restore tests. Do not interpret account mocks as live Google/Microsoft/server validation.

## Create an installer

```powershell
.\scripts\build-installer.ps1 -FlutterSdk 'C:\path\to\flutter'
```

The script checks formatting and analysis, builds Windows, runs tests/native checks, copies the C++ runtime, prepares notices and calls Inno Setup. Output: `dist/MusicTime-Setup-<version>.exe`, with the version of `pubspec.yaml`.

Application binaries live in `build/windows/x64/runner/Release/`. Distribute the complete bundle or the installer, not only `music_time.exe`. Keep third-party licenses/notices with the binaries. See [third-party notices](../THIRD_PARTY_NOTICES.md) and `LICENSES/`.

You do not need to embed provider IDs when building. The app never carries one: each person enters their own Microsoft or Google registration in the installed app. Do not commit private credentials.

## Reproduce the screenshots

```powershell
$env:MUSIC_TIME_LIBMPV = Join-Path $PWD 'build/windows/x64/runner/Release/libmpv-2.dll'
flutter test --no-pub test/figma_review_test.dart
```

This renders the real application widgets with a fictional catalog, generated artwork and in-memory application data. It writes `build/figma-review/*.png` and does not open a personal database or connect a provider. Inter, Bricolage Grotesque and rounded symbols are loaded from the included assets. The artwork/lyrics are demo fixtures; the screenshots do not prove server connectivity.

## Structure

`lib/` contains the application, `test/` the tests, `windows/` the runner, `assets/` production artwork, `installer/` the Inno definition, `scripts/` build/native tooling, `tool/` the screenshot harness and `docs/` the public guides. `release/native-provenance.json` records where the audio library came from and goes into the installer; the validation files beside it are from 3.0.11, kept because old release notes link to them. Binaries are GitHub release assets instead of Git history.

## Release notes

Each version has its notes in `docs/releases/release-<version>.md`. `python3 scripts/changelog.py` puts them at the top of [CHANGELOG.md](../CHANGELOG.md), and `test/changelog_test.dart` fails while the version of `pubspec.yaml` is not there.

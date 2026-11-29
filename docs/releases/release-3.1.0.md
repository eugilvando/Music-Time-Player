# Music Time 3.1.0

Playback stability, lighter background work and a refreshed interface.

## Playback and performance

- Cache and look-ahead downloads wait while the player is buffering or opening a network track, and resume after playback has been steady.
- Downloads write to disk in larger blocks and report progress less often. Playback position is saved without rewriting the whole queue.
- Temporary network errors are confirmed before an error is shown.
- The player records a small local diagnostics log (`playback_diagnostics.log` in the application data folder, 512 KB with one rotated copy). It stores event names, times and durations only, without file names, paths or titles, and is never sent anywhere.

## Fixes

- Cancelling a source synchronization now reports it correctly.
- An interrupted playback attempt can be started again.
- MP3 and FLAC files from cloud sources keep their tags when a later read fails, and are read again.
- Removing one cached track no longer cancels other pending downloads.
- Old artwork files used by the Windows media controls are cleaned up.

## Interface

- Sidebar grouped into Listen, Library and You. A custom sidebar order is shown exactly as saved.
- `Ctrl+F` (`⌘F` on macOS) focuses the search field.
- Home: new Now listening card with Up next and a lyrics button, new default section order, rounded covers and a more visible play button.
- Updated cards, outlined buttons and menus across the application.

## Validation

Builds and tests ran on GitHub Actions only. Native audio tests used a silent output on Windows. Real audio devices, live provider accounts and a visual review of the new screens are still pending.

## Installing

Windows: `MusicTime-Setup-3.1.0.exe`. Ubuntu 24.04: `music-time-preview_3.1.0-0ubuntu1_amd64.deb`. macOS 12+: universal preview zip. The packages are not code signed, so the system may ask for confirmation.

## Going back to 3.0.11

The database schema (18), backup format and preference keys are the same as in 3.0.11. Close Music Time completely (also from the tray) and export a backup or copy your profile folder first.

- **Windows:** run `MusicTime-Setup-3.0.11.exe` from the [3.0.11 release](https://github.com/eugilvando/Music-Time-Player/releases/tag/v3.0.11). If the installer does not replace the newer version, uninstall Music Time first; the profile folder is kept.
- **Ubuntu:** `sudo apt install --allow-downgrades ./music-time-preview_3.0.11-0ubuntu1_amd64.deb`
- **macOS:** replace the application with the 3.0.11 one.

The application does not offer a downgrade by itself, and 3.0.11 will show 3.1.0 as an available update.

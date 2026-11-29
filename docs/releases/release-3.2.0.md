# Music Time 3.2.0

Faster cloud synchronization, more translated screens, usability changes and new library features. This version includes everything in [3.1.0](release-3.1.0.md).

## Cloud metadata

- A first request of 128 KB serves most tags, covers and the MP3 duration, so fewer requests are needed per file.
- OneDrive uses the address that came with the listing, pages of 200 items, shared pauses when the service asks to slow down and one thumbnail per album. A synchronization ends early when nothing changed since the last one.
- Tags are now read from remote M4A, Ogg and Opus files.
- Google Drive and WebDAV read several files at once. Unchanged SMB and local files are not read again.
- The sources screen shows speed, the expected remaining time when it can be estimated and a button to try again after a failed or cancelled synchronization.

## New features

- **Smart playlists:** rules combined with AND or OR over title, artist, album, genre, format, year, duration, plays, favorite, date added and last played. Open them from the Playlists screen. A selection can be saved as a normal playlist.
- **Mini player** (Windows and Linux): a small window kept on top, from the Now Playing screen. `Esc` returns to the full window. Some Linux desktops ignore "always on top".
- **Sleep timer:** 15 to 60 minutes or the end of the current track.
- **Automatic synchronization:** off by default; every hour, every 6 hours or once a day while the application is open. It only starts when nothing is playing.
- **Library health:** tracks without tags or artwork, possible duplicates and a CSV export of the catalog.
- **First run guide** on Home while the library is empty.
- Keyboard shortcuts for playback: space, `Ctrl` (`⌘`) with the arrows, and `F1` for the list.

## Interface and translation

- More interface texts translated, including the tray menu, lyrics and integrations; singular and plural counts.
- Home mixes fit one row with "See all". Last.fm cards are hidden without a profile.
- Cover actions appear under the mouse or keyboard focus. Album and artist menus are grouped; artist mix and radio have their own buttons.
- Album track rows show the track number instead of repeating the cover. Pending playlist items can be moved with buttons.
- Settings search covers every section; cache options are together; restoring interface defaults asks first.
- Named player bar sets, and the letter index only on long lists.

## Not included

- Custom system-wide keyboard shortcuts. The system media keys keep working through the Windows and Linux media controls.
- Tags from remote WAV, AAC and WMA files, and the duration of remote Ogg files.
- A list of the files that failed in a synchronization.
- Code signing.

## Validation

Builds and tests ran on GitHub Actions only. Synchronization speed was not measured against real accounts. Real audio devices, live provider accounts, the mini player on a real desktop and a visual review of the new screens are still pending.

## Installing

Windows: `MusicTime-Setup-3.2.0.exe`. Ubuntu 24.04: `music-time-preview_3.2.0-0ubuntu1_amd64.deb`. macOS 12+: universal preview zip. The packages are not code signed, so the system may ask for confirmation.

## Going back to an earlier version

The database schema (18) and the backup format are the same as in 3.0.11 and 3.1.0. Settings added since then, including smart playlists, are ignored by earlier versions. Close Music Time completely (also from the tray) and export a backup or copy your profile folder first.

- **Windows:** run `MusicTime-Setup-3.0.11.exe` from the [3.0.11 release](https://github.com/eugilvando/Music-Time-Player/releases/tag/v3.0.11). If the installer does not replace the newer version, uninstall Music Time first; the profile folder is kept.
- **Ubuntu:** `sudo apt install --allow-downgrades ./music-time-preview_3.0.11-0ubuntu1_amd64.deb`
- **macOS:** replace the application with the 3.0.11 one.

The application does not offer a downgrade by itself, and the earlier version will show 3.2.0 as an available update.

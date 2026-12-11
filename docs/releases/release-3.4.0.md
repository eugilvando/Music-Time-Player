# Music Time 3.4.0

For libraries converted to another format, such as MP3 to Opus.

## Keep your data after converting

Settings → Library and metadata → **Converted files**

- Pairs each missing file with the new one in the same folder with the same name.
- Shows the pairs, the files without a replacement and the doubtful ones before changing anything.
- Moves plays, favorites, playlists, queue, pending scrobbles, manual edits, date added and lyric offsets.
- Saves a copy of the database first. The copy needs about as much disk space as the database.
- Convert, synchronize, then link. The originals must be out of the synchronized folder. Do not remove the source: removing it deletes its plays and favorites.

## Also

- Ogg Opus and Vorbis files on OneDrive now show their duration.
- **Reduce audio dropouts** (Settings → Playback and audio), off by default.
- Less background work: local files are not rechecked for continuous playback, the cache frees some room at once, and one failed audio output query no longer reapplies the equalizer.
- Library health lists files whose tags were not read and files without duration.
- **Ctrl + .** opens the settings.
- Optional global shortcuts on Windows (Settings → General → Keyboard shortcuts).

## Validation

Builds and tests ran on GitHub Actions. Linking converted files, global shortcuts and the audio option were not tried on a real library or desktop.

## Installing

Windows: `MusicTime-Setup-3.4.0.exe`. Ubuntu 24.04: `music-time-preview_3.4.0-0ubuntu1_amd64.deb`. macOS 12+: universal preview zip. The packages are not code signed, so the system may ask for confirmation.

## Going back to an earlier version

The database schema (18) and the backup format are the same as in 3.3.0. Close Music Time completely (also from the tray) and export a backup first. Linked data stays on the new files.

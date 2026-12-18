# Music Time 3.5.0

For libraries converted to another format, such as MP3 to Opus, and a new settings layout. This version also carries everything planned for 3.4.0, which was never published.

## Settings in seven groups

Appearance, Interface and player, Playback and audio, Sources and library, Storage, Integrations and System.

- Each subject has one place. Typography, lyrics, interface information, animations, cleanup and overview no longer repeat.
- Sources, library health and converted files are together in **Sources and library**.
- Cache and downloads share **Storage**, with a switch between the summary and the offline files.
- Window and tray, keyboard shortcuts, backup, maintenance and About are in **System**.
- Your preferences keep their names and values, so nothing is lost.

## Keep your data after converting

Settings → Sources and library → **Converted files**

- Pairs each missing file with the new one in the same folder with the same name.
- Shows the pairs, the files without a replacement and the doubtful ones before changing anything.
- Moves plays, favorites, playlists, queue, pending scrobbles, manual edits, date added and lyric offsets.
- Saves a copy of the database first. The copy needs about as much disk space as the database.
- Convert, synchronize, then link. The originals must be out of the synchronized folder. Do not remove the source: removing it deletes its plays and favorites.

## Clean what the old files left behind

Settings → Storage → Cleanup → **Files of old tracks**

- Finds cache and permanent downloads of tracks that left the source or were linked to another file, such as the MP3 files after converting.
- Shows how many files and how much space before removing anything.
- Plays, favorites and playlists do not change.

## Repair the library

Settings → Sources and library → **Repair the library**

- Rebuild the search, which fixes results that do not show up.
- Copy a report with the catalog counts.

## All cleanup in one place

Settings → Storage → **Cleanup** lists every cleanup action with what it removes and, when known, how much space it holds: audio cache, incomplete downloads, artist photos, downloaded biographies and lyrics, files of old tracks, orphan tracks and database compaction. Each one asks for confirmation; the ones that change the database save a copy first.

## Find your data folder

Settings → System → **Data folder** shows where the database and app files are kept, opens the folder and copies the path.

## Easier to find things

- Settings pages now use a centered column instead of the full window width.
- Library display (grouping artists and albums, libraries per source) moved to Interface and player.
- Artist biographies and photos moved to Integrations, under Artist data.
- Library maintenance (health, converted files, repairs) is a screen of its own, opened from Sources.
- Offline mode explains what it does and sits with availability in Storage.
- Texts and section names now match between search and the page.
- About is its own item again; settings titles line up with the content column; items inside each group follow a clearer order (audio stability now closes Playback and audio).
- Permanent downloads and the automatic cache lists have Delete all, besides removing one track at a time.
- Storage uses the full window width; download lists are collapsible and shown as a compact table with album, format, status and size.
- The collection summary no longer counts files that were replaced after converting formats.

## Also

- Removing a source with many cached or downloaded tracks no longer hangs: cache and downloads are removed in batches.
- Ogg Opus and Vorbis files on OneDrive now show their duration.
- **Reduce audio dropouts** (Settings → Playback and audio), off by default.
- Less background work: local files are not rechecked for continuous playback, the cache frees some room at once, and one failed audio output query no longer reapplies the equalizer.
- Library health lists files whose tags were not read and files without duration.
- **Ctrl + .** opens the settings.
- Optional global shortcuts on Windows (Settings → System → Keyboard shortcuts).

## Validation

Builds and tests ran on GitHub Actions. Linking converted files, cleaning old files, global shortcuts, the audio option and the new settings layout were not tried on a real library or desktop.

## Installing

Windows: `MusicTime-Setup-3.5.0.exe`. Ubuntu 24.04: `music-time-preview_3.5.0-0ubuntu1_amd64.deb`. macOS 12+: universal preview zip. The packages are not code signed, so the system may ask for confirmation.

## Going back to an earlier version

The database schema (18) and the backup format are the same as in 3.3.0. Close Music Time completely (also from the tray) and export a backup first. Linked data stays on the new files.

# Music Time 3.3.0

Since December 2026, free Last.fm accounts can only connect, send the current track and scrobble. This version works with such an account and uses ListenBrainz for the features that needed those reads.

## Free Last.fm accounts

- The app no longer requests the Pro-only Last.fm features. Pending favorites and saved data are kept.
- **Export saved Last.fm data** (Settings → Integrations → Last.fm) writes a CSV without keys or sessions.
- With a Pro account, turn on **My Last.fm account is Pro** under Advanced to get the previous features back.

## ListenBrainz recommendations

Off by default. Connect your account and turn on **Use ListenBrainz recommendations** under Settings → Integrations.

- Artist highlights, mixes and "most popular" playlists use ListenBrainz global listening numbers.
- Similar artists and artist radio also use ListenBrainz, after your library data.
- Album popularity, genre and mood playlists.
- Home mixes **Your top tracks** (all time and last month), with your local plays as the last resort.
- **Prioritize data from** chooses ListenBrainz or Last.fm when both are connected. Statistics start with that service. Personal counts are never added together.
- Optional: send new favorites to ListenBrainz, and import its loved tracks after review.

Artists are identified through MusicBrainz, only when a single artist matches the name. Answers are saved for a week and used when offline or when a service fails.

## Also

- Online titles with typographic apostrophes, quotes and dashes now match your file tags.

## Limits

- ListenBrainz data differs from Last.fm data: order and coverage change. Some artists are not found, and then your own plays order the selection.
- Album popularity needs the same album title as MusicBrainz; other editions may show no card.
- Pro mode was tested with simulated answers only.

## Validation

Builds and tests ran on GitHub Actions. A read-only check against the real ListenBrainz API found results for 24 of 30 artists; five of the other six failed because MusicBrainz was busy. The new screens were not reviewed on a real desktop.

## Installing

Windows: `MusicTime-Setup-3.3.0.exe`. Ubuntu 24.04: `music-time-preview_3.3.0-0ubuntu1_amd64.deb`. macOS 12+: universal preview zip. The packages are not code signed, so the system may ask for confirmation.

## Going back to an earlier version

The database schema (18) and the backup format are the same as in 3.2.0. Close Music Time completely (also from the tray) and export a backup or copy your profile folder first. Version 3.2.0 shows errors for the Last.fm features that now require Pro.

- **Windows:** run `MusicTime-Setup-3.2.0.exe` from the [3.2.0 release](https://github.com/eugilvando/Music-Time-Player/releases/tag/v3.2.0). If the installer does not replace the newer version, uninstall Music Time first; the profile folder is kept.
- **Ubuntu:** `sudo apt install --allow-downgrades ./music-time-preview_3.2.0-0ubuntu1_amd64.deb`
- **macOS:** replace the application with the 3.2.0 one.

The earlier version will show 3.3.0 as an available update.

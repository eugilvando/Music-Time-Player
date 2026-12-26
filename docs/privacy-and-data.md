# Privacy, data and recovery

Music Time runs locally, without a Music Time backend. The installed app creates its own profile; no demonstration catalog or personal developer database is bundled.

## Storage

- The Windows application profile is normally under `%APPDATA%\com.example\Music Time`.
- SQLite stores the catalog, references, artwork, playlists, favorites, history, queue, the last twenty queues left before their end (not in the backups), managed download/cache state and supported application data.
- Preferences store interface and source configuration. OAuth sessions/server secrets use the system secure-storage integration, not a shared repository config.
- Explicit downloads and automatic audio cache occupy local disk separately from original music. Artwork is shared by content hash, but large collections and cover images still consume space.
- Since 3.1.0 a local `playback_diagnostics.log` (512 KB, one rotated copy) records playback event names, times and durations, without file names, paths or titles. It is not uploaded; you may delete it.
- Smart playlist rules are stored with the preferences and are part of backups.
- The CSV export of the library health view is written only where you choose and describes your catalog; share it with the same care as your library.
- Build output, account configuration, provider credential JSON, databases, caches, personal backups and logs are excluded from this public repository.

## Network access

Connecting a source contacts the provider/server you selected. Automatic synchronization, off by default, repeats the synchronization of connected sources while the app is open. Microsoft/Google authentication opens their browser pages and receives a loopback callback. Synchronization reads the selected scope; playback/downloads can request audio and artwork. Source credentials must not be sent to issue trackers or chat.

Optional Last.fm requests can send the configured user profile and track/artist/album information; authorized now-playing/scrobbles send listening metadata. Artist portraits/biographies query TheAudioDB by artist name. Optional LRCLIB fallback queries music metadata to find lyrics. Those services have their own policies and availability. These integrations can be left unconfigured or disabled where exposed in Settings.

Offline mode prevents new remote audio resolution/transfers and restricts playback to available files. It is a playback/availability control, not a general-purpose firewall or a promise to block every unrelated network operation in the process.

## Favorites on ListenBrainz (5.2.0)

*Keep favorites the same on ListenBrainz* is off until you turn it on. Before joining, it reads the loved songs of the connected account and shows what would come and go. From then on it asks once a day, when nothing plays, whether something changed; a favorite added or removed in the app is sent as the recording ListenBrainz knows, found by artist, title and album. What was the same on both sides stays in the local database, by account, and is erased when you turn it off. More than 20 favorites leaving at once always waits for your answer.

## New versions, survey and reports

Once a week, unless you choose another period or *Never* in **About**, the app reads the public list of versions of this project on GitHub to tell you that there is a new one. Nothing about you or your library is sent. It is not done in the offline mode. The new version is downloaded from the releases of this project only when you ask, or by itself if you turn on *Download by itself*; the app checks that it is the published file, and installs it only when you ask.

The survey opens a form of Google in your browser; the app sends nothing to it. *Copy information for a report* puts in the clipboard the version, the system, the size of the window and of the library, the kinds of sources and when the screen stopped answering (time and pages), without names of songs, folders, addresses or accounts.

While a server does not answer, the app asks it again with a single short question, from thirty seconds to fifteen minutes apart.

## Playlists and covers (5.1.0)

To generate a mix or a radio, the names of the artists may be sent to the recommendation services you turned on, as before; the answers are kept for some days. In the offline mode only what is kept is used. Covers and pictures of the month are drawn on this computer. A cover is written beside the playlist only if you use the folder of playlists. What you left out of mixes, and how each playlist was made, stay in the local database and go in the backups.

## Catalog changes and deletion

Editing metadata, merging catalog entities, hiding a source and removing playlist occurrences do not rewrite, rename or delete original music. Removing managed downloads/cache is different from deleting original files. Reset and restore are explicit maintenance operations with confirmations; read their dialog carefully.

## Backups

Automatic backups are written once a week to the data folder of the app, or to the folder you choose, and are never uploaded by Music Time itself. They hold the library, playlists, favorites, history (with the plays read from ListenBrainz and Last.fm), queue, preferences and source application IDs, without a password: keep them where you would keep a list of what you own and listen to. Passwords, keys and sessions are only written to a backup that you encrypt with a password.

A copy is also made before restoring or erasing all data, and stays in the `backups` folder of the app until you delete it.

Music files, downloads and cache are not included. See [backup instructions](backup.md).

## Reporting an issue

Include Windows version, Music Time version, source type, steps, a sanitized error message and the audio container/codec when known. Remove tokens, client secrets, authorization URLs, server passwords, local usernames, personal music paths and private account details before attaching diagnostics. This release does not yet provide a complete sanitized diagnostic-export workflow.

[README](../README.md) · [Provider setup](provider-setup.md)

## Statistics cache and exports

Statistics stores bounded derived reports by Last.fm profile and period in the local database, separately from local listening history. The cache is excluded from backups and discarded on restore/reset. CSV export is explicit and contains profile name, listening metadata, date ranges and coverage, without API keys or sessions. Generated playlists store references to tracks already in the user's library. No report is uploaded to a Music Time server.

*Your year in music* reads the plays of the year and of the one before from the source chosen in Statistics. What Last.fm or ListenBrainz answers stays in the local database, so each period is asked once; it is in the backup when History is included and is discarded on reset. The image and the playlist are made on this computer and are not posted anywhere.

## One history (5.0.1)

With a ListenBrainz account connected, or a Last.fm Pro one, Music Time reads the plays of that account, from the newest to the first, and keeps them in the local database. They are matched with the library on this computer and join the history, the counts and Discover. Nothing about the library is sent for this, and nothing is changed in the services. It stops with *Include what other players played* off, with *Use local data only* or offline; turning it off takes those plays out of the counts. Since 5.1.0 this happens when the app opens and when Statistics opens after more than fifteen minutes, and not while the app is in use; the first reading of a long history goes on with pauses.

## Artist playlist templates — 2.4.0

Artist names are sent to Last.fm only to request global top tracks or similar artists. Personal-period selections use the already loaded report. Rankings have a seven-day cache and at most 50 global artist payloads. Generated playlists save local catalog references only; suggestions require explicit confirmation. Sidebar preferences are included when exporting preferences; older executables can reject the new preference ranges/lists.

## Optional Brainz services (3.0.9)

ListenBrainz receives artist/title, optional album and duration, and playback start
time for eligible listens only when the corresponding upload option is enabled.
Current-track announcements omit the timestamp. The token is kept in the system
vault and included only in encrypted credential backups. Pending sends are stored
locally and isolated by account. No existing history is automatically uploaded.

Optional MusicBrainz lookups send the artist name and application identification.
They cache artist identity and genres without modifying files. Local recommendations
use catalog genres, playlists, era and favorites without sending the library.
New Brainz integrations are off by default; Last.fm preferences are preserved.

## ListenBrainz recommendations (3.3.0)

Off by default. When turned on, artist names are sent to MusicBrainz to find an
identifier, and the identifier, tag names and recording identifiers are sent to
ListenBrainz with your token. Your top tracks are read with your user name. Answers
are cached in the local database for about a week (statistics for a day), are
excluded from backups and are discarded on restore/reset. Offline mode and
"Use local data only" stop these queries; saved answers stay available.

Sending favorites is a separate option, also off by default. For each new favorite
the artist, title and album are sent to identify the recording, which is then marked
as loved on your account. Removing a favorite in the app does not remove it there.
Pending sends are stored locally per account. Importing loved tracks only changes
local favorites, after you confirm.

## Free Last.fm accounts (3.3.0)

Unless you declare a Pro account, the app only authorizes, announces the current
track and scrobbles on Last.fm. Previously saved data stays on your computer and can
be exported to a CSV file without keys or sessions.


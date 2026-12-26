<p align="center">
  <img src="assets/branding/icon.svg" width="88" alt="Music Time icon">
</p>

<h1 align="center">Music Time</h1>

<p align="center">
  A personal desktop player for your own music: local files, network folders and media servers.<br>
  Windows · Ubuntu · macOS (preview)
</p>

<p align="center">
  <a href="https://github.com/eugilvando/Music-Time-Player/releases/tag/v5.2.3"><b>Download 5.2.3</b></a> ·
  <a href="https://eugilvando.github.io/Music-Time-Player/en/">Website</a> ·
  <a href="CHANGELOG.md">Release notes</a> ·
  <a href="README.pt-BR.md">Português</a>
</p>

![Home](docs/images/en/home.webp)

![Discover: album of the day and how much of the library was heard](docs/images/en/discover.webp)

## Screenshots

| Library | Songs |
| --- | --- |
| ![Library](docs/images/en/library.webp) | ![Songs](docs/images/en/songs.webp) |

| Albums | Artists |
| --- | --- |
| ![Albums](docs/images/en/albums.webp) | ![Artists](docs/images/en/artists.webp) |

| Genres | An artist |
| --- | --- |
| ![Genres](docs/images/en/genres.webp) | ![Page of an artist](docs/images/en/artist.webp) |

| Now Playing | Lyrics |
| --- | --- |
| ![Now Playing, vinyl style](docs/images/en/now-playing.webp) | ![Now Playing with lyrics](docs/images/en/lyrics.webp) |

| Statistics | Playlists |
| --- | --- |
| ![Statistics](docs/images/en/statistics.webp) | ![Playlists](docs/images/en/playlists.webp) |

| Folders | In shades of one color |
| --- | --- |
| ![Folders of the library](docs/images/en/folders.webp) | ![Home with Make it pop turned off](docs/images/en/home-calm.webp) |

![Home in the dark theme](docs/images/en/home-dark.webp)

<sub>Screenshots from version 5.2.0 with a fictional demonstration library.</sub>

## Features

- **Design:** colored cards and large numbers in light and dark, chosen on a welcome page, top navigation with groups you can organize (or the classic side menu), floating player bar, floating queue and lyrics panels and a redesigned full screen.
- **Sources:** folders and files on the computer, WebDAV, Jellyfin, Emby and Windows SMB shares. OneDrive and Google Drive are optional, with your own application ID.
- **Library:** songs, albums, artists, genres, years and the folders of each source, which can be hidden and shown again, with search, filters and metadata edits that never rewrite your files.
- **Discover:** album of the day, a blind album, an hour never played, a map of your genres by decade, forgotten favorites and unfinished discographies.
- **Playback:** queue, the last queues to go back to, intelligent queue and Smart Flow, tracks joined with no pause or with crossfade, equal volume by track or album, 5-band equalizer with preamp and speaker profiles, AutoEQ import, one profile per output device and a sleep timer.
- **Playlists:** manual and rule-based smart playlists, M3U8 import and export, a folder kept in sync with your phone (OneDrive and Symfonium) with covers, automatic playlists, generated playlists that can be edited, joined and made again, a cover drawn for each one, artist mixes, radios built from your library (genre, decade, track, album, favorites and discovery) and playlists from your listening (most played, on the rise, new this period, albums of the period, deep cuts and more).
- **Offline:** downloads, automatic cache and an offline mode that shows only what plays without a connection and turns on by itself.
- **Lyrics:** local, embedded and online, with synchronized scrolling.
- **Extras:** Statistics, *Your year in music*, one history with what you played in other apps, weekly and library numbers, Last.fm, ListenBrainz, MusicBrainz, library health with CSV export and automatic or selective backups.
- **Desktop:** music and playlists dragged over the window or opened with the app, start with the system, system media controls, tray, keyboard shortcuts (`F1`), global shortcuts on Windows and a mini player on Windows and Linux. New versions are downloaded and checked by the app when you ask, and installed by it on Windows.
- **Appearance:** light, dark or system theme, eight accent colors, colorful or in shades of one color, or the color of the album playing, cover gradients, ten looks of the player bar, in blocks you organize, a vinyl style for Now playing, 18 bundled Google Fonts, three icon packs with adjustable size, English and Brazilian Portuguese.

## Install

| System | Package | Notes |
| --- | --- | --- |
| Windows x64 | `MusicTime-Setup-5.2.3.exe` | Main target. |
| Ubuntu 24.04 amd64 | `music-time-preview_5.2.3-0ubuntu1_amd64.deb` | [Guide](docs/ubuntu-preview.md) |
| macOS 12+ (Intel and Apple Silicon) | `MusicTime-5.2.3-macos-preview.zip` | Experimental. [Guide](docs/platform-previews.md) |

Packages are **not code signed**, so your system may ask for confirmation. Check the SHA256 file in the release first.

Then open **Settings → Sources and library**, add a folder or a server, synchronize and press Play. Closing the window keeps Music Time in the tray; use **tray → Exit** to quit.

## Cloud with your own ID

OneDrive (personal accounts) and Google Drive need **your own OAuth Client ID**; none is bundled. They stay out of **Add source** until you turn on **Settings → Sources and library → Advanced → Cloud with your own ID**. Who already had an ID or an account keeps everything as it was. Google Drive uses the restricted, read-only `drive.readonly` scope. Step by step: [provider setup](docs/provider-setup.md).

## Current limits

- 5.2.3 was validated on GitHub Actions and in Windows pre-releases. The playlist folder was tried on a real Windows computer with OneDrive. Not every screen, device and cloud account was.
- Free Last.fm accounts can only scrobble and send the current track; rankings and recommendations come from ListenBrainz (optional) or from previously saved data.
- macOS has not been validated on a real device.
- No streaming service, bundled music or Music Time backend.
- Tags of remote WAV, AAC and WMA files are not read.

## Documentation

[Build from source](docs/building.md) · [Backups](docs/backup.md) · [Statistics](docs/listening-insights.md) · [Integrations](docs/optional-integrations.md) · [Privacy and data](docs/privacy-and-data.md) · [Security](SECURITY.md)

## License

[MIT](LICENSE) for Music Time's own code. Dependencies keep their own licenses: see [third-party notices](THIRD_PARTY_NOTICES.md). Your music and artwork remain the property of their owners.

Design by **Gilvando Souza**.

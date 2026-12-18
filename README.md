<p align="center">
  <img src="assets/branding/icon.svg" width="88" alt="Music Time icon">
</p>

<h1 align="center">Music Time</h1>

<p align="center">
  A personal desktop player for your own music: local files, cloud libraries and media servers.<br>
  Windows · Ubuntu · macOS (preview)
</p>

<p align="center">
  <a href="https://github.com/eugilvando/Music-Time-Player/releases/tag/v3.3.0"><b>Download 3.3.0</b></a> ·
  <a href="docs/releases/release-3.3.0.md">What's new</a> ·
  <a href="README.pt-BR.md">Português</a>
</p>

![Home](docs/images/home.png)

## Screenshots

| Library | Songs |
| --- | --- |
| ![Library](docs/images/library.png) | ![Songs](docs/images/songs.png) |

| Albums | Artists |
| --- | --- |
| ![Albums](docs/images/albums.png) | ![Artists](docs/images/artists.png) |

| Now Playing | Lyrics |
| --- | --- |
| ![Now Playing, vinyl style](docs/images/now-playing.png) | ![Lyrics panel](docs/images/lyrics.png) |

| Playlists | Settings |
| --- | --- |
| ![Playlists](docs/images/playlists.png) | ![Settings](docs/images/settings.png) |

<sub>Screenshots from version 3.2.0 with a fictional demonstration library.</sub>

## Features

- **Sources:** local files, OneDrive, Google Drive, WebDAV, Jellyfin, Emby and Windows SMB shares.
- **Library:** songs, albums, artists, genres, years and folders, with search, filters and metadata edits that never rewrite your files.
- **Playback:** queue, intelligent queue and Smart Flow, crossfade, 5-band equalizer, AutoEQ import, one profile per output device and a sleep timer.
- **Playlists:** manual and rule-based smart playlists, M3U8 import and export, artist mixes and radio.
- **Offline:** downloads, automatic cache and an offline-only mode.
- **Lyrics:** local, embedded and online, with synchronized scrolling.
- **Extras:** Listening Insights, Last.fm, ListenBrainz, MusicBrainz, library health with CSV export and selective backups.
- **Desktop:** system media controls, tray, keyboard shortcuts (`F1`) and a mini player on Windows and Linux.
- **Appearance:** light, dark or system theme, accent color, three icon packs, English and Brazilian Portuguese.

## Install

| System | Package | Notes |
| --- | --- | --- |
| Windows x64 | `MusicTime-Setup-3.3.0.exe` | Main target. |
| Ubuntu 24.04 amd64 | `music-time-preview_3.3.0-0ubuntu1_amd64.deb` | [Guide](docs/ubuntu-preview.md) |
| macOS 12+ (Intel and Apple Silicon) | `MusicTime-3.3.0-macos-preview.zip` | Experimental. [Guide](docs/platform-previews.md) |

Packages are **not code signed**, so your system may ask for confirmation. Check the SHA256 file in the release first.

Then open **Settings → Music sources**, add a folder or a cloud source, synchronize and press Play. Closing the window keeps Music Time in the tray; use **tray → Exit** to quit.

## Cloud accounts

OneDrive (personal accounts) and Google Drive need **your own OAuth Client ID**; none is bundled. Google Drive uses the restricted, read-only `drive.readonly` scope. Step by step: [provider setup](docs/provider-setup.md).

## Current limits

- 3.3.0 was validated on GitHub Actions only. Real audio hardware, live cloud accounts and the new screens on a real desktop are still pending.
- Free Last.fm accounts can only scrobble and send the current track; rankings and recommendations come from ListenBrainz (optional) or from previously saved data.
- macOS has not been validated on a real device.
- No streaming service, bundled music or Music Time backend.
- No custom system-wide shortcuts. Tags of remote WAV, AAC and WMA files are not read.

## Documentation

[Build from source](docs/building.md) · [Backups](docs/backup.md) · [Listening Insights](docs/listening-insights.md) · [Integrations](docs/optional-integrations.md) · [Privacy and data](docs/privacy-and-data.md) · [Security](SECURITY.md) · [Go back to an earlier version](docs/releases/release-3.3.0.md#going-back-to-an-earlier-version)

## Code signing

Free code signing provided by [SignPath.io](https://signpath.io), certificate by [SignPath Foundation](https://signpath.org). See the [code signing policy](CODE_SIGNING_POLICY.md) and the [privacy notes](docs/privacy-and-data.md).

## License

[MIT](LICENSE) for Music Time's own code. Dependencies keep their own licenses: see [third-party notices](THIRD_PARTY_NOTICES.md). Your music and artwork remain the property of their owners.

Design by **Gilvando Souza**.

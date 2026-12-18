# Code signing policy

Free code signing provided by [SignPath.io](https://signpath.io), certificate by [SignPath Foundation](https://signpath.org).

This policy applies to the Windows installer (`MusicTime-Setup-*.exe`) published on the
[Releases page](https://github.com/eugilvando/Music-Time-Player/releases).

## What is signed

Only binaries built from this repository by the GitHub Actions workflow
`.github/workflows/windows.yml`. Third-party binaries (for example libmpv) are
shipped as described in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and are
not re-signed under this project's name.

## Roles

| Role | Person |
| --- | --- |
| Author | [eugilvando](https://github.com/eugilvando) |
| Reviewer | [eugilvando](https://github.com/eugilvando) |
| Approver | [eugilvando](https://github.com/eugilvando) |

Every signing request is approved manually. All team members use multi-factor
authentication for GitHub and SignPath.

## Privacy

Music Time does not collect telemetry. It contacts only the services you connect
or enable (your cloud storage, Last.fm, ListenBrainz, MusicBrainz and lyrics
providers). See [docs/privacy-and-data.md](docs/privacy-and-data.md).

# Music Time 4.0.0

A new look: **Paper and coral**, in light and dark.

## What changed

- New colors for both themes: warm paper in light, deep teal-gray in dark, with the coral accent.
- Navigation is now at the top, in pill tabs. What does not fit goes into **More**.
- The player is a floating, rounded card above the content.

## Also in this version

- Genres separated by comma or semicolon count as separate genres: a track tagged "Rock, Pop" appears in Rock and in Pop. The search index is rebuilt once on the first start.
- Tracks whose ID3 tag had one damaged frame no longer lose the whole tag.
- Opus and Vorbis files tagged with ALBUM_ARTIST, TRACK, DISC or YEAR (common after converting) now show album artist, track number, disc and year.

## Going back

Settings → Appearance → **Design 4.0**

- **Paper and coral colors**: turn off to return to the version 3 colors.
- **Classic side menu**: turn on to return to the sidebar and the full-width player bar.
- You can also install 3.5.0 over this version. The database (schema 18) and the backup format did not change, and the new settings are only added, so 3.5.0 reads everything.

The packages are not code signed, so the system may ask for confirmation.

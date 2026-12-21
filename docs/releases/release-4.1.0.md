# Music Time 4.1.0

More fonts, an accent color that follows the album playing, better sorting and a faster library.

## Fonts

Sixteen Google Fonts now come with the app, next to Inter and Bricolage Grotesque: DM Sans, Figtree, Geist, Instrument Sans, Manrope, Onest, Outfit, Plus Jakarta Sans, Rubik, Sora, Space Grotesk, Ubuntu Sans and Urbanist for titles and texts, and Funnel Display, Syne and Unbounded for titles only. Choose them in Settings → Appearance → Typography. Each font comes in four weights (regular, medium, semibold and bold), so it does not depend on what is installed on the computer.

The title font now applies everywhere titles appear: the home page, library, queue, lyrics, full screen, statistics and artist pages. Before, some of those titles always used Bricolage Grotesque. The "Music Time" name keeps its own font.

The licences of the bundled fonts (SIL Open Font License, and the Ubuntu Font Licence for Ubuntu Sans) are in About → Third-party licenses.

## Accent color from the album cover

Settings → Appearance → Theme and colors → Accent color source now offers Manual, Windows color and Album cover. With Album cover, the accent follows the cover of the album playing:

- The color is picked once per album, so it does not change between tracks of the same album.
- It is adjusted to the brightness of the built-in colors, so buttons and text stay readable in the light and dark themes.
- Covers without color (black and white, gray) and tracks without a cover use the color chosen below, now called the fallback color.
- With nothing playing, the color of the last cover stays.

## Sorting the library

- Each list keeps its own order and direction: sorting Albums by year no longer changes Songs or Artists.
- Each list offers the orders that make sense for it. New: Year (songs), Release year and Number of tracks (albums), Number of albums and Number of tracks (artists), Number of tracks (genres, years and decades).
- Sorting songs by artist, album or year keeps each album in disc and track order, also in descending order. Songs without artist, album or year go last.
- An opened album always starts in disc and track order; before, a descending album list showed its tracks backwards.
- Years and decades are sorted as numbers.

## Faster library

- Favorites show up at once instead of opening empty while the whole library was prepared.
- Artists, album artists, albums and genres are prepared in the background right after the library loads, with their saved order and filters, so the first visit to those pages shows them at once.
- After each song, only the play counts are read again. Before, the app rebuilt the library index, reloaded covers and checked every file on disk, so pages often started over.
- The library database now uses write-ahead logging: saving history and the playback position no longer holds up reading the library.
- Changing a setting no longer rebuilds the app's themes from scratch.
- Play counts are kept up to date as you listen instead of being added up from the whole history on every page.
- Names with numbers sort by value: "Track 2" before "Track 10", "Vol. 9" before "Vol. 10". The library index is rebuilt once on the first start.
- While playback is paused, the equalizer checks the audio output less often.
- The blur behind the floating player bar can be turned off in Settings → Interface → Organize player bar; the bar then becomes more opaque. Useful if scrolling stutters on weaker graphics cards.

## Playlists from Listening Insights

The playlist builder was redesigned: the ways to create a playlist are grouped as cards (This period, Rediscover, By artist, By style), with the options and a live preview beside them. Four new ways:

- **On the rise:** songs you played more than in the previous period.
- **New this period:** songs heard in this period and not in the previous one.
- **Albums of the period:** your most played albums, whole and in track order.
- **Deep cuts:** songs of your top artists that you did not play in the period, alternating artists and albums.

The playlist name now says what it is and the period, such as "Most played · 21/11–21/12".

## Filters and cards

- The page filters were redesigned: quick toggles (favorites, offline), listening (all, heard, never heard), content (artist, album, genre, year, format), origin (source, account, folder) and visibility. Long lists such as artists, albums and folders open with a search box, and the dialog counts the songs that pass before you apply. The filter button shows how many filters are on.
- Album and artist cards no longer show a gray box on hover: the artwork lifts slightly instead.
- On artist pictures the favorite heart sits on the bottom edge of the circle, clear of the card buttons.

## Settings, reorganized

- Appearance: Covers and background moved here from Interface.
- Interface: the two player bar sections come right after the menu; "Show only offline music on Home" moved here from Library.
- Playback starts with the Equalizer.
- Storage: "Storage and cache" is now "Space used", and cover optimization and database compaction moved from System to Storage, next to Cleanup.

## Going back

The database (schema 18) and the backup format did not change. To go back, install 4.0.0 over it; it opens the database in its new mode normally. With Album cover chosen, 4.0.0 uses the manual color; fonts that 4.0.0 does not have go back to Bricolage Grotesque and Inter.

The packages are not code signed, so the system may ask for confirmation.

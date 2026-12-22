# Music Time 4.2.0

A page to explore the part of the library you never played, a new Vinyl style, an equalizer with preamp, less memory and almost no processor use in the background.

## Discover

A new page in the menu, next to the library, made of big cards:

- **Album of the day**: a whole album never played, with another draw one tap away, beside how much of the library you already heard.
- **Leave it to chance**: a decade, a blind album whose cover only shows once it plays, and an hour of songs never played.
- **Map of your collection**: genres by decade. Bigger discs have more songs and the ring shows how much you heard; tap one to play the rest.
- **Close to what you have been playing**, **Loved and forgotten** and **Finish the discography**.

Heard means played here or reported by ListenBrainz or Last.fm from another player, matched with your files. The page is prepared once a day and stays the same until the next day, or until you shuffle it.

## Listening from other players

- ListenBrainz: what was already read is kept, and only new listens are asked for.
- Plays are matched with the library even with edition notes, guest artists or another spelling of the artist.

## In the background

- With the window in the tray or minimized, the app stops drawing. Before, it kept redrawing the hidden window about 12 times per second. Music, queue, media keys, tray menu and scrobbles keep working.
- After 20 seconds hidden, covers, prepared lists and the database cache leave the memory. They are read again when the window comes back, so covers may take a moment to appear.
- Cloud libraries: a cloud track that finishes caching no longer makes the app read and prepare the whole library again. Only the offline marks are updated, and nothing is read while the window is hidden.

## Memory

- The image cache no longer keeps the original cover file next to each thumbnail, and the tracks of an album share one picture.
- Files on this computer use a small audio buffer (8 MB). Cloud tracks keep the full 32 MB read-ahead, which protects them from a slow connection; only the part already played shrinks, from 32 to 8 MB.

Measured with a fictional library of 28,000 tracks on a Windows machine without a graphics card, playing a local file:

| | 4.1.1 | 4.2.0 |
| --- | --- | --- |
| After browsing the library | 795 MB | 568 MB |
| Hidden in the tray | 675 MB | 378 MB |
| Processor, hidden (one core) | 149% | about 1% |

Values on a real computer are different, and a cloud track adds its buffer. An automatic check now fails when these numbers grow again.

## Appearance

- Text and icons over the accent color are dark or white, whichever reads better. Over the default coral they are now dark (contrast 6:1, before 3:1).
- Links and selected icons adjust the accent until they are readable over the page.
- The player bar is darker, so its icons stay readable over light pages and covers.
- Album and artist covers are always square: before, wide columns cropped their sides.
- The progress bar and lyrics update 5 times per second instead of about 12.
- **Vinyl style**: the cover as a tilted sleeve with the record coming out of it, and the cover on its turning label. Paused, the sleeve straightens and moves next to the texts.
- **Background**: plain color, soft gradients with the colors of the cover, or the blurred cover, with adjustable intensity.
- **Player bar**: six styles (floating, full width, compact, card, accent and minimalist), shown as pictures in Settings.
- The top bar is translucent and blurred over the page. This and the other effects can be turned off in *Movement and transparency*.
- Icons and font sizes were reviewed. Titles, texts, details and menus have their own size.

## Library and Home

- Every list has its own order and view, and options that did nothing in a page are no longer shown.
- Favorite playlists on Home come in random order each time the app opens.
- Downloads has its own page in the library, with search, order and albums. Settings keeps only the summary and the limits.
- Pages that did not change open at once with what was already read, instead of loading again.
- Listening stats is now called **Statistics**, in the menu and on the page.

## Equalizer

- Preamp for each profile and output, with a warning when the sound may distort.
- New profiles for computer speakers, notebook speakers and low volume.
- The volume is lowered only by what the curve really needs, so profiles no longer sound quieter than necessary.
- The curve is drawn as you change the bands.

## Language

- Texts in Portuguese and English were reviewed across the whole interface.

## Updating

Install over the previous version. Settings, library and history stay as they are, and the database did not change. To go back, install 4.1.1 over it.

The packages are not code signed, so the system may ask for confirmation.

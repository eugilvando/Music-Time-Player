# Music Time 4.2.0

Less memory, almost no processor use in the background, and colors that are easier to read.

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

## Updating

Install over the previous version. Settings, library and history stay as they are, and the database did not change. To go back, install 4.1.1 over it.

The packages are not code signed, so the system may ask for confirmation.

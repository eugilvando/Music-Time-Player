# Music Time 5.1.1

Draft in progress: this list grows with each test version.

## Library maintenance

- One button, *Check the library*, looks for every problem at once and changes nothing. Each problem found has its own line, says what it does with the data and has one action.
- The list of songs not found no longer shows files already replaced by a conversion, nor songs of an archived source, and has no limit of 500.
- Repeated songs are counted in one way only. Moving their data and hiding the older file is now a single change: a failure in the middle leaves everything as it was.
- Each confirmation says what stays and what is hidden or moved.

## Fixed

- *Years* and *Decades* are prepared after the app opens, like the other pages, and a page never shows the cards of another one while it loads.
- *Replace the picture in the folder?* is as tall as its content.

## Shortcuts

- `Ctrl` + `1` to `9`, over the letters or on the numeric keypad, sets the volume from 10% to 90%, `Ctrl` + `+` sets 100%, and `Ctrl` + `0` mutes or brings the sound back. Closing the app muted keeps the volume from before.

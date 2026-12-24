# Music Time 5.1.0

Playlists can now be generated, made again, edited and joined, each one with a cover drawn by the app. Mixes and radios choose better songs. When a server stops answering, the app says so and waits for it, and the offline mode shows only what plays without a connection.

## Playlists

- **Create playlist** has three ways: empty, generated or automatic. *Import file* and *Join playlists* are there too.
- **Generate:** from artists, a genre, a decade, a song, your favorites or what you play the most. The list appears before it is saved, and each song can be pinned or changed for another.
- **Better choices:** mixes and radios start from the most played songs of each artist, among the ones you have. *What I play the most* and *Discover* are the other two choices. Other versions of the same song stay out.
- **Make again:** a playlist that was a mix or a radio can be generated again. You see what stays, what enters and what leaves before anything is replaced. Several can be made again together.
- **Edit:** sort, shuffle, clear duplicates, move and remove several songs, and add songs, albums, artists or whole playlists at once. Nothing changes until you save.
- **Join** two or more, one after the other or alternating, without duplicates.
- **Same name:** saving a playlist with a name that exists asks whether to replace it, to join them or to save another one.
- **Automatic playlists:** choose one of the five or write your own rules. With *Update by itself* off, it becomes an ordinary playlist with the songs of today.
- Replacing always asks first, and *Undo* brings the list back.
- **Recover a playlist:** one playlist can come back from a backup, over the one of today or as another one.

## Covers

- Each playlist made in the app gets a cover: *Disc*, *Covers*, *Name*, *Artist* or *Mosaic*, in eight colors. It is drawn again when the name or the songs change.
- **Generate cover**, in the menu of a playlist, does it for the ones you already have. It can also be saved as a picture of 1080 × 1080.
- A picture you chose is never changed by the app.
- With the folder of playlists, the cover is saved beside the file. When there is already a picture of yours there, the app asks first.

## Left out of mixes and radios

*Do not use in mixes and radios*, in the menu of a song, an album or an artist, takes them out of mixes, radios, *Made for you*, the automatic queue and suggestions. They stay in the library, in the playlists and in the search. The list is in Settings.

## Servers and offline mode

- When a server or a network folder stops answering, the app says it once and asks again from time to time, less and less often. Downloads wait and go on by themselves when it returns.
- *Sources and library* shows the state of each source, with *Check now*.
- Lists show which songs are not available now, and playing skips them.
- Without any connection the offline mode turns on, and turns off when the connection returns. The one you turned on by hand stays on.
- **In the offline mode the app shows only what plays without a connection:** Home, library, Discover, playlists, search, mixes and radios. Everything comes back when it is turned off.

## Your month in music

- In the first seven days of each month, Home shows the month that ended: hours, songs played, the artist, the song and a ray for each day. In the first days of January it is the year. It can be closed, moved or turned off.
- In *Statistics → Reports → Monthly*, a click on a month opens it.
- **Save image** now exists for each month too, upright or square. The picture of the year also has the number of songs played.

## History of other players

- What you played in other apps is read when Music Time opens and when Statistics opens, not every fifteen minutes. Only what is new is matched with the library.

## About

- **Notice of a new version:** once a week, or as often as you choose, or never. It only tells you; nothing is downloaded.
- **Your opinion:** a short survey, and *Copy information for a report*, without names of songs, folders or accounts.
- *What's new* appears once after an update.

## Fixed

- Discover broke in a wide window when there was no album to suggest.
- Fewer covers fall back to the reserve accent color: the app also looks at smaller areas with a strong color, and tries again when a cover arrives late.
- The search for a new version did not recognize the package for macOS.

## Faster

- With large libraries, the first opening of Home no longer freezes the window, and Artists freezes much less.
- Lists are worked out in a single background process that keeps the library, instead of copying it each time.

## Going back

The database (schema 18) and the backup format did not change. 5.0.1 can be installed over it. Covers drawn by the app stay as ordinary pictures there.

The packages are not code signed, so the system may ask for confirmation.

# Music Time 5.0.1

One track now joins the next with no silence between them, the volume can be the same in every song, and *Now playing* was reviewed screen by screen. The app also talks better to the system: drag music over the window, open a file with it, start with the computer.

## Sound

- **No pause:** without crossfade, a track joins the next one as on the record. It is the new default in the place of *Off*, in **Settings → Playback and audio → Passage between tracks**. With crossfade on, the tracks of an album in order are joined too.
- **Equal volume:** by track, for mixes and radios, or by album, which keeps the difference between the songs of a record. Files with ReplayGain or R128 data are read as they are; the others are measured while they play. The files never change. It starts off.
- The music starts before its cover is read.

## Album artist first

The artist of the album is now the one that stands for a song in the whole app. Without one, the artist of the track is shown.

- Who takes part appears in smaller letters: *with Ana and Bia*.
- In a compilation, each song shows who performs it.
- The page of an artist keeps only the artist's own albums in the discography. The others are in *Appears on*.
- Statistics add up to the artist of the album. What is sent to Last.fm and ListenBrainz, and the tags of the files, stay as they were.
- `&` and `/` no longer cut a name in two: AC/DC is one artist.

## Now playing

- Bigger covers, with artist, album and year in one line.
- **Vinyl:** paused, the record goes back into the sleeve, which stays where it is.
- **Minimalist:** only the cover and the name, in the middle.
- **Lyrics:** larger, starting beside the top of the cover. *Lyrics only* has a small cover with the name on top and centered lines. The options of the lyrics are beside *Customize*.
- **Full screen:** the three views have names (*Cover*, *Cover and lyrics*, *Lyrics*), and shuffle, repeat and favorite are with the other controls.
- **Mini player:** favorite, shuffle, volume and the two times.
- **Classic:** the cover is slightly turned.
- The name of the song, and the artist and the album, have their own sizes in **Settings → Interface and player → Now playing**.

## Player bar

- **Lyrics** and **Queue** are buttons with their names. When there is no room, the names leave before any control does.
- New icons for *Continuous play*, *Sleep timer* and *Now playing*; larger previous and next; an empty heart when the song is not a favorite.
- Where the file is appears beside the name of the song. The status of Last.fm became the status of the scrobblers: it opens Last.fm and ListenBrainz, with the last play sent and what is waiting. It appears only with an account connected.
- If you organized the bar, your order stays.
- Four new looks, ten in all: **Floating with line**, **Islands**, **Cover behind** and **Two lines**.
- The floating bars are as wide as what the page shows.

## Windows, Ubuntu and macOS

- **Drag music over the window:** songs play now or go to the queue. A folder becomes a source of the library, or only plays.
- **With Windows**, a new card in **Settings → System**: start with the computer, start in the tray and open music files with Music Time. All off until you turn them on. Ubuntu and macOS have what each one allows.
- **Show in folder**, in the menu of a song of this computer.
- **Previous, play and next** in the preview of the Windows taskbar.

## Back

The side button of the mouse, Backspace and Alt+← return to the page before, with the album, the artist or the playlist that was open in it. Over a dialog, the side button closes it.

## Your year in music

At the top of Statistics: the hours of the year with a ray for each month, the artist, the songs and the album of the year, what you heard for the first time, the song of each month, the best day, the longest streak and the genre.

- **Save image:** upright or square, five colors, with what you choose to show. It is a file on your computer; nothing is posted.
- **Create playlist:** the most played, the best song of each new artist or one for each month.
- Any year with history opens. It follows the source of Statistics: this computer, Last.fm or ListenBrainz.

## Undo

Clearing the queue, deleting a playlist, removing songs from one and hiding songs from the library show *Undo* for eight seconds. Ctrl+Z does the same.

## Search, albums and artists

- Search shows songs in the same table as *Songs*, with album, year and genre, and plays or saves all of them.
- The highlights over Albums, Artists and Songs are shorter: the list starts higher.
- The order and the view stay on the line of the title when they open.
- Short cards of artists end in a circle.

## Library, Discover and Downloads

- *Organize library* changes the order of the cards too.
- *Your recent listening* is on a card, and the right button opens the menu of a song.
- In Discover, *Almost there*, *Finish the discography* and *Close to what you have been playing* can add only what is left to the queue, to a playlist or to the downloads.
- In Downloads, a selection opens to show its tracks.

## Settings

- The player bar is one card, and so are the menu and the home page.
- *Customize*, in Now playing, has a shortcut to all its settings.
- The sizes of the texts are folded until you open them.
- What the library shows, and the offline mode, are in **Sources and library**, and the cleanup of covers is with the others.

## Faster

- Artists, Albums and Statistics keep what they worked out between visits.
- Discover gets its page of the day ready before the first visit.
- Closing the app during an automatic backup no longer leaves an error.

## Going back

The database (schema 18) and the backup format did not change. 5.0.0 can be installed over it.

The packages are not code signed, so the system may ask for confirmation.

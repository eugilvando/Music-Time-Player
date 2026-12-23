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

The bar was redrawn. In the place of twenty-one loose buttons it has five blocks: **Song**, **Controls**, **Progress**, **Sound** and **Panels**.

- Drag a block to move it. Inside a block you only choose what stays; the order is fixed.
- What you take out, and what does not fit in a small window, is in the button **More**, at the end of the bar. The right button of the mouse opens the same menu from anywhere in it.
- **Organize the bar** is in that menu and in **Settings → Interface and player**, where each look shows the bar as it is with your blocks.
- Ten looks: **Floating**, **Floating with line**, **Islands**, **Cover behind**, **Full width**, **Two lines**, **Compact**, **Card**, **Highlighted** and **Minimalist**. In *Floating with line* the progress is the lower edge of the bar, and in *Minimalist* the upper one. In *Compact* it is the ring of the play button; in *Highlighted* the bar itself fills up, and a click on it goes to that part of the song.
- In the light theme the bars are light too.
- The bar starts with the essential. The track menu, *Continuous play*, the sleep timer, the mini player and the status of the scrobblers start in **More**.
- If you had organized the bar, the order of the blocks and what you had hidden come from there.
- The bar no longer breaks into two rows, and separators, spacing between icons and the ready-made sets are gone.
- The status of Last.fm became the status of the scrobblers: it opens Last.fm and ListenBrainz, with the last play sent and what is waiting. It appears only with an account connected.
- The floating bars are as wide as what the page shows.

## Windows, Ubuntu and macOS

- **Drag music over the window:** songs play now or go to the queue. A folder becomes a source of the library, or only plays.
- **With Windows**, a new card in **Settings → System**: start with the computer, start in the tray and open music files with Music Time. All off until you turn them on. Ubuntu and macOS have what each one allows.
- **Playlists too:** an M3U8 or M3U file opened with Music Time plays at once, with the songs of the library and the ones that are only on the computer. A notice says how many were not found and saves it in *Playlists* if you want. Dragged over the window, it plays or is saved.
- **An icon for each format** in Windows, when Music Time is the default app: MP3, FLAC, M4A, OGG, OPUS, WAV and playlists. Whoever had already chosen it chooses once more, in **Settings → System**, to have them.
- Several files opened together make one queue.
- **Show in folder**, in the menu of a song of this computer.
- **Previous, play and next** in the preview of the Windows taskbar.

## Back

The side button of the mouse, Backspace and Alt+← return to the page before, with the album, the artist or the playlist that was open in it. Over a dialog, the side button closes it.

## Your year in music

At the top of Statistics: the hours of the year with a ray for each month, the artist, the songs and the album of the year, what you heard for the first time, the song of each month, the best day, the longest streak and the genre.

- **Save image:** upright or square, five colors, with what you choose to show. It is a file on your computer; nothing is posted.
- **Create playlist:** the most played, the best song of each new artist or one for each month.
- Any year with history opens. It follows the source of Statistics: everything together, this computer, Last.fm or ListenBrainz.

## One history

What other players registered in ListenBrainz or Last.fm (Symfonium, for example) joins what played in Music Time.

- Play counts, heard and still to hear, automatic playlists, the ranking of artists, *Recently played*, History, Home, Discover and Statistics use the same numbers.
- What played here and was also sent counts once.
- The whole history of ListenBrainz is read in the background, the newest first, and goes on from where it stopped. After that only new plays are asked for. A free Last.fm account cannot be read; Pro can.
- Statistics start in **All**; each source is still there on its own. Songs outside the library count there.
- History shows which plays came from another player.
- To turn it off: **Settings → Integrations → Recommendations and history**.

## Home and Discover

- *Discover artists* and *Recently added artists* show the artists of the albums, or all of them, with the same choice as *Favorite artists*.
- *Made for you* changes its order each time the app opens and when the mixes are made again. *Choose templates* only turns each one on and off.
- In Discover, the words of the drawn album come first and the buttons stay in one place. *A decade* plays sixty minutes.
- Covers seen a moment ago no longer blink when the page comes back to them.

## Previous queues

- Opening another list in the middle of a queue shows *Resume* for eight seconds. Ctrl+Z does the same. The queue comes back at the same song and the same point.
- *Previous queues*, in the options of the queue, keeps the last twenty that did not get to the end, also after closing the app. Each one can be resumed or removed.
- *Continue listening* is a new section of Home with these queues, side by side. It can be moved or hidden in *Customize*.
- The right click on a queue resumes it, plays it from the start, merges what was left with the current queue, saves it as a playlist or removes it.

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

## Icons

- With Solar and Phosphor, the arrow beside *Library* and any other icon in a bigger place keep their size.

## Faster

- Artists, Albums and Statistics keep what they worked out between visits.
- Discover gets its page of the day ready before the first visit.
- Closing the app during an automatic backup no longer leaves an error.

## Going back

The database (schema 18) and the backup format did not change. 5.0.0 can be installed over it.

The packages are not code signed, so the system may ask for confirmation.

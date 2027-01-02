# Music Time: release notes

Everything that changed in Music Time, from the first public version to the latest. The newest is at the top.

The packages are in [Releases](https://github.com/eugilvando/Music-Time-Player/releases). How to install, update or go back is in the notes of each version, in [docs/releases](docs/releases).

<!-- versions -->
- **5:** [5.2.5](#525) · [5.2.4](#524) · [5.2.3](#523) · [5.2.2](#522) · [5.2.1](#521) · [5.2.0](#520) · [5.1.0](#510) · [5.0.1](#501) · [5.0.0](#500)
- **4:** [4.2.0](#420) · [4.1.1](#411) · [4.1.0](#410) · [4.0.0](#400)
- **3:** [3.5.0](#350) · [3.3.0](#330) · [3.2.0](#320) · [3.1.0](#310) · [3.0.11](#3011) · [3.0.10](#3010) · [3.0.9](#309) · [3.0.8](#308) · [3.0.7](#307) · [3.0.6](#306) · [3.0.5](#305) · [3.0.4](#304) · [3.0.3](#303) · [3.0.2](#302) · [3.0.1](#301) · [3.0.0](#300)
- **2:** [2.10.0](#2100) · [2.9.0](#290) · [2.8.0](#280) · [2.7.1](#271) · [2.7.0](#270) · [2.6.1](#261) · [2.6.0](#260) · [2.5.5](#255) · [2.5.4](#254) · [2.5.3](#253) · [2.5.2](#252) · [2.5.1](#251) · [2.5.0](#250) · [2.4.1](#241) · [2.4.0](#240) · [2.3.0](#230) · [2.2.1](#221) · [2.2.0](#220) · [2.0.0](#200)
- **1:** [1.2.1](#121)
<!-- /versions -->

## 5.2.5

*2 January 2027*

### New

- **Moods in *Made for you*.** On *Home* and in *Discover*, there is a mix for each mood with enough songs in your library: calm, happy, energetic, intense, focus, party, romantic and melancholic. Each one plays about an hour, drawn among all the songs with that mood. Like the other mixes, they stay while the app is open and others come when it opens again, each day or when you make the mixes again. They have their own filter and can be turned off in the models, and they work offline.
- **Swap a song in a playlist.** While editing a playlist, each song has a button that shows its other versions in your library (from another album, studio, live, acoustic, remix) or looks for another song. The new one goes in the same position, and nothing changes until you save. With several songs chosen, *Swap version* suggests the studio one for the ones that are not, and lets you choose another version or find another song for each of them.
- **Export what you heard to ListenBrainz.** In *Statistics*, *Export* saves a file in the format that ListenBrainz imports, with only what your account is missing or with everything that played here. Music Time sends nothing: you choose the file on their site. The spreadsheet (CSV) is still there.
- **Sync all sources with one button.** In Settings, *Sources and library*, *Sync all sources* goes through every connected source, one after the other, shows which one it is reading and says how many new songs came. A source that does not answer does not stop the others, and it goes on while you use the app. *Automatic sync* is next to it and can now also be every 2, 3 or 6 months, or once a year.

### Fixed

- **A backup of Windows restores on Linux and macOS.** When the system did not accept to keep the passwords of the accounts, everything that had been restored was undone. Now songs, playlists and plays stay, and the app says which accounts to connect again. On macOS the app can keep those passwords.
- Songs in folders of another system are not added as if they were on this computer. When you add the folder here and restore the backup again, they take their places in the playlists.
- **Years imported later into ListenBrainz** show up in *All* in *Statistics*. Before, each period was read only once, and plays that arrived later with old dates stayed out. In Settings, Integrations, *Read everything again* reads the whole account.

### Faster

- **The pages of the library are kept from one opening of the app to the next**: artists, albums, genres, years, decades, *Favorites* and the moods. They are worked out again only when the library changes, and *Favorites* also when a heart changes here or in a connected service. Lists ordered by what you heard, or only with what is downloaded, still follow each play and each download.
- *Favorites* and the moods take less time also when they have to be worked out, and the page you open goes ahead of what is being prepared.
- **The page of an artist** read the whole library again each time it opened, and each time a song started or stopped with it on the screen. In large libraries the screen froze for a moment every time. Now it does not.
- *Home* shows its sections without waiting for the mixes when the app has just opened, and the mixes take less time.
- *Playlists* opens with its list and covers ready the first time.

## 5.2.4

*29 December 2026*

### Fewer pauses

- *Library* opens at once every time. Before, each visit counted again the artists, albums, genres and years of the whole library. Now they are counted once, before you open it, and again only when the library changes.
- *Discover*, mixes and radios, songs added by *Continuous play* and *Smart Flow*, the review of the year and the check of the library no longer copy the whole library at once, which held the screen for a moment in large ones.

### Support Music Time

- The *Support Music Time* card, in Settings, About, opens a PayPal page, in reais or in dollars depending on the language of the app. It is optional and unlocks nothing: everything stays the same for everyone.

### Reports

- *Copy information for a report* says how long the app was busy before a stop, and what it was doing by itself at that moment.

## 5.2.3

*26 December 2026*

### Pages that do not stop

- Going back to *Home* no longer makes it again. The library only changes when you synchronize, so what is on the screen stays, and the songs just played enter *Recently played* and the other lists by themselves, without the page stopping.
- *Made for you* and the suggestions stay the same while the app is open. New ones come when you open the app again or click *Regenerate mixes*. Before, a new day, a song whose information was read again, or choosing other sections changed them.
- Choosing the sections of *Home* keeps the others on the screen while the new ones arrive.
- *Settings* opens without a pause: it was loading every font of the list, and not only the one in use.

### Playlists by mood

- *Mood*, in *Generate playlist*, looks at your library. Before, it asked the services for songs of the whole world and kept the few you had. Now a song enters for being tagged with the mood, for its artist or for its genre, and each one says why.
- It also works without a connection, with the genres of your songs and with what was already known.
- Eight moods instead of nineteen: *Calm*, *Happy*, *Energetic*, *Intense*, *Focus*, *Party*, *Romantic* and *Melancholic*. Playlists made with one of the others can still be made again.
- When few songs match, the window says how many, and *Complete with similar* adds songs of similar artists if you want.

### Keyboard

- The arrows go around cards and lists, with a ring where you are. `Enter` opens, and `Shift` + `F10` or the menu key opens the menu of the item.
- `Page Up`, `Page Down`, `Home` and `End` move the page. `Alt` + `1` to `6` opens *Home*, *Now playing*, *Discover*, *Library*, *Playlists* and *Statistics*. `F6` goes between the page, the player and the menu.
- What you choose never stays under the top bar or under the player. The keys that already existed are the same, and `F1` lists all of them.

### Reports

- *Copy information for a report*, in Settings, About, says how much of a stop was putting the page together and how much was drawing it.

## 5.2.2

*26 December 2026*

### Fixed

- The screen could refuse the scroll for some seconds on the way from one page to another, while the music went on. The page just opened waited behind pages that were being prepared and nobody had asked for. Now it goes first, and what is ready is not thrown away.
- With many favorite albums and artists, some pages stopped for seconds: the favorites were looked through again for every artist.
- The mouse goes on working when something over the page was left without a size: clicks and scroll were lost in the whole window until it went away.
- Rows of cards, in *Home* and in other pages, begin at their start. The page scrolled down made them begin a little to the side, and moving one could take the page to another place on the next visit.

### Library

- The name of the page, its buttons and its filters scroll with the page in *Artists*, *Albums*, *Genres*, *Years*, *Playlists* and *Favorites*. *Songs* stays as it was: only the list moves.
- Going back from an album or an artist returns to the same place of the list.
- *Artists*, *Albums*, *Genres* and *Years* are prepared before you open them, whatever the page you are in, and loving a song no longer throws them away.

### Statistics

- The period is chosen in a panel under its button, over the page: ready periods, two months side by side, months and years at one click, or typed dates.
- New periods: *This month*, *Last month*, *This year* and *Last year*.
- The button says the dates that were chosen, such as *March 2026*.

### Generate playlist

- *Create playlist*, in Statistics, opens the same window as in Playlists, with the period of the page. Every song says why it is there, and can be kept or changed for another.
- *Generate playlist* also starts from a *Period* or from a *Mood*, and can take only what plays offline.
- A name that already exists is asked about before saving, also in the playlist of the year.

### Playlist folder

- Deleting a playlist also deletes its cover from the folder, whoever put it there, and not only the file. The option comes selected and can be turned off before deleting. *Undo* brings both back.

### Reports

- *Copy information for a report*, in Settings, About, also says when the screen stopped answering, for how long and between which pages, only while the app is open. It is sent only by you, as before.

## 5.2.1

*26 December 2026*

### Updates from the app

- When there is a new version, the app downloads it, checks that it is the published file and installs it, when you ask: *Restart and update*, or *When I close the app*. The music goes on during the download, and the queue comes back afterwards. On Ubuntu and macOS the app downloads it and you finish the installation.
- The check can be at every opening, about a minute later. *Download by itself* is off at first. Both are in Settings, About.
- This version still has to be installed by hand.

### Radio

- The radio of an artist, a song or an album plays the most popular songs of that artist and of the similar ones that are in your library, in turn. Before, only *Generate playlist* did it, and the other radios drew the songs.
- The similar artists come first from ListenBrainz and Last.fm, when they are on, and the ones of the library with the same genres complete them.

### Faster

- *Songs* shows the first songs before counting the library and finding where each letter starts.
- *Statistics* shows the numbers as soon as they are ready, before keeping them.
- *Home* scrolls without stopping in big libraries, and does less when a song plays, pauses or changes.
- *Home* stays in its place while its selections are updated: the message at the top moved the page down and up.

### Fixed

- Opening *Statistics* while the first report was being prepared showed the saved one, and the new one only on the next visit.

### Waiting

- Every page waits in the same way: nothing for a moment, then its shape and a thin line over the window. A search keeps the previous results until the new ones arrive.

### Library maintenance

- What was checked and has nothing wrong has a green *All right* tag.

### Notes of the versions

- *Notes of every version*, in Settings, About, opens the notes of all versions in one page.

## 5.2.0

*25 December 2026*

### Folders

- *Library → Folders* shows each source with its folders as they are in it, with the folders inside them. Any folder plays, shuffles or becomes a playlist, together with what is below it, and a folder can be found by name. It works without a connection.
- A folder can be hidden from the library with the right button, and shown again the same way. It stays in *Folders*, marked as hidden, a filter shows only the hidden ones, and what a sync brings into it is hidden too.
- `.aac` files play from folders of the computer, OneDrive and Google Drive, by dragging and as a file opened with Music Time, with their own icon in Windows. They rarely have tags: the name of the file and of the folder is used. Files already in a folder appear on the next sync; on OneDrive, use *Check every folder* in the maintenance page.

### Look

- *Make it pop*: turned off, the app uses only shades of the accent color. In Settings, Appearance.
- The welcome is now in five steps with a preview, and can be done again in Settings, System.
- New accent color, *Indigo*.
- Six new models and eight new colors for playlist covers. The colors are also in the pictures of the year and of the month.
- Listening time is in minutes everywhere.
- *Years* and the discography of an artist start with the newest one, and the favorite songs take three columns in a wide window.

### Organize

- *Organize library* also hides and orders *Folders*, *Your recent listening* and *Your library in numbers*.
- *Organize menu* also has *Folders* and *Downloads*. Turning a page off there takes it only out of the menu.
- The tabs of the library, in the row below the top bar, are always there and have their own order, also in *Organize library*.
- Automatic sync can be once a week, every 15 days or once a month.

### Favorites and ListenBrainz

- *Keep favorites the same on ListenBrainz* takes the place of sending only the new ones. It is off at first. It joins both sides after showing what goes and comes, compares once a day when nothing plays, and from then on adding or removing a favorite applies to both. More than 20 leaving at once always asks first.

### Library maintenance

- One button, *Check the library*, looks for every problem at once and changes nothing. Each check has its own line, says what it does with the data and has one action.
- Songs not found: the data of the ones that will not return can be removed from the database, by song, by album or all, after a copy of it.
- Repeated songs are chosen one by one, and *Keep both* takes them out of the list for good, such as the ones of an anniversary album.
- *See hidden songs* lists every song hidden from the library, by album, to bring back the ones you choose.
- *Read the files again* reads the tags of every song, or only of the ones missing something. What is in the file wins over what was written in the app.
- The list of songs not found no longer shows files already replaced by a conversion, nor songs of an archived source, and has no limit of 500.
- Moving the data of repeated songs and hiding the older file is now a single change: a failure in the middle leaves everything as it was.

### Faster

- Changing a song reads that song only, and no longer the whole library. With 28,000 songs, hiding one went from 1.4 s to the same instant, and hiding 500 from 1.5 s to 0.03 s.
- *Artists* holds the interface for 0.1 s the first time, and not for 0.75 s.
- *Years* and *Decades* are prepared after the app opens, like the other pages, and a page never shows the cards of another one while it loads.

### Fixed

- A song with a cover of more than 8 MB inside the file on OneDrive or a server lost all of its tags. Now only that cover is left out: the song shows the one of its folder.
- When a file changes, its tags take the place of what had been written in the app.
- *Replace the picture in the folder?* is as tall as its content.
- The icons of the menu of a song are readable over any card.

### Shortcuts

- `Ctrl` + `1` to `9`, over the letters or on the numeric keypad, sets the volume from 10% to 90%, `Ctrl` + `+` sets 100%, and `Ctrl` + `0` mutes or brings the sound back. Closing the app muted keeps the volume from before.

## 5.1.0

*24 December 2026*

Playlists can now be generated, made again, edited and joined, each one with a cover drawn by the app. Mixes and radios choose better songs. When a server stops answering, the app says so and waits for it, and the offline mode shows only what plays without a connection.

### Playlists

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

### Covers

- Each playlist made in the app gets a cover: *Disc*, *Covers*, *Name*, *Artist* or *Mosaic*, in eight colors. It is drawn again when the name or the songs change.
- **Generate cover**, in the menu of a playlist, does it for the ones you already have. It can also be saved as a picture of 1080 × 1080.
- A picture you chose is never changed by the app.
- With the folder of playlists, the cover is saved beside the file. When there is already a picture of yours there, the app asks first.

### Left out of mixes and radios

*Do not use in mixes and radios*, in the menu of a song, an album or an artist, takes them out of mixes, radios, *Made for you*, the automatic queue and suggestions. They stay in the library, in the playlists and in the search. The list is in Settings.

### Servers and offline mode

- When a server or a network folder stops answering, the app says it once and asks again from time to time, less and less often. Downloads wait and go on by themselves when it returns.
- *Sources and library* shows the state of each source, with *Check now*.
- Lists show which songs are not available now, and playing skips them.
- Without any connection the offline mode turns on, and turns off when the connection returns. The one you turned on by hand stays on.
- **In the offline mode the app shows only what plays without a connection:** Home, library, Discover, playlists, search, mixes and radios. Everything comes back when it is turned off.

### Your month in music

- In the first seven days of each month, Home shows the month that ended: hours, songs played, the artist, the song and a ray for each day. In the first days of January it is the year. It can be closed, moved or turned off.
- In *Statistics → Reports → Monthly*, a click on a month opens it.
- **Save image** now exists for each month too, upright or square. The picture of the year also has the number of songs played.

### History of other players

- What you played in other apps is read when Music Time opens and when Statistics opens, not every fifteen minutes. Only what is new is matched with the library.

### About

- **Notice of a new version:** once a week, or as often as you choose, or never. It only tells you; nothing is downloaded.
- **Your opinion:** a short survey, and *Copy information for a report*, without names of songs, folders or accounts.
- *What's new* appears once after an update.

### Fixed

- Discover broke in a wide window when there was no album to suggest.
- Fewer covers fall back to the reserve accent color: the app also looks at smaller areas with a strong color, and tries again when a cover arrives late.
- The search for a new version did not recognize the package for macOS.

### Faster

- With large libraries, the first opening of Home no longer freezes the window, and Artists freezes much less.
- Lists are worked out in a single background process that keeps the library, instead of copying it each time.

## 5.0.1

*23 December 2026*

One track now joins the next with no silence between them, the volume can be the same in every song, and *Now playing* was reviewed screen by screen. The app also talks better to the system: drag music over the window, open a file with it, start with the computer.

### Sound

- **No pause:** without crossfade, a track joins the next one as on the record. It is the new default in the place of *Off*, in **Settings → Playback and audio → Passage between tracks**. With crossfade on, the tracks of an album in order are joined too.
- **Equal volume:** by track, for mixes and radios, or by album, which keeps the difference between the songs of a record. Files with ReplayGain or R128 data are read as they are; the others are measured while they play. The files never change. It starts off.
- The music starts before its cover is read.

### Album artist first

The artist of the album is now the one that stands for a song in the whole app. Without one, the artist of the track is shown.

- Who takes part appears in smaller letters: *with Ana and Bia*.
- In a compilation, each song shows who performs it.
- The page of an artist keeps only the artist's own albums in the discography. The others are in *Appears on*.
- Statistics add up to the artist of the album. What is sent to Last.fm and ListenBrainz, and the tags of the files, stay as they were.
- `&` and `/` no longer cut a name in two: AC/DC is one artist.

### Now playing

- Bigger covers, with artist, album and year in one line.
- **Vinyl:** paused, the record goes back into the sleeve, which stays where it is.
- **Minimalist:** only the cover and the name, in the middle.
- **Lyrics:** larger, starting beside the top of the cover. *Lyrics only* has a small cover with the name on top and centered lines. The options of the lyrics are beside *Customize*.
- **Full screen:** the three views have names (*Cover*, *Cover and lyrics*, *Lyrics*), and shuffle, repeat and favorite are with the other controls.
- **Mini player:** favorite, shuffle, volume and the two times.
- **Classic:** the cover is slightly turned.
- The name of the song, and the artist and the album, have their own sizes in **Settings → Interface and player → Now playing**.

### Player bar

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

### Windows, Ubuntu and macOS

- **Drag music over the window:** songs play now or go to the queue. A folder becomes a source of the library, or only plays.
- **With Windows**, a new card in **Settings → System**: start with the computer, start in the tray and open music files with Music Time. All off until you turn them on. Ubuntu and macOS have what each one allows.
- **Playlists too:** an M3U8 or M3U file opened with Music Time plays at once, with the songs of the library and the ones that are only on the computer. A notice says how many were not found and saves it in *Playlists* if you want. Dragged over the window, it plays or is saved.
- **An icon for each format** in Windows, when Music Time is the default app: MP3, FLAC, M4A, OGG, OPUS, WAV and playlists. Whoever had already chosen it chooses once more, in **Settings → System**, to have them.
- Several files opened together make one queue.
- **Show in folder**, in the menu of a song of this computer.
- **Previous, play and next** in the preview of the Windows taskbar.

### Back

The side button of the mouse, Backspace and Alt+← return to the page before, with the album, the artist or the playlist that was open in it. Over a dialog, the side button closes it.

### Your year in music

At the top of Statistics: the hours of the year with a ray for each month, the artist, the songs and the album of the year, what you heard for the first time, the song of each month, the best day, the longest streak and the genre.

- **Save image:** upright or square, five colors, with what you choose to show. It is a file on your computer; nothing is posted.
- **Create playlist:** the most played, the best song of each new artist or one for each month.
- Any year with history opens. It follows the source of Statistics: everything together, this computer, Last.fm or ListenBrainz.

### One history

What other players registered in ListenBrainz or Last.fm (Symfonium, for example) joins what played in Music Time.

- Play counts, heard and still to hear, automatic playlists, the ranking of artists, *Recently played*, History, Home, Discover and Statistics use the same numbers.
- What played here and was also sent counts once.
- The whole history of ListenBrainz is read in the background, the newest first, and goes on from where it stopped. After that only new plays are asked for. A free Last.fm account cannot be read; Pro can.
- Statistics start in **All**; each source is still there on its own. Songs outside the library count there.
- History shows which plays came from another player.
- To turn it off: **Settings → Integrations → Recommendations and history**.

### Home and Discover

- *Discover artists* and *Recently added artists* show the artists of the albums, or all of them, with the same choice as *Favorite artists*.
- *Made for you* changes its order each time the app opens and when the mixes are made again. *Choose templates* only turns each one on and off.
- In Discover, the words of the drawn album come first and the buttons stay in one place. *A decade* plays sixty minutes.
- Covers seen a moment ago no longer blink when the page comes back to them.

### Previous queues

- Opening another list in the middle of a queue shows *Resume* for eight seconds. Ctrl+Z does the same. The queue comes back at the same song and the same point.
- *Previous queues*, in the options of the queue, keeps the last twenty that did not get to the end, also after closing the app. Each one can be resumed or removed.
- *Continue listening* is a new section of Home with these queues, side by side. It can be moved or hidden in *Customize*.
- The right click on a queue resumes it, plays it from the start, merges what was left with the current queue, saves it as a playlist or removes it.

### Undo

Clearing the queue, deleting a playlist, removing songs from one and hiding songs from the library show *Undo* for eight seconds. Ctrl+Z does the same.

### Search, albums and artists

- Search shows songs in the same table as *Songs*, with album, year and genre, and plays or saves all of them.
- The highlights over Albums, Artists and Songs are shorter: the list starts higher.
- The order and the view stay on the line of the title when they open.
- Short cards of artists end in a circle.

### Library, Discover and Downloads

- *Organize library* changes the order of the cards too.
- *Your recent listening* is on a card, and the right button opens the menu of a song.
- In Discover, *Almost there*, *Finish the discography* and *Close to what you have been playing* can add only what is left to the queue, to a playlist or to the downloads.
- In Downloads, a selection opens to show its tracks.

### Settings

- The player bar is one card, and so are the menu and the home page.
- *Customize*, in Now playing, has a shortcut to all its settings.
- The sizes of the texts are folded until you open them.
- What the library shows, and the offline mode, are in **Sources and library**, and the cleanup of covers is with the others.

### Icons

- With Solar and Phosphor, the arrow beside *Library* and any other icon in a bigger place keep their size.

### Faster

- Artists, Albums and Statistics keep what they worked out between visits.
- Discover gets its page of the day ready before the first visit.
- Closing the app during an automatic backup no longer leaves an error.

## 5.0.0

*22 December 2026*

A new look for the whole app: big colored cards, large numbers and covers as part of the drawing, the same on every page. It also brings playlists that stay equal in the app and in a folder of yours, and backups that are made without you having to remember.

There was no 4.3.0: what was prepared for it is here. The app also has a website, in [English](https://eugilvando.github.io/Music-Time-Player/en/) and [Portuguese](https://eugilvando.github.io/Music-Time-Player/).

### First time you open it

A welcome page asks how the app looks: language, theme, accent color, page background, text size and navigation. It appears once, also for who comes from an earlier version, with what you already used marked. Your library, playlists, history, downloads and accounts are not touched. Everything can be changed later in **Settings**.

### The new look

- **Library:** genres, years, artists, albums, songs and favorites have cards of their own colors, by size of what is inside. Opening one shows a colored opening with its numbers, how much of it you heard and its buttons.
- **Artists:** the discography comes in a grid, with a mark for what is left to hear.
- **Home and Statistics:** the sections use the same cards, rankings and charts.
- **History:** day by day, with the time of each song, the hours when you listen most and a search. A period can become a playlist.
- **Playlists and Downloads:** cards and tables in the same language, with the space in use.
- **Now playing:** the window takes the color of the cover, with the lyrics on the same page. The **full screen** and the **mini player** follow it.
- **Search:** opens over the whole page, with the best result first, songs, albums, artists and playlists. The page you were on stays as it was underneath.
- **Settings:** a color for each category, short choices side by side and what each category holds.
- **Windows, menus and messages:** the menu of a song has icons and starts with what is used the most. Messages say with their color whether it worked.
- **Buttons of the window:** larger and against the corner, with close on the edge.

### Menu, windows and reports

- **Side menu:** a floating card with the same groups as the top menu, that folds to icons only. Turn on *Sidebar* in **Settings → Interface and player → Navigation and home** to use it in place of the top menu.
- **Editing:** a song or a whole album, with the cover beside the fields; in an album, only the fields you mark change. Joining artists, the details of a song and *Add to playlist* have windows of their own too.
- **Smart playlists:** the rules read as sentences, with the number of songs found while you change them.
- **Reports**, in Statistics: plays by week, month or year, and what changed since the period before.
- **Queue and lyrics:** each style of the player bar meets these panels in its own way. The floating styles stay beside the panel, which goes down to the edge of the window. *Full width* and *Minimalist* keep the whole width, and the panel ends above them. Drag the edge of a panel to change its width.
- **Long titles** use the free width and get smaller before they are cut.

### Playlist folder

Choose a folder in **Playlists → folder button** or in **Settings → Sources and library → Playlist folder**. Before anything changes, the app shows how many playlists it found and what it will do.

- **Both ways:** a playlist created or edited in the app is saved as an M3U8 file in the folder. A file that is new, edited or renamed there updates the app.
- **OneDrive and Symfonium:** with the folder inside OneDrive, the OneDrive app of the computer sends and receives the files. The songs are written with the path that Symfonium uses. Music Time does not need permission to write to your account.
- **After converting files:** a playlist that still points to the MP3 finds the Opus in the same place, and its file is updated.
- **Covers:** a picture with the same name as the playlist, beside its file (`Trip.m3u8` and `Trip.jpg`), becomes its cover. PNG, JPEG and WebP work. A cover chosen in the app is saved there when the playlist has none.
- **Deleting several:** the checklist button in Playlists deletes many at once, with search and Select all.
- **Creating:** new playlists go to the folder by themselves. Turn that off to choose one by one, in the playlist's menu.

### Nothing is lost by itself

- Changed on both sides, the version of the folder is used and the one of the app is kept as a copy.
- A file that left the folder does not delete the playlist in the app.
- Deleting a playlist in the app keeps its file, unless you mark the option to delete it too.
- Songs that are not in the library stay in the file.

### Backup

In **Settings → System → Backup and data**.

- **Automatic:** once a week by default, or every day, with the app open and nothing playing. The last 5 are kept. Choose a folder in OneDrive to be protected if the computer fails; until then they stay in the folder of the app.
- **Copy before restoring:** how everything was is saved before a restoration or before erasing all data, and appears in the list.
- **Checked:** every backup is read back before it takes the place of the previous one.
- **More complete:** plays read from ListenBrainz and Last.fm, the switches of the integrations and the pictures you chose for artists (with the covers) are included.
- **Restoring shows what is inside:** date, version and number of items of each part, and at the end what was added.
- **No repeated playlists:** an equal playlist is not added again. A different one with the same name enters with another name.
- **After converting files:** a backup from before the conversion finds the new files by artist, album, number and title. The edits come back and the current file stays.
- One setting that the app does not understand no longer makes the whole backup fail.

A backup made in 5.0.0 can be opened by 4.2.0, without the new parts.

### Player bar

- The transparent player bar now lets the page show through in the light theme too, with stronger colors under it. With the option off, it is solid.
- The Minimalist style has the playback controls in the middle.

### Faster covers, less memory

- Covers have their own connection to the database: they appear at once even while the library is being synchronized, saved or prepared. Before, they waited for everything in front of them.
- Many playlists of the folder are read together. The library used to be prepared again for each file.
- The *Cover colors* background is drawn once per cover as a small picture. It used to be worked out for the whole window on every frame, and took hundreds of megabytes in a large one.
- The intensity of the blurred cover changes on screen at once. Before, it only showed with the next cover.
- With the window hidden, the app also gives back the full-window layers of blur and background, which grow with the size of the window, and repeats the cleanup from time to time.

### Cloud with your own ID

Music Time has no application ID of its own at Microsoft or Google, so OneDrive and Google Drive only work with one that you create, for free.

- **Add source** now shows folders of the computer and servers. OneDrive and Google Drive appear after you turn on **Settings → Sources and library → Advanced → Cloud with your own ID**, with a link to the guide.
- **If you already use them, nothing changes:** it is on by itself, with your ID, accounts and folders as they were. The same happens when you restore a backup that has them.
- Turning it off only takes the two out of the menu. Your sources stay in the list, synchronize and can be reconnected.
- **Google Drive:** to reconnect or add another account, the ID and the secret already saved are used. The secret is never shown. An account that was disconnected before this version asks for the secret once more.

### Home

- **Customize Home** was drawn again: one line for each section, with its style and quantity inside.
- *Favorite songs* shows up to three columns in one card.
- The names in *Quick picks* are no longer cut by the play button.
- *Quick picks* is now a section like the others in **Customize Home**: move it, hide it, choose how many albums and the style, with cards in a grid or in a carousel.

### Discover

- **Made for you:** the mixes and radios of the day in a grid of two rows, with cards of different sizes and the same filter as Home.
- **Your selections:** your playlists and the automatic ones came here from Library, in one place with a switch.
- **Almost there:** albums with one to four songs left to hear, with a button that plays only those.
- **Finish the discography:** a pile of up to ten artists. Go through them without drawing the page again.
- **This week, in other years:** the album you played the most in this same week of earlier years.
- *Close to what you have been playing* shows up to sixteen artists, in a carousel.
- The filter of *Made for you*, here and on Home, has icons.
- The map of your collection is now the last part of the page, and long genre names are not cut in the middle of a word.

### Selecting several

- **Ctrl+A** selects everything on the page in Songs, Albums, Artists, Genres, Years, Favorites, Playlists and inside a playlist. **Ctrl+click** selects one by one and **Esc** clears it.
- A bar over the page plays, queues, favorites or unfavorites everything selected. It also deletes playlists and removes songs from a playlist.

### Every page

- The tabs inside pages are separate pills, with the chosen one filled.
- In Downloads, search and order are folded behind a button beside the tabs. In Statistics, the source is chosen in the line of the tabs.
- More room between the top bar and the start of the page.
- *Your recent listening*, in Library, is a glimpse of the history with large covers.
- The last songs of a playlist no longer stay behind the player bar.
- The heart of favorites has the same look and place in every cover, in line with the buttons, and no button covers it. On Home, play and the menu of albums use the same corners as in the other pages.
- In the page of an artist, the buttons of the albums show with the pointer over the cover, and a long name gets smaller instead of breaking in the middle.
- Under the pointer, the round pictures of artists are not cut on the sides anymore.

## 4.2.0

*22 December 2026*

A page to explore the part of the library you never played, a new Vinyl style, an equalizer with preamp, less memory and almost no processor use in the background.

### Discover

A new page in the menu, next to the library, made of big cards:

- **Album of the day**: a whole album never played, with another draw one tap away, beside how much of the library you already heard.
- **Leave it to chance**: a decade, a blind album whose cover only shows once it plays, and an hour of songs never played.
- **Map of your collection**: genres by decade. Bigger discs have more songs and the ring shows how much you heard; tap one to play the rest.
- **Close to what you have been playing**, **Loved and forgotten** and **Finish the discography**.

Heard means played here or reported by ListenBrainz or Last.fm from another player, matched with your files. The page is prepared once a day and stays the same until the next day, or until you shuffle it.

### Listening from other players

- ListenBrainz: what was already read is kept, and only new listens are asked for.
- Plays are matched with the library even with edition notes, guest artists or another spelling of the artist.

### In the background

- With the window in the tray or minimized, the app stops drawing. Before, it kept redrawing the hidden window about 12 times per second. Music, queue, media keys, tray menu and scrobbles keep working.
- After 20 seconds hidden, covers, prepared lists and the database cache leave the memory. They are read again when the window comes back, so covers may take a moment to appear.
- Cloud libraries: a cloud track that finishes caching no longer makes the app read and prepare the whole library again. Only the offline marks are updated, and nothing is read while the window is hidden.

### Memory

- The image cache no longer keeps the original cover file next to each thumbnail, and the tracks of an album share one picture.
- Files on this computer use a small audio buffer (8 MB). Cloud tracks keep the full 32 MB read-ahead, which protects them from a slow connection; only the part already played shrinks, from 32 to 8 MB.

Measured with a fictional library of 28,000 tracks on a Windows machine without a graphics card, playing a local file:

| | 4.1.1 | 4.2.0 |
| --- | --- | --- |
| After browsing the library | 795 MB | 568 MB |
| Hidden in the tray | 675 MB | 378 MB |
| Processor, hidden (one core) | 149% | about 1% |

Values on a real computer are different, and a cloud track adds its buffer. An automatic check now fails when these numbers grow again.

### Appearance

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

### Library and Home

- Every list has its own order and view, and options that did nothing in a page are no longer shown.
- Favorite playlists on Home come in random order each time the app opens.
- Downloads has its own page in the library, with search, order and albums. Settings keeps only the summary and the limits.
- Pages that did not change open at once with what was already read, instead of loading again.
- Listening stats is now called **Statistics**, in the menu and on the page.

### Equalizer

- Preamp for each profile and output, with a warning when the sound may distort.
- New profiles for computer speakers, notebook speakers and low volume.
- The volume is lowered only by what the curve really needs, so profiles no longer sound quieter than necessary.
- The curve is drawn as you change the bands.

### Language

- Texts in Portuguese and English were reviewed across the whole interface.

## 4.1.1

*21 December 2026*

Fixes for the top bar and the Now Playing page.

### Fixes

- **Moving the window**: the top bar (with the logo, the navigation and the search) moves the window again when dragged on its empty parts. Its buttons still answer at once.
- **Song titles in Now Playing**: the big title now follows Settings → Appearance → Typography → Titles, also in full screen. A long word is no longer split in the middle ("Daydreami / ng"): the title gets smaller until the longest word fits on one line.
- **Cover position**: with the cover on the left, the cover sits at the left margin of the page and the title, artist and album get more room. The centered and stacked layouts are unchanged.

## 4.1.0

*21 December 2026*

More fonts, an accent color that follows the album playing, better sorting and a faster library.

### Fonts

Sixteen Google Fonts now come with the app, next to Inter and Bricolage Grotesque: DM Sans, Figtree, Geist, Instrument Sans, Manrope, Onest, Outfit, Plus Jakarta Sans, Rubik, Sora, Space Grotesk, Ubuntu Sans and Urbanist for titles and texts, and Funnel Display, Syne and Unbounded for titles only. Choose them in Settings → Appearance → Typography. Each font comes in four weights (regular, medium, semibold and bold), so it does not depend on what is installed on the computer.

The title font now applies everywhere titles appear: the home page, library, queue, lyrics, full screen, statistics and artist pages. Before, some of those titles always used Bricolage Grotesque. The "Music Time" name keeps its own font.

The licences of the bundled fonts (SIL Open Font License, and the Ubuntu Font Licence for Ubuntu Sans) are in About → Third-party licenses.

### Accent color from the album cover

Settings → Appearance → Theme and colors → Accent color source now offers Manual, Windows color and Album cover. With Album cover, the accent follows the cover of the album playing:

- The color is picked once per album, so it does not change between tracks of the same album.
- It is adjusted to the brightness of the built-in colors, so buttons and text stay readable in the light and dark themes.
- Covers without color (black and white, gray) and tracks without a cover use the color chosen below, now called the fallback color.
- With nothing playing, the color of the last cover stays.

### Sorting the library

- Each list keeps its own order and direction: sorting Albums by year no longer changes Songs or Artists.
- Each list offers the orders that make sense for it. New: Year (songs), Release year and Number of tracks (albums), Number of albums and Number of tracks (artists), Number of tracks (genres, years and decades).
- Sorting songs by artist, album or year keeps each album in disc and track order, also in descending order. Songs without artist, album or year go last.
- An opened album always starts in disc and track order; before, a descending album list showed its tracks backwards.
- Years and decades are sorted as numbers.

### Faster library

- Favorites show up at once instead of opening empty while the whole library was prepared.
- Artists, album artists, albums and genres are prepared in the background right after the library loads, with their saved order and filters, so the first visit to those pages shows them at once.
- After each song, only the play counts are read again. Before, the app rebuilt the library index, reloaded covers and checked every file on disk, so pages often started over.
- The library database now uses write-ahead logging: saving history and the playback position no longer holds up reading the library.
- Changing a setting no longer rebuilds the app's themes from scratch.
- Play counts are kept up to date as you listen instead of being added up from the whole history on every page.
- Names with numbers sort by value: "Track 2" before "Track 10", "Vol. 9" before "Vol. 10". The library index is rebuilt once on the first start.
- While playback is paused, the equalizer checks the audio output less often.
- The blur behind the floating player bar can be turned off in Settings → Interface → Organize player bar; the bar then becomes more opaque. Useful if scrolling stutters on weaker graphics cards.

### Playlists from Listening Insights

The playlist builder was redesigned: the ways to create a playlist are grouped as cards (This period, Rediscover, By artist, By style), with the options and a live preview beside them. Four new ways:

- **On the rise:** songs you played more than in the previous period.
- **New this period:** songs heard in this period and not in the previous one.
- **Albums of the period:** your most played albums, whole and in track order.
- **Deep cuts:** songs of your top artists that you did not play in the period, alternating artists and albums.

The playlist name now says what it is and the period, such as "Most played · 21/11–21/12".

### Filters and cards

- The page filters were redesigned: quick toggles (favorites, offline), listening (all, heard, never heard), content (artist, album, genre, year, format), origin (source, account, folder) and visibility. Long lists such as artists, albums and folders open with a search box, and the dialog counts the songs that pass before you apply. The filter button shows how many filters are on.
- Album and artist cards no longer show a gray box on hover: the artwork lifts slightly instead.
- On artist pictures the favorite heart sits on the bottom edge of the circle, clear of the card buttons.

### Settings, reorganized

- Appearance: Covers and background moved here from Interface.
- Interface: the two player bar sections come right after the menu; "Show only offline music on Home" moved here from Library.
- Playback starts with the Equalizer.
- Storage: "Storage and cache" is now "Space used", and cover optimization and database compaction moved from System to Storage, next to Cleanup.

## 4.0.0

*19 December 2026*

A new look: **Paper and coral**, in light and dark.

### The new design

- New colors for both themes: warm paper in light, deep teal-gray in dark, with brighter accents (coral by default; orange, pink, violet, blue, green and the new teal).
- Navigation moved to the top, in pill tabs. Groups such as Library open a menu with their sections. In Settings → Interface → Side menu you can reorder items, switch them off, and create, rename or undo groups; the classic side menu shows the same groups as headings.
- Search opens in a window from the top bar or with Ctrl+F, with recent searches and shortcuts.
- The player is a floating, rounded bar over the content, with a frosted background. It has three sizes, and when space runs short it hides the less used buttons instead of wrapping. The sleep timer and the mini player are now buttons on the bar that you can move or hide; on the Now playing screen, the Now playing button turns into Full screen.
- The queue and the lyrics open as floating panels on the right side.
- Now playing has a Customize menu (style, lyrics, cover position and shape), with Classic, Vinyl, Cover only, Lyrics only and Centered layouts. Full screen was redesigned.
- Home: Now listening with what comes next, quick picks, new "Made for you" cards with filters (Mixes, Radios, Smart, Last.fm) and "This week in numbers", which can be moved or hidden in Customize home and leads to Listening Insights.
- New radios built only from your library: genre, decade, track, album, favorites and discovery.
- Library: new header, cards, recent listening, automatic playlists with generated covers (Most played, Recently added, Your favorites, Forgotten, Never played) and "Your library in numbers", which can turn favorites, new additions and never played tracks into playlists.
- Years and genres as colored tiles. Artist and album pages have a simpler action row; the artist page ends with similar artists and a listening numbers card from Last.fm or ListenBrainz.
- Listening Insights was reorganized: tabs, colored number tiles, cards for activity, top artist, tracks, artists and albums.
- Settings use the new rows, selects, color swatches and steppers; local sources open as cards with their details.

### Also in this version

- A OneDrive source can now include more than one folder: open the source card in Settings → Music sources and choose Add folder.
- Removing a local source stops its synchronization first, so the source no longer comes back after removal.
- Related artists are ranked by the genres artists share, giving more weight to specific genres than to broad ones like "Rock", and by small playlists in common.
- Genres separated by comma or semicolon count as separate genres: a track tagged "Rock, Pop" appears in Rock and in Pop. The search index is rebuilt once on the first start.
- Tracks whose ID3 tag had one damaged frame no longer lose the whole tag.
- Opus and Vorbis files tagged with ALBUM_ARTIST, TRACK, DISC or YEAR (common after converting) now show album artist, track number, disc and year.

## 3.5.0

*18 December 2026*

For libraries converted to another format, such as MP3 to Opus, and a new settings layout. This version also carries everything planned for 3.4.0, which was never published.

### Settings in seven groups

Appearance, Interface and player, Playback and audio, Sources and library, Storage, Integrations and System.

- Each subject has one place. Typography, lyrics, interface information, animations, cleanup and overview no longer repeat.
- Sources, library health and converted files are together in **Sources and library**.
- Cache and downloads share **Storage**, with a switch between the summary and the offline files.
- Window and tray, keyboard shortcuts, backup, maintenance and About are in **System**.
- Your preferences keep their names and values, so nothing is lost.

### Keep your data after converting

Settings → Sources and library → **Converted files**

- Pairs each missing file with the new one in the same folder with the same name.
- Shows the pairs, the files without a replacement and the doubtful ones before changing anything.
- Moves plays, favorites, playlists, queue, pending scrobbles, manual edits, date added and lyric offsets.
- Saves a copy of the database first. The copy needs about as much disk space as the database.
- Convert, synchronize, then link. The originals must be out of the synchronized folder. Do not remove the source: removing it deletes its plays and favorites.

### Clean what the old files left behind

Settings → Storage → Cleanup → **Files of old tracks**

- Finds cache and permanent downloads of tracks that left the source or were linked to another file, such as the MP3 files after converting.
- Shows how many files and how much space before removing anything.
- Plays, favorites and playlists do not change.

### Repair the library

Settings → Sources and library → **Repair the library**

- Rebuild the search, which fixes results that do not show up.
- Copy a report with the catalog counts.

### All cleanup in one place

Settings → Storage → **Cleanup** lists every cleanup action with what it removes and, when known, how much space it holds: audio cache, incomplete downloads, artist photos, downloaded biographies and lyrics, files of old tracks, orphan tracks and database compaction. Each one asks for confirmation; the ones that change the database save a copy first.

### Find your data folder

Settings → System → **Data folder** shows where the database and app files are kept, opens the folder and copies the path.

### Easier to find things

- Settings pages now use a centered column instead of the full window width.
- Library display (grouping artists and albums, libraries per source) moved to Interface and player.
- Artist biographies and photos moved to Integrations, under Artist data.
- Library maintenance (health, converted files, repairs) is a screen of its own, opened from Sources.
- Offline mode explains what it does and sits with availability in Storage.
- Texts and section names now match between search and the page.
- About is its own item again; settings titles line up with the content column; items inside each group follow a clearer order (audio stability now closes Playback and audio).
- Permanent downloads and the automatic cache lists have Delete all, besides removing one track at a time.
- Storage uses the full window width; download lists are collapsible and shown as a compact table with album, format, status and size.
- The collection summary no longer counts files that were replaced after converting formats.

### Also

- Removing a source with many cached or downloaded tracks no longer hangs: cache and downloads are removed in batches.
- Ogg Opus and Vorbis files on OneDrive now show their duration.
- **Reduce audio dropouts** (Settings → Playback and audio), off by default.
- Less background work: local files are not rechecked for continuous playback, the cache frees some room at once, and one failed audio output query no longer reapplies the equalizer.
- Library health lists files whose tags were not read and files without duration.
- **Ctrl + .** opens the settings.
- Optional global shortcuts on Windows (Settings → System → Keyboard shortcuts).

## 3.3.0

*30 November 2026*

Since December 2026, free Last.fm accounts can only connect, send the current track and scrobble. This version works with such an account and uses ListenBrainz for the features that needed those reads.

### Free Last.fm accounts

- The app no longer requests the Pro-only Last.fm features. Pending favorites and saved data are kept.
- **Export saved Last.fm data** (Settings → Integrations → Last.fm) writes a CSV without keys or sessions.
- With a Pro account, turn on **My Last.fm account is Pro** under Advanced to get the previous features back.

### ListenBrainz recommendations

Off by default. Connect your account and turn on **Use ListenBrainz recommendations** under Settings → Integrations.

- Artist highlights, mixes and "most popular" playlists use ListenBrainz global listening numbers.
- Similar artists and artist radio also use ListenBrainz, after your library data.
- Album popularity, genre and mood playlists.
- Home mixes **Your top tracks** (all time and last month), with your local plays as the last resort.
- **Prioritize data from** chooses ListenBrainz or Last.fm when both are connected. Statistics start with that service. Personal counts are never added together.
- Optional: send new favorites to ListenBrainz, and import its loved tracks after review.

Artists are identified through MusicBrainz, only when a single artist matches the name. Answers are saved for a week and used when offline or when a service fails.

### Also

- Online titles with typographic apostrophes, quotes and dashes now match your file tags.

### Limits

- ListenBrainz data differs from Last.fm data: order and coverage change. Some artists are not found, and then your own plays order the selection.
- Album popularity needs the same album title as MusicBrainz; other editions may show no card.
- Pro mode was tested with simulated answers only.

## 3.2.0

*29 November 2026*

Faster cloud synchronization, more translated screens, usability changes and new library features. This version includes everything in [3.1.0](#310).

### Cloud metadata

- A first request of 128 KB serves most tags, covers and the MP3 duration, so fewer requests are needed per file.
- OneDrive uses the address that came with the listing, pages of 200 items, shared pauses when the service asks to slow down and one thumbnail per album. A synchronization ends early when nothing changed since the last one.
- Tags are now read from remote M4A, Ogg and Opus files.
- Google Drive and WebDAV read several files at once. Unchanged SMB and local files are not read again.
- The sources screen shows speed, the expected remaining time when it can be estimated and a button to try again after a failed or cancelled synchronization.

### New features

- **Smart playlists:** rules combined with AND or OR over title, artist, album, genre, format, year, duration, plays, favorite, date added and last played. Open them from the Playlists screen. A selection can be saved as a normal playlist.
- **Mini player** (Windows and Linux): a small window kept on top, from the Now Playing screen. `Esc` returns to the full window. Some Linux desktops ignore "always on top".
- **Sleep timer:** 15 to 60 minutes or the end of the current track.
- **Automatic synchronization:** off by default; every hour, every 6 hours or once a day while the application is open. It only starts when nothing is playing.
- **Library health:** tracks without tags or artwork, possible duplicates and a CSV export of the catalog.
- **First run guide** on Home while the library is empty.
- Keyboard shortcuts for playback: space, `Ctrl` (`⌘`) with the arrows, and `F1` for the list.

### Interface and translation

- More interface texts translated, including the tray menu, lyrics and integrations; singular and plural counts.
- Home mixes fit one row with "See all". Last.fm cards are hidden without a profile.
- Cover actions appear under the mouse or keyboard focus. Album and artist menus are grouped; artist mix and radio have their own buttons.
- Album track rows show the track number instead of repeating the cover. Pending playlist items can be moved with buttons.
- Settings search covers every section; cache options are together; restoring interface defaults asks first.
- Named player bar sets, and the letter index only on long lists.

### Not included

- Custom system-wide keyboard shortcuts. The system media keys keep working through the Windows and Linux media controls.
- Tags from remote WAV, AAC and WMA files, and the duration of remote Ogg files.
- A list of the files that failed in a synchronization.
- Code signing.

## 3.1.0

*29 November 2026*

Playback stability, lighter background work and a refreshed interface.

### Playback and performance

- Cache and look-ahead downloads wait while the player is buffering or opening a network track, and resume after playback has been steady.
- Downloads write to disk in larger blocks and report progress less often. Playback position is saved without rewriting the whole queue.
- Temporary network errors are confirmed before an error is shown.
- The player records a small local diagnostics log (`playback_diagnostics.log` in the application data folder, 512 KB with one rotated copy). It stores event names, times and durations only, without file names, paths or titles, and is never sent anywhere.

### Fixes

- Cancelling a source synchronization now reports it correctly.
- An interrupted playback attempt can be started again.
- MP3 and FLAC files from cloud sources keep their tags when a later read fails, and are read again.
- Removing one cached track no longer cancels other pending downloads.
- Old artwork files used by the Windows media controls are cleaned up.

### Interface

- Sidebar grouped into Listen, Library and You. A custom sidebar order is shown exactly as saved.
- `Ctrl+F` (`⌘F` on macOS) focuses the search field.
- Home: new Now listening card with Up next and a lyrics button, new default section order, rounded covers and a more visible play button.
- Updated cards, outlined buttons and menus across the application.

## 3.0.11

*19 November 2026*

Less repeated work when moving between Home, artists, favorites and Insights.

- Similar artists from your library are kept between sessions and worked out again only when the library changes.
- Local and ListenBrainz Insights keep their reports and the chosen period while the app is open. Manual refresh is available.
- Home and catalog pages being prepared are shared between visits, and stay ready even if you leave the page before they finish.
- The queue keeps its controls on the left and the number of tracks and options on the right, in one line.

## 3.0.10

*19 November 2026*

- Last.fm settings are in a single box, with divisions inside.
- Connecting ListenBrainz gives specific messages, handles a failure of the credential vault and cleans spaces and the "Token" prefix when the token is pasted.
- Insights can use Last.fm or ListenBrainz, besides the local history. Rankings, comparison of periods, CSV and playlists follow the chosen source. ListenBrainz reads periods of up to 365 days.

## 3.0.9

*19 November 2026*

- Local recommendations from genres, tracks that share playlists, period and favorites.
- Optional ListenBrainz: current track and scrobbles, with a saved queue for each account. The token is kept in the credential vault. Connecting does not send your earlier history.
- Optional MusicBrainz: identifies artists and their genres, without changing your files.
- Separate settings for what is looked up online, what is sent and the use of local data. The new integrations start turned off.

## 3.0.8

*17 November 2026*

- The queue has go to the current track, repeat, shuffle, save playlist, count and options in a single line.
- Save playlist is an icon button, with a description for the mouse and for screen readers.
- The normal playback page also offers Cover / Lyrics only, next to the full screen button. Both modes share the choice, and it does not change the track, the queue or the position.

## 3.0.7

*17 November 2026*

This version also brought 3.0.4, 3.0.5 and 3.0.6 to the public packages.

### Playback and queue

- New full screen with the blurred cover as background, built-in controls and a switch between Cover and Lyrics only. Escape or the exit button brings the previous window back.
- Lyrics only has a compact header with cover, title, artist and album, and centered lyrics.
- The queue follows the current track. Scrolling by hand pauses it, and *Go to the current track* centers the track and follows it again.
- The queue header shows the name of the playlist, with actions to save it and its options.
- The current track stands out with background, border and text. Tracks and albums can be dropped after the last track, also in the empty space below the list.
- The view, size and density of the tracks inside an album are independent of the album covers in other pages.
- The Windows installer includes the Vulkan component used by the audio engine.

### Settings

- The same inner spacing in cards, lists and expandable sections.
- Local sources can be collapsed. OneDrive sources separate connection, folder and actions, and show the sync summary in blocks.
- Downloads show a count for each group, more space in the rows and translated states.
- About shows the brand, the real version, the check for updates, links and legal information.

## 3.0.6

*17 November 2026. Not published on its own; part of 3.0.7.*

- Playback progress updates only the progress, the time and the lyrics, and no longer the whole page.
- Preparing lyrics and audio no longer checks the queue at every change of position. Smart Flow looks only a limited way ahead.
- Cover used by Windows is reused while it is the same.
- The next track can be prepared three seconds before a transition, without starting it earlier.
- The audio engine cache stays in memory, without a second temporary copy on disk.
- *Check for updates* in About looks for a newer public version only when pressed. Download and installation are manual, and nothing about the library is sent.

## 3.0.5

*12 November 2026. Not published on its own; part of 3.0.7.*

- Fixed: the Smart Flow preference stopped backups from being created or restored.
- New backup format with covers, which handles one picture at a time and keeps the original quality. Everything is checked before restoring, and a failure undoes the whole change. Backups with covers need 3.0.5 or later.
- Backups with a password are encrypted record by record (AES-256-GCM).
- Exporting and reading a backup show the current step and the number of covers.
- The cover size setting also applies to Cover only and to the page with lyrics, using all of the available space.

## 3.0.4

*11 November 2026. Not published on its own; part of 3.0.7.*

- Lyrics files next to the audio, lyrics inside the file and downloaded audio come before looking online.
- Lyrics of the current track and of the next two are prepared ahead, without holding playback.
- Up to 100 lyrics are kept on disk and used again between sessions and offline.
- LRCLIB is the main public source, checked by artist, title and duration, with lyrics.ovh as a second option for plain text.
- Offline mode and the online lyrics preference are respected. The search sends the data of the track, never audio files or account credentials.

## 3.0.3

*9 November 2026*

- Home shows light content before mixes and collections are ready, and hidden sections no longer cost work.
- Favorites keeps its view between visits. Adding a favorite no longer reads sources and downloads again.
- Pictures inside playlist covers have rounded corners and space between them.
- Local covers for genres, years and decades, with a gradient, fixed colors and the name or number in evidence.

![Genre covers with a fictional library](docs/images/genres-3.0.3.png)

![Year covers with a fictional library](docs/images/years-3.0.3.png)

## 3.0.2

*9 November 2026*

- History is part of the Library, with the recent plays.
- One organizer in the Library header has the five card sizes and the shortcuts to show.
- The visible cards are saved separately from the sidebar: changing one does not change the other.
- Removed the "Explore library" subtitle, leaving the summary and the cards in evidence.

## 3.0.1

*9 November 2026*

- The Library has five card sizes, from extra small to extra large. The choice is saved and independent of the cards of other pages.
- Shortcuts have their own colors, gradients and icons, and the collection summary also has color. The layout follows the available width, the theme and the text size.

## 3.0.0

*9 November 2026*

- **Library** is now a hub with a summary of the collection and shortcuts to Songs, Albums, Artists, Years, Genres, Favorites and Playlists.
- **Songs** has its own page. The new shortcuts can be hidden and reordered, and the earlier menu choices are kept.
- The list of songs loads as you scroll, keeping search, sorting, selection, playback of the whole result and the letter index.
- Pages are kept ready and updated in the background, with the content visible and usable.
- Alternating rows in lists and tables.
- Thicker outlined icons in Solar and Phosphor.
- Linux: system media controls (MPRIS) that work without the tray, with track data, cover, play/pause, previous/next, position and volume.

## 2.10.0

*8 November 2026*

The Continuous play button opens a panel with two independent features, which can be used together. A saved playlist is never changed by them.

### Smart queue

Goes on playing when the queue ends. It can follow Genre, Artist, Era or Random, with a chosen number of tracks each time. It looks at the whole queue, giving more weight to what you chose by hand and to the most recent tracks.

### Smart Flow

Puts suggestions between the tracks you chose, keeping their order: Random, Double shot (pairs of the same artist), Artist fan or From the era. The queue shows which tracks are suggestions. Moving one by hand makes it your choice, and turning Smart Flow off removes only the suggestions still to come.

Suggestions always come from your available library. Last.fm is used only as a reference, with artist, genre and year as the local alternative.

## 2.9.0

*3 November 2026*

- **Icon packs:** Material Symbols Rounded, Solar or Phosphor, filled or outlined, with a live preview. The change applies at once and works offline.

## 2.8.0

*3 November 2026*

- Artist mixes use the global Last.fm ranking of the artist, matched with your library, and your own plays fill what is missing.
- Artist pages show up to 20 top tracks, which can be dragged to the queue, played or shuffled.
- The queue can be reordered by dragging any part of a row.

## 2.7.1

*2 November 2026*

- Fixed: album covers missing from the Windows media controls after a crossfade.

## 2.7.0

*2 November 2026*

- Albums can be dragged to the queue from the library, an artist or Home, in disc and track order.
- Crossfade has three modes: Off, Automatic (up to six seconds, by the length of the tracks) and Manual.
- 19 moods for creating playlists in Insights, from Last.fm tags and your library.
- AutoEQ `ParametricEQ.txt` files can be imported, reviewed and saved as profiles.
- One equalizer profile for each audio output, applied when the output of the system changes. On Windows, and on Ubuntu with PulseAudio or PipeWire.
- Also for Ubuntu 24.04, no longer as a preview.

## 2.6.1

*2 November 2026*

- Fixed: the app could close on Windows when restoring playback. Audio now goes straight through WASAPI, and an output that is not available shows an error and can be tried again.

## 2.6.0

*2 November 2026*

- Tracks or a selection can be dragged from the library to the queue button or to a place in the queue.
- Continuous play has modes: same genre, varied, pairs by artist, artists of the queue or the decade of the track.
- Insights creates playlists by genre and mood, from Last.fm tags matched with your library.
- Crossfade, Smart fades and Mix only, from 1 to 12 seconds and off at first. Tracks of an album in sequence are not mixed. Smart fades analyzes local 16-bit WAV files; other formats use the chosen duration.

## 2.5.5

*1 November 2026*

- A favorite in Music Time is also loved on the connected Last.fm account. What could not be sent is kept and tried again. Earlier favorites are not sent, and removing a favorite does not remove it on Last.fm.
- Ubuntu preview: closing or minimizing to the tray, when the desktop has one, and the correct app icon.

## 2.5.4

*30 October 2026*

- A finished sync removes from the library what is no longer in the source, and recognizes renamed files. A cancelled or failed sync removes nothing. Music files are never touched.
- Track details show the real place of the file in the source.
- Tracks, selections and collections can be hidden and shown again, with a filter for visible, all or hidden items. Hiding keeps files, downloads, favorites and playlists.
- The sidebar is ordered by dragging, with switches and menus.

## 2.5.3

*27 October 2026*

- Clicking the artist in the player bar opens the album artist when there is one.
- Mix and radio are available for tracks, artists and albums in every menu. They use Last.fm first and your own genres and credits when it has no answer.
- The preview shows how many similar artists and tracks were found, and says when a key is missing, the network failed or there was no result.
- Playing a mix starts a named queue. A playlist is saved only when you ask.

## 2.5.2

*26 October 2026*

- Turning shuffle off brings back the earlier order of the queue, keeping the current track and position.
- New **About** page, with version, author, source code, licenses and technology.
- The blurred cover background is shared by every page.
- The sidebar organizer is right below Navigation and Home, in Interface and player.

## 2.5.1

*26 October 2026*

- Home opens at once when you come back to it, and refreshes in the background without clearing what is on the screen.

## 2.5.0

*26 October 2026*

- Shuffle rearranges the visible queue, and next, previous and preloading follow the order shown.
- The player bar wraps in narrow windows instead of cutting its right side.
- Home shows the shape of the page while it loads, and respects reduced motion.
- A–Z index in Library, Albums, Artists and Playlists sorted by name.
- Insights shows the saved report at once and refreshes it in the background.

## 2.4.1

*25 October 2026*

- *Save queue as playlist* and *Clear queue* are in the menu next to the queue title.
- The sidebar and player bar organizers can be collapsed, and start closed.

## 2.4.0

*25 October 2026*

- New playlists in Insights: artist radio, most played of an artist in the period and most popular of an artist on Last.fm. They are always reviewed before being saved or played.
- The queue can be saved as a playlist, with its order and repeated tracks.
- Importing playlists and matching Last.fm show the expected track and suggestions, and nothing is confirmed by itself.
- The sidebar can be reordered, and its items turned on and off.
- Bigger covers and vinyl, lyrics up to size 80 and a smaller line height.

## 2.3.0

*25 October 2026*

- Album data can be reviewed for all of its tracks at once: title, artists, genres, year and edition. Only the fields you check are applied, and music files are never rewritten.
- An album cover can be chosen from a PNG or JPEG of up to 4 MB. It survives a sync, and the cover of the source can be brought back.
- Covers are read at the size they are shown, with smaller limits for the pictures kept in memory.

## 2.2.1

*24 October 2026*

- Albums with more than one disc show Disc 1, Disc 2 and so on, and play in disc and track order.
- The disc comes from the tags or, without them, from folders such as CD1 and CD2.

## 2.2.0

*24 October 2026*

- **Listening Insights:** rankings of tracks, artists and albums from Last.fm, activity, comparison with the previous period and summaries by week, month and year.
- Playlists can be created from what you played, reviewed and saved, and the data can be exported to CSV.
- Title and text fonts can be chosen separately.
- Classic, Vinyl, Minimalist, Cover only and Lyrics only styles.
- The queue and lyrics panels can be resized, each with its own width.

## 2.0.0

*24 October 2026*

- New design made in Figma: sidebar, top bar, buttons, dialogs, player and the queue and lyrics selector.
- Settings in nine categories, keeping the earlier preferences.
- Card sizes and columns of the detailed list can be chosen, also in playlists.
- Compressed backups with a choice of what goes in, optional covers and optional encrypted credentials.
- Duration of remote MP3 files.
- Fixes for OneDrive accounts and removing sources, and a folder picker for Google Drive.

## 1.2.1

*16 October 2026*

The first public version, for Windows. The app already had local folders, OneDrive, Google Drive, playlists with M3U8 import, artist mixes and radio.

- The controls to repair a playlist disappear once the last missing track is linked or removed.
- Leaving the list of missing tracks brings back the whole playlist.

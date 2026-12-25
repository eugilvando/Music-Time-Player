# Music Time 5.2.0

## Folders

- *Library → Folders* shows each source with its folders as they are in it, with the folders inside them. Any folder plays, shuffles or becomes a playlist, together with what is below it, and a folder can be found by name. It works without a connection.
- A folder can be hidden from the library with the right button, and shown again the same way. It stays in *Folders*, marked as hidden, a filter shows only the hidden ones, and what a sync brings into it is hidden too.
- `.aac` files play from folders of the computer, OneDrive and Google Drive, by dragging and as a file opened with Music Time, with their own icon in Windows. They rarely have tags: the name of the file and of the folder is used. Files already in a folder appear on the next sync; on OneDrive, use *Check every folder* in the maintenance page.

## Look

- *Make it pop*: turned off, the app uses only shades of the accent color. In Settings, Appearance.
- The welcome is now in five steps with a preview, and can be done again in Settings, System.
- New accent color, *Indigo*.
- Six new models and eight new colors for playlist covers. The colors are also in the pictures of the year and of the month.
- Listening time is in minutes everywhere.
- *Years* and the discography of an artist start with the newest one, and the favorite songs take three columns in a wide window.

## Organize

- *Organize library* also hides and orders *Folders*, *Your recent listening* and *Your library in numbers*.
- *Organize menu* also has *Folders* and *Downloads*. Turning a page off there takes it only out of the menu.
- The tabs of the library, in the row below the top bar, are always there and have their own order, also in *Organize library*.
- Automatic sync can be once a week, every 15 days or once a month.

## Favorites and ListenBrainz

- *Keep favorites the same on ListenBrainz* takes the place of sending only the new ones. It is off at first. It joins both sides after showing what goes and comes, compares once a day when nothing plays, and from then on adding or removing a favorite applies to both. More than 20 leaving at once always asks first.

## Library maintenance

- One button, *Check the library*, looks for every problem at once and changes nothing. Each check has its own line, says what it does with the data and has one action.
- Songs not found: the data of the ones that will not return can be removed from the database, by song, by album or all, after a copy of it.
- Repeated songs are chosen one by one, and *Keep both* takes them out of the list for good, such as the ones of an anniversary album.
- *See hidden songs* lists every song hidden from the library, by album, to bring back the ones you choose.
- *Read the files again* reads the tags of every song, or only of the ones missing something. What is in the file wins over what was written in the app.
- The list of songs not found no longer shows files already replaced by a conversion, nor songs of an archived source, and has no limit of 500.
- Moving the data of repeated songs and hiding the older file is now a single change: a failure in the middle leaves everything as it was.

## Faster

- Changing a song reads that song only, and no longer the whole library. With 28,000 songs, hiding one went from 1.4 s to the same instant, and hiding 500 from 1.5 s to 0.03 s.
- *Artists* holds the interface for 0.1 s the first time, and not for 0.75 s.
- *Years* and *Decades* are prepared after the app opens, like the other pages, and a page never shows the cards of another one while it loads.

## Fixed

- A song with a cover of more than 8 MB inside the file on OneDrive or a server lost all of its tags. Now only that cover is left out: the song shows the one of its folder.
- When a file changes, its tags take the place of what had been written in the app.
- *Replace the picture in the folder?* is as tall as its content.
- The icons of the menu of a song are readable over any card.

## Shortcuts

- `Ctrl` + `1` to `9`, over the letters or on the numeric keypad, sets the volume from 10% to 90%, `Ctrl` + `+` sets 100%, and `Ctrl` + `0` mutes or brings the sound back. Closing the app muted keeps the volume from before.

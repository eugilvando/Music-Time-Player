# Music Time 5.0.0

A new look for the whole app: big colored cards, large numbers and covers as part of the drawing, the same on every page. It also brings playlists that stay equal in the app and in a folder of yours, and backups that are made without you having to remember.

There was no 4.3.0: what was prepared for it is here. The app also has a website, in [English](https://eugilvando.github.io/Music-Time-Player/en/) and [Portuguese](https://eugilvando.github.io/Music-Time-Player/).

## First time you open it

A welcome page asks how the app looks: language, theme, accent color, page background, text size and navigation. It appears once, also for who comes from an earlier version, with what you already used marked. Your library, playlists, history, downloads and accounts are not touched. Everything can be changed later in **Settings**.

## The new look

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

## Menu, windows and reports

- **Side menu:** a floating card with the same groups as the top menu, that folds to icons only. Turn on *Sidebar* in **Settings → Interface and player → Navigation and home** to use it in place of the top menu.
- **Editing:** a song or a whole album, with the cover beside the fields; in an album, only the fields you mark change. Joining artists, the details of a song and *Add to playlist* have windows of their own too.
- **Smart playlists:** the rules read as sentences, with the number of songs found while you change them.
- **Reports**, in Statistics: plays by week, month or year, and what changed since the period before.
- **Queue and lyrics:** each style of the player bar meets these panels in its own way. The floating styles stay beside the panel, which goes down to the edge of the window. *Full width* and *Minimalist* keep the whole width, and the panel ends above them. Drag the edge of a panel to change its width.
- **Long titles** use the free width and get smaller before they are cut.

## Playlist folder

Choose a folder in **Playlists → folder button** or in **Settings → Sources and library → Playlist folder**. Before anything changes, the app shows how many playlists it found and what it will do.

- **Both ways:** a playlist created or edited in the app is saved as an M3U8 file in the folder. A file that is new, edited or renamed there updates the app.
- **OneDrive and Symfonium:** with the folder inside OneDrive, the OneDrive app of the computer sends and receives the files. The songs are written with the path that Symfonium uses. Music Time does not need permission to write to your account.
- **After converting files:** a playlist that still points to the MP3 finds the Opus in the same place, and its file is updated.
- **Covers:** a picture with the same name as the playlist, beside its file (`Trip.m3u8` and `Trip.jpg`), becomes its cover. PNG, JPEG and WebP work. A cover chosen in the app is saved there when the playlist has none.
- **Deleting several:** the checklist button in Playlists deletes many at once, with search and Select all.
- **Creating:** new playlists go to the folder by themselves. Turn that off to choose one by one, in the playlist's menu.

## Nothing is lost by itself

- Changed on both sides, the version of the folder is used and the one of the app is kept as a copy.
- A file that left the folder does not delete the playlist in the app.
- Deleting a playlist in the app keeps its file, unless you mark the option to delete it too.
- Songs that are not in the library stay in the file.

## Backup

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

## Player bar

- The transparent player bar now lets the page show through in the light theme too, with stronger colors under it. With the option off, it is solid.
- The Minimalist style has the playback controls in the middle.

## Faster covers, less memory

- Covers have their own connection to the database: they appear at once even while the library is being synchronized, saved or prepared. Before, they waited for everything in front of them.
- Many playlists of the folder are read together. The library used to be prepared again for each file.
- The *Cover colors* background is drawn once per cover as a small picture. It used to be worked out for the whole window on every frame, and took hundreds of megabytes in a large one.
- The intensity of the blurred cover changes on screen at once. Before, it only showed with the next cover.
- With the window hidden, the app also gives back the full-window layers of blur and background, which grow with the size of the window, and repeats the cleanup from time to time.

## Cloud with your own ID

Music Time has no application ID of its own at Microsoft or Google, so OneDrive and Google Drive only work with one that you create, for free.

- **Add source** now shows folders of the computer and servers. OneDrive and Google Drive appear after you turn on **Settings → Sources and library → Advanced → Cloud with your own ID**, with a link to the guide.
- **If you already use them, nothing changes:** it is on by itself, with your ID, accounts and folders as they were. The same happens when you restore a backup that has them.
- Turning it off only takes the two out of the menu. Your sources stay in the list, synchronize and can be reconnected.
- **Google Drive:** to reconnect or add another account, the ID and the secret already saved are used. The secret is never shown. An account that was disconnected before this version asks for the secret once more.

## Home

- **Customize Home** was drawn again: one line for each section, with its style and quantity inside.
- *Favorite songs* shows up to three columns in one card.
- The names in *Quick picks* are no longer cut by the play button.
- *Quick picks* is now a section like the others in **Customize Home**: move it, hide it, choose how many albums and the style, with cards in a grid or in a carousel.

## Discover

- **Made for you:** the mixes and radios of the day in a grid of two rows, with cards of different sizes and the same filter as Home.
- **Your selections:** your playlists and the automatic ones came here from Library, in one place with a switch.
- **Almost there:** albums with one to four songs left to hear, with a button that plays only those.
- **Finish the discography:** a pile of up to ten artists. Go through them without drawing the page again.
- **This week, in other years:** the album you played the most in this same week of earlier years.
- *Close to what you have been playing* shows up to sixteen artists, in a carousel.
- The filter of *Made for you*, here and on Home, has icons.
- The map of your collection is now the last part of the page, and long genre names are not cut in the middle of a word.

## Selecting several

- **Ctrl+A** selects everything on the page in Songs, Albums, Artists, Genres, Years, Favorites, Playlists and inside a playlist. **Ctrl+click** selects one by one and **Esc** clears it.
- A bar over the page plays, queues, favorites or unfavorites everything selected. It also deletes playlists and removes songs from a playlist.

## Every page

- The tabs inside pages are separate pills, with the chosen one filled.
- In Downloads, search and order are folded behind a button beside the tabs. In Statistics, the source is chosen in the line of the tabs.
- More room between the top bar and the start of the page.
- *Your recent listening*, in Library, is a glimpse of the history with large covers.
- The last songs of a playlist no longer stay behind the player bar.
- The heart of favorites has the same look and place in every cover, in line with the buttons, and no button covers it. On Home, play and the menu of albums use the same corners as in the other pages.
- In the page of an artist, the buttons of the albums show with the pointer over the cover, and a long name gets smaller instead of breaking in the middle.
- Under the pointer, the round pictures of artists are not cut on the sides anymore.

## Updating

1. Make a backup in **Settings → System → Backup and data**. Previous versions are no longer available for download.
2. Install over the version you have. The database did not change: your library, playlists, history and accounts stay.

The packages are not code signed, so the system may ask for confirmation.


# Music Time 4.3.0

Playlists that stay equal in the app and in a folder of yours, so they reach your phone and come back.

## Playlist folder

Choose a folder in **Playlists → folder button** or in **Settings → Sources and library → Playlist folder**. Before anything changes, the app shows how many playlists it found and what it will do.

- **Both ways:** a playlist created or edited in the app is saved as an M3U8 file in the folder. A file that is new, edited or renamed there updates the app.
- **OneDrive and Symfonium:** with the folder inside OneDrive, the OneDrive app of the computer sends and receives the files. The songs are written with the path that Symfonium uses. Music Time does not need permission to write to your account.
- **Covers:** a picture with the same name as the playlist, beside its file (`Trip.m3u8` and `Trip.jpg`), becomes its cover. PNG, JPEG and WebP work. A cover chosen in the app is saved there when the playlist has none.
- **Creating:** new playlists go to the folder by themselves. Turn that off to choose one by one, in the playlist's menu.

## Nothing is lost by itself

- Changed on both sides, the version of the folder is used and the one of the app is kept as a copy.
- A file that left the folder does not delete the playlist in the app.
- Deleting a playlist in the app keeps its file, unless you mark the option to delete it too.
- Songs that are not in the library stay in the file.

## Updating

Install over the previous version. The database did not change. To go back, install 4.2.0 over it.

The packages are not code signed, so the system may ask for confirmation.

# Backup and restore

Open **Settings → System → Backup and data**.

## Automatic backups

They are on by default: once a week, with the app open and nothing playing. Choose every day, every week or off, how many to keep (3 to 20) and the folder. Files are named `Music Time <date> <time>.mtbackup`; only files with that name are ever removed to make room.

They include library, playlists, favorites, history (with the plays read from ListenBrainz and Last.fm), queue, preferences, and sources with their application IDs. They do not include covers, passwords, sessions, music or downloads.

Until you choose a folder, they stay in `backups`, inside the data folder of the app, on the same disk. A folder in OneDrive also protects you if the computer fails.

## Backup in a file of yours

1. Choose **Export backup** and select the content.
2. Covers are optional. With them, the pictures you chose for artists are included too.
3. Accounts and sessions are optional and require a password of at least 12 characters. Music Time cannot recover it.
4. Choose where to save it. The file is read back and checked before it takes the place of a previous one.

## Restore

1. Choose **Restore backup**, or **Restore** beside one of the kept backups.
2. The app shows the date, the version and how many items each part has. Select what you want: you can restore **only playlists**, for example.
3. How everything is now is saved first and appears in the list, to go back if needed.
4. The selected items are added to what exists:
   - Songs are found by their file, or by artist, album, number and title when the file changed (converted or moved). Your edits come back; the current file stays.
   - Equal playlists are not repeated. A different one with the same name enters as `Name (backup)`.
   - Favorites and plays are added without repeating.
   - Songs that are not in the library stay in the playlists for review.
5. If you restored sources, restart the app before connecting them.

## Format and limits

Archives use AES-256-GCM (PBKDF2-HMAC-SHA256, 600,000 iterations) when there is a password. Secrets are only written with a password. The catalog is limited to 384 MB before compression and 128 MB after it; with covers, the file can have up to 16 GB. Versions before 4.3 open these files without the new parts.

[README](../README.md) · [Privacy and data](privacy-and-data.md)

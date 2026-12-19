# Music Time 4.0.0

A new look: **Paper and coral**, in light and dark.

## The new design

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

## Also in this version

- A OneDrive source can now include more than one folder: open the source card in Settings → Music sources and choose Add folder.
- Removing a local source stops its synchronization first, so the source no longer comes back after removal.
- Related artists are ranked by the genres artists share, giving more weight to specific genres than to broad ones like "Rock", and by small playlists in common.
- Genres separated by comma or semicolon count as separate genres: a track tagged "Rock, Pop" appears in Rock and in Pop. The search index is rebuilt once on the first start.
- Tracks whose ID3 tag had one damaged frame no longer lose the whole tag.
- Opus and Vorbis files tagged with ALBUM_ARTIST, TRACK, DISC or YEAR (common after converting) now show album artist, track number, disc and year.

## Going back

The new design is the default. If you prefer the side menu and the full-width player bar, turn on Settings → Interface and player → Navigation and home → Classic side menu; the rest of the new design stays. To go back to version 3 entirely, install 3.5.0 over it: the database (schema 18) and the backup format did not change, and the new settings are only added, so 3.5.0 reads everything.

The packages are not code signed, so the system may ask for confirmation.

# Music Time 4.1.0

More fonts and an accent color that follows the album playing.

## Fonts

Sixteen Google Fonts now come with the app, next to Inter and Bricolage Grotesque: DM Sans, Figtree, Geist, Instrument Sans, Manrope, Onest, Outfit, Plus Jakarta Sans, Rubik, Sora, Space Grotesk, Ubuntu Sans and Urbanist for titles and texts, and Funnel Display, Syne and Unbounded for titles only. Choose them in Settings → Appearance → Typography. Each font comes in four weights (regular, medium, semibold and bold), so it does not depend on what is installed on the computer.

The title font now applies everywhere titles appear: the home page, library, queue, lyrics, full screen, statistics and artist pages. Before, some of those titles always used Bricolage Grotesque. The "Music Time" name keeps its own font.

The licences of the bundled fonts (SIL Open Font License, and the Ubuntu Font Licence for Ubuntu Sans) are in About → Third-party licenses.

## Accent color from the album cover

Settings → Appearance → Theme and colors → Accent color source now offers Manual, Windows color and Album cover. With Album cover, the accent follows the cover of the album playing:

- The color is picked once per album, so it does not change between tracks of the same album.
- It is adjusted to the brightness of the built-in colors, so buttons and text stay readable in the light and dark themes.
- Covers without color (black and white, gray) and tracks without a cover use the color chosen below, now called the fallback color.
- With nothing playing, the color of the last cover stays.

## Going back

The database (schema 18) and the backup format did not change. To go back, install 4.0.0 over it. With Album cover chosen, 4.0.0 uses the manual color; fonts that 4.0.0 does not have go back to Bricolage Grotesque and Inter.

The packages are not code signed, so the system may ask for confirmation.

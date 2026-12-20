import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _registered = false;
void registerIconLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Solar Icons — 480 Design'],
      'Solar Icons © 480 Design. CC BY 4.0.\n'
      'Source: https://solar-icons.dev/\n'
      'Bundled SVG subset from Iconify; container and color adapted for Music Time.\n\n'
      '${await rootBundle.loadString('assets/icons/licenses/Solar-CC-BY-4.0.txt')}',
    );
    yield LicenseEntryWithLineBreaks(const [
      'Phosphor Icons',
    ], await rootBundle.loadString('assets/icons/licenses/Phosphor-MIT.txt'));
    for (final font in bundledFontLicenses.entries) {
      yield LicenseEntryWithLineBreaks([
        font.key,
      ], await rootBundle.loadString('assets/fonts/${font.value}'));
    }
  });
}

/// Licence file of each bundled font family (Google Fonts). Ubuntu Sans uses
/// the Ubuntu Font Licence; the others use the SIL Open Font License.
const bundledFontLicenses = {
  'Material Symbols': 'MaterialSymbols-LICENSE.txt',
  'Inter': 'Inter-OFL.txt',
  'Bricolage Grotesque': 'BricolageGrotesque-OFL.txt',
  'DM Sans': 'DMSans-OFL.txt',
  'Figtree': 'Figtree-OFL.txt',
  'Funnel Display': 'FunnelDisplay-OFL.txt',
  'Geist': 'Geist-OFL.txt',
  'Instrument Sans': 'InstrumentSans-OFL.txt',
  'Manrope': 'Manrope-OFL.txt',
  'Onest': 'Onest-OFL.txt',
  'Outfit': 'Outfit-OFL.txt',
  'Plus Jakarta Sans': 'PlusJakartaSans-OFL.txt',
  'Rubik': 'Rubik-OFL.txt',
  'Sora': 'Sora-OFL.txt',
  'Space Grotesk': 'SpaceGrotesk-OFL.txt',
  'Syne': 'Syne-OFL.txt',
  'Ubuntu Sans': 'UbuntuSans-LICENCE.txt',
  'Unbounded': 'Unbounded-OFL.txt',
  'Urbanist': 'Urbanist-OFL.txt',
};

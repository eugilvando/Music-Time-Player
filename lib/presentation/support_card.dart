import 'package:flutter/material.dart';

import '../sources/microsoft_auth.dart' show openSystemBrowser;
import 'design_icon.dart';
import 'settings_card.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// The public PayPal pages for support, one for each language: in reais and in
/// dollars. With an empty address the card does not show.
const supportPortuguese = 'https://www.paypal.com/ncp/payment/ZWEPWG7AB8HZN';
const supportEnglish = 'https://www.paypal.com/ncp/payment/7TLDZ2SPSLWVN';

/// [link] as an address that may be opened, or null when it is not a page of
/// PayPal.
Uri? supportPage(String link) {
  final uri = Uri.tryParse(link.trim());
  return uri != null &&
          uri.scheme == 'https' &&
          uri.userInfo.isEmpty &&
          const {
            'paypal.com',
            'www.paypal.com',
            'paypal.me',
            'www.paypal.me',
          }.contains(uri.host)
      ? uri
      : null;
}

/// Asks for nothing by itself and unlocks nothing: only a button that opens
/// PayPal in the browser.
class SupportCard extends StatelessWidget {
  const SupportCard({
    super.key,
    this.link,
    this.browser = openSystemBrowser,
  });

  /// Another address in place of the one of the language.
  final String? link;
  final Future<bool> Function(Uri) browser;

  @override
  Widget build(BuildContext context) {
    final page = supportPage(
      link ?? uiFormat(context, supportPortuguese, supportEnglish),
    );
    if (page == null) return const SizedBox.shrink();
    const tone = roseTone;
    return Padding(
      padding: const EdgeInsets.only(bottom: SettingsSpacing.sectionGap),
      child: Material(
        key: const ValueKey('about.support'),
        color: tone.paper,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -26,
              bottom: -40,
              child: ExcludeSemantics(
                child: MtIcon(Icons.favorite, size: 190, color: tone.ghost),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    'Apoiar o Music Time',
                    style: displayStyle(30, color: tone.ink, height: 1.05),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: UiText(
                      'O app é gratuito e igual para todos. Se ele é útil para você, sua contribuição ajuda no desenvolvimento. É voluntária e não libera nenhuma função.',
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: tone.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  solidButton(
                    key: const ValueKey('about.support.open'),
                    label: 'Abrir o PayPal',
                    back: tone.ink,
                    ink: tone.paper,
                    onPressed: () async {
                      var opened = false;
                      try {
                        opened = await browser(page);
                      } catch (_) {
                        /* Said below. */
                      }
                      if (!opened && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          Notice.error(
                            content: const UiText(
                              'Não foi possível abrir o navegador.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  UiText(
                    'O pagamento acontece no site do PayPal, no navegador. O app não recebe nem guarda dados de pagamento.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: tone.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

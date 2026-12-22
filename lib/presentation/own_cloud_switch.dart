import 'package:flutter/material.dart';

import '../sources/microsoft_auth.dart' show openSystemBrowser;
import '../sources/provider_connections.dart';
import 'additional_source_settings.dart' show cloudGuide;
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid_dialog.dart';

/// OneDrive and Google Drive only work with an ID registered by the person,
/// so the menu of sources offers them only to who wants that.
class OwnCloudSwitch extends StatelessWidget {
  const OwnCloudSwitch({super.key, required this.providers});
  final ProviderConnections providers;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: providers,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('sources.own_cloud'),
          contentPadding: EdgeInsets.zero,
          title: const UiText('Nuvem com ID próprio'),
          subtitle: const UiText(
            'Mostra OneDrive e Google Drive em Adicionar fonte. O app não tem ID próprio: você cria o seu, de graça, no site da Microsoft ou do Google.',
          ),
          value: providers.ownCloud,
          onChanged: (value) async {
            try {
              await providers.setOwnCloud(value);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  Notice.error(
                    content: const UiText('Não foi possível salvar.'),
                  ),
                );
              }
            }
          },
        ),
        if (providers.usesCloud && !providers.ownCloud)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: UiText(
              'As fontes que você já tem continuam na lista, sincronizando.',
              key: const ValueKey('sources.own_cloud.kept'),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('sources.own_cloud.guide'),
            onPressed: () => openSystemBrowser(Uri.parse(cloudGuide)),
            icon: const MtIcon(Icons.open_in_new, size: 18),
            label: const UiText('Guia passo a passo'),
          ),
        ),
      ],
    ),
  );
}

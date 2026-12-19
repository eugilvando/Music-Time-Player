import 'settings_card.dart';
import 'design_icon.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../settings/app_settings.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

class ArtistSelectionSettings extends StatefulWidget {
  const ArtistSelectionSettings({super.key, required this.settings});
  final AppSettings settings;
  @override
  State<ArtistSelectionSettings> createState() =>
      _ArtistSelectionSettingsState();
}

class _ArtistSelectionSettingsState extends State<ArtistSelectionSettings> {
  AppSettings get settings => widget.settings;
  final form = GlobalKey<FormState>();
  late final controllers = [
    for (final radio in [false, true])
      TextEditingController(
        text: '${settings.artistSelectionSize(radio: radio)}',
      ),
  ];
  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsCard(
    padding: 0,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiText(
              'Mixes e rádios',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 8),
            UiText(
              'Seleções finitas, de 1 a 500 faixas. Alterações afetam apenas novas gerações. Play contínuo é independente.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final radio in [false, true])
              SettingRow(
                label: radio
                    ? 'Tamanho da rádio do artista'
                    : 'Tamanho do mix de artista',
                description: '1–500',
                controlWidth: 140,
                control: TextFormField(
                  controller: controllers[radio ? 1 : 0],
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                    suffixText: ui(context, 'faixas'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (s) =>
                      (int.tryParse(s ?? '') ?? 0) < 1 ||
                          (int.tryParse(s ?? '') ?? 501) > 500
                      ? ui(context, 'Informe um número de 1 a 500')
                      : null,
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
              FilledButton(
                onPressed: settings.saving
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        await settings.setArtistSelectionSize(
                          int.parse(controllers[0].text),
                        );
                        await settings.setArtistSelectionSize(
                          int.parse(controllers[1].text),
                          radio: true,
                        );
                      },
                child: const UiText('Salvar'),
              ),
              OutlinedButton.icon(
                onPressed: settings.saving
                    ? null
                    : () async {
                        await settings.setArtistSelectionSize(40);
                        await settings.setArtistSelectionSize(40, radio: true);
                        for (final c in controllers) {
                          c.text = '40';
                        }
                      },
                icon: const MtIcon(Icons.restore),
                label: const UiText('Restaurar padrões'),
              ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

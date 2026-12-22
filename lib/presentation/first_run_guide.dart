import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'welcome_page.dart';

/// Shown on Home while the library has no music.
class FirstRunGuide extends StatelessWidget {
  const FirstRunGuide({
    super.key,
    required this.settings,
    required this.onAddSource,
  });
  final AppSettings settings;
  final VoidCallback onAddSource;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      String t(String pt, String en) => uiFormat(context, pt, en);
      return SingleChildScrollView(
        padding: dockPadding(
          context,
          EdgeInsets.fromLTRB(24, TopInset.of(context) + 24, 24, 24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                t('Sua biblioteca em um só lugar', 'Your library in one place'),
                style: displayStyle(
                  MediaQuery.sizeOf(context).width < 800 ? 36 : 60,
                  color: Theme.of(context).colorScheme.onSurface,
                  height: 1.04,
                ),
              ),
            ),
            const SizedBox(height: 28),
            StepGrid(
              row: 440,
              children: [
                StepCard(
                  number: 1,
                  tone: coralTone,
                  title: t('Adicione sua música', 'Add your music'),
                  about: t(
                    'Pastas deste computador, da rede ou de um servidor. Os arquivos originais não são alterados.',
                    'Folders on this computer, the network or a server. The original files are not changed.',
                  ),
                  choices: [
                    StepChoice(
                      'Adicionar fonte',
                      onAddSource,
                      key: const ValueKey('guide.add'),
                      selected: true,
                    ),
                  ],
                ),
                StepCard(
                  number: 2,
                  tone: violetTone,
                  title: t('Escolha o idioma', 'Choose the language'),
                  about: t(
                    'Você pode mudar depois, em Configurações.',
                    'You can change it later, in Settings.',
                  ),
                  choices: [
                    for (final (id, label) in const [
                      ('pt', 'Português'),
                      ('en', 'English'),
                    ])
                      StepChoice(
                        label,
                        () => settings.setLanguage(id),
                        key: ValueKey('guide.language.$id'),
                        selected: settings.language == id,
                        literal: true,
                      ),
                  ],
                ),
                StepCard(
                  number: 3,
                  tone: amberTone,
                  title: t('Ajuste a aparência', 'Adjust the look'),
                  about: t(
                    'Cores, fundo e letras ficam em Configurações, Aparência.',
                    'Colors, background and type are in Settings, Appearance.',
                  ),
                  choices: [
                    for (final (mode, label) in const [
                      (ThemeMode.system, 'Sistema'),
                      (ThemeMode.light, 'Claro'),
                      (ThemeMode.dark, 'Escuro'),
                    ])
                      StepChoice(
                        label,
                        () => settings.update(theme: mode),
                        key: ValueKey('guide.theme.${mode.name}'),
                        selected: settings.mode == mode,
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

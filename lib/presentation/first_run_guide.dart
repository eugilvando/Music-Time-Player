import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'design_tokens.dart';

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
  Widget build(BuildContext context) {
    Widget step(int number, String title, List<Widget> children) => Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              child: Text(
                '$number',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...children,
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiText(
                  'Sua biblioteca reunida em um só lugar',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MtDesign.headingFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 34,
                  ),
                ),
                const SizedBox(height: 4),
                step(1, 'Adicione sua música', [
                  const UiText(
                    'Escolha pastas deste computador ou conecte uma nuvem. Os arquivos originais não são alterados.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('guide.add'),
                    onPressed: onAddSource,
                    icon: const MtIcon(Icons.add),
                    label: const UiText('Adicionar fonte'),
                  ),
                ]),
                step(2, 'Ajuste a aparência', [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      SegmentedButton<String>(
                        key: const ValueKey('guide.language'),
                        segments: const [
                          ButtonSegment(
                            value: 'pt',
                            label: Text('Português'),
                          ),
                          ButtonSegment(value: 'en', label: Text('English')),
                        ],
                        selected: {settings.language},
                        onSelectionChanged: (value) =>
                            settings.setLanguage(value.single),
                      ),
                      SegmentedButton<ThemeMode>(
                        key: const ValueKey('guide.theme'),
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: UiText('Escuro'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: UiText('Claro'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: UiText('Sistema'),
                          ),
                        ],
                        selected: {settings.mode},
                        onSelectionChanged: (value) =>
                            settings.update(theme: value.single),
                      ),
                    ],
                  ),
                ]),
                step(3, 'Depois, em Configurações', const [
                  UiText(
                    'Ative a sincronização automática, programe o timer para dormir e confira a saúde da biblioteca.',
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

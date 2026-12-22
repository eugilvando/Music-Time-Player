import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'text_sizes.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'window_controls.dart';

/// One answer of a [StepCard].
class StepChoice {
  const StepChoice(
    this.label,
    this.onTap, {
    this.key,
    this.selected = false,
    this.literal = false,
  });

  /// The name of a language is written in that language.
  final bool literal;
  final String label;
  final VoidCallback onTap;
  final Key? key;
  final bool selected;
}

/// A question on its own color, with the answers at the bottom.
class StepCard extends StatelessWidget {
  const StepCard({
    super.key,
    required this.number,
    required this.tone,
    required this.title,
    required this.about,
    required this.choices,
    this.extra,
  });
  final int number;
  final Tone tone;

  /// Already in the language of the app.
  final String title, about;
  final List<StepChoice> choices;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Material(
    color: tone.paper,
    borderRadius: BorderRadius.circular(40),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned(
          right: -14,
          bottom: -70,
          child: ExcludeSemantics(child: GhostText('$number', 340, tone.ghost)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 30, 32, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                // Scrolls only if the letters are too big for it.
                child: SingleChildScrollView(
                  child: CardHeading(
                    title,
                    tone: tone,
                    size: 34,
                    detailSize: 15,
                    detail: about,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (extra != null) ...[extra!, const SizedBox(height: 14)],
              for (final (i, choice) in choices.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                Semantics(
                  selected: choice.selected,
                  button: true,
                  child: Material(
                    color: choice.selected ? tone.ink : Colors.transparent,
                    shape: StadiumBorder(
                      side: BorderSide(color: tone.ink, width: 1.8),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: choice.key,
                      onTap: choice.onTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 13,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                choice.literal
                                    ? choice.label
                                    : ui(context, choice.label),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: choice.selected
                                      ? tone.paper
                                      : tone.ink,
                                ),
                              ),
                            ),
                            if (choice.selected)
                              MtIcon(Icons.check, size: 18, color: tone.paper),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// [StepCard]s in as many columns as fit.
class StepGrid extends StatelessWidget {
  const StepGrid({super.key, required this.children, this.row = 420});
  final List<Widget> children;
  final double row;
  @override
  Widget build(BuildContext context) =>
      EvenGrid(
        least: 320,
        most: 3,
        row: row,
        full: true,
        children: children,
      );
}

/// The first page of version 5, before anything else and only once: how the
/// app looks. Someone who comes from another version finds what was chosen
/// there already marked; the library, the sources and the playlists are not
/// touched.
class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.settings,
    required this.onDone,
    this.returning = false,
    this.windowButtons = false,
  });
  final AppSettings settings;
  final VoidCallback onDone;

  /// There is already a library.
  final bool returning;
  final bool windowButtons;

  static const accents = [
    0xFFFF5B4A,
    0xFFFF8A1F,
    0xFFFF4F8B,
    0xFF8B5CF6,
    0xFF2F7BFF,
    0xFF1FC46A,
    0xFF12C2B0,
  ];

  Future<void> letters(double factor) async {
    for (final entry in TextSizes.design.entries) {
      await settings.updateVisual(entry.key, entry.value * factor);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final ink = Theme.of(context).colorScheme.onSurface;
      String t(String pt, String en) => uiFormat(context, pt, en);
      final source = settings.accentSource;
      final background = settings.visualChoice('background', 'solid');
      final size = TextSizes.factor(settings, 'font_body');
      final side = settings.visualBool('classic_navigation', fallback: false);
      final color = accentTone(context);
      StepChoice theme(String key, String label, ThemeMode mode) => StepChoice(
        label,
        () => settings.update(theme: mode),
        key: ValueKey('welcome.theme.$key'),
        selected: settings.mode == mode,
      );
      StepChoice page(String key, String label) => StepChoice(
        label,
        () => settings.updateVisual('background', key),
        key: ValueKey('welcome.background.$key'),
        selected: background == key,
      );
      StepChoice letter(String key, String label, double factor) => StepChoice(
        label,
        () => letters(factor),
        key: ValueKey('welcome.letters.$key'),
        selected: (size - factor).abs() < .05,
      );
      return Scaffold(
        body: Column(
          children: [
            if (windowButtons)
              SizedBox(
                height: 56,
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: DragToMoveArea(child: SizedBox.expand()),
                    ),
                    const Positioned(
                      right: 0,
                      top: 0,
                      child: WindowControls(height: 56),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('welcome'),
                padding: EdgeInsets.fromLTRB(48, windowButtons ? 8 : 48, 48, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Music Time',
                          style: TextStyle(
                            fontFamily: MtDesign.brandFont,
                            fontWeight: FontWeight.w800,
                            fontSize: 22,
                            letterSpacing: -.9,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Semantics(
                          header: true,
                          child: Text(
                            returning
                                ? t('De cara nova', 'A new look')
                                : t(
                                    'Sua biblioteca em um só lugar',
                                    'Your library in one place',
                                  ),
                            style: displayStyle(
                              MediaQuery.sizeOf(context).width < 800 ? 40 : 68,
                              color: ink,
                              height: 1.02,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          returning
                              ? t(
                                  'Escolha como o Music Time vai ficar. Sua biblioteca, playlists e histórico continuam como estavam.',
                                  'Choose how Music Time will look. Your library, playlists and history stay as they were.',
                                )
                              : t(
                                  'Escolha como o Music Time vai ficar. Depois, é só adicionar suas músicas.',
                                  'Choose how Music Time will look. Then just add your music.',
                                ),
                          style: TextStyle(fontSize: 17, color: ink),
                        ),
                        const SizedBox(height: 32),
                        StepGrid(
                          children: [
                            StepCard(
                              number: 1,
                              tone: violetTone,
                              title: t('Idioma', 'Language'),
                              about: t(
                                'De todo o aplicativo.',
                                'Of the whole app.',
                              ),
                              choices: [
                                for (final (id, label) in const [
                                  ('pt', 'Português'),
                                  ('en', 'English'),
                                ])
                                  StepChoice(
                                    label,
                                    () => settings.setLanguage(id),
                                    key: ValueKey('welcome.language.$id'),
                                    selected: settings.language == id,
                                    literal: true,
                                  ),
                              ],
                            ),
                            StepCard(
                              number: 2,
                              tone: amberTone,
                              title: t('Tema', 'Theme'),
                              about: t(
                                'Os cards coloridos são iguais nos dois.',
                                'The colored cards are the same in both.',
                              ),
                              choices: [
                                theme('system', 'Sistema', ThemeMode.system),
                                theme('light', 'Claro', ThemeMode.light),
                                theme('dark', 'Escuro', ThemeMode.dark),
                              ],
                            ),
                            StepCard(
                              number: 3,
                              tone: color,
                              title: t('Cor de destaque', 'Accent color'),
                              about: t(
                                'Este card já mostra a cor escolhida.',
                                'This card already shows the chosen color.',
                              ),
                              extra: Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  for (final value in accents)
                                    Tooltip(
                                      message: ui(
                                        context,
                                        AppSettings.accents[value]!,
                                      ),
                                      child: Semantics(
                                        button: true,
                                        selected: settings.accent == value,
                                        child: InkWell(
                                          key: ValueKey(
                                            'welcome.accent.${value.toRadixString(16)}',
                                          ),
                                          customBorder: const CircleBorder(),
                                          onTap: () async {
                                            if (source != 'cover') {
                                              await settings.setAccentSource(
                                                'manual',
                                              );
                                            }
                                            await settings.update(color: value);
                                          },
                                          child: Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: Color(value),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: color.ink,
                                                width: settings.accent == value
                                                    ? 4
                                                    : 1.4,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              choices: [
                                StepChoice(
                                  t(
                                    'Acompanhar a capa que toca',
                                    'Follow the cover playing',
                                  ),
                                  () => settings.setAccentSource('cover'),
                                  key: const ValueKey('welcome.accent.cover'),
                                  selected: source == 'cover',
                                ),
                                StepChoice(
                                  t('Sempre a mesma', 'Always the same'),
                                  () => settings.setAccentSource('manual'),
                                  key: const ValueKey('welcome.accent.manual'),
                                  selected: source != 'cover',
                                ),
                              ],
                            ),
                            StepCard(
                              number: 4,
                              tone: tealTone,
                              title: t('Fundo das páginas', 'Page background'),
                              about: t(
                                'O que fica atrás dos cards.',
                                'What stays behind the cards.',
                              ),
                              choices: [
                                page('solid', 'Cor lisa'),
                                page('cover', 'Cores da capa'),
                                page('blur', 'Capa desfocada'),
                              ],
                            ),
                            StepCard(
                              number: 5,
                              tone: roseTone,
                              title: t('Tamanho das letras', 'Text size'),
                              about: t(
                                'Vale na hora, em todas as telas.',
                                'Applies at once, on every screen.',
                              ),
                              choices: [
                                letter('small', t('Pequeno', 'Small'), .9),
                                letter('normal', 'Normal', 1),
                                letter('large', t('Grande', 'Large'), 1.15),
                              ],
                            ),
                            StepCard(
                              number: 6,
                              tone: blueTone,
                              title: t('Navegação', 'Navigation'),
                              about: t(
                                'O novo visual foi desenhado para a barra no topo.',
                                'The new look was designed for the top bar.',
                              ),
                              choices: [
                                StepChoice(
                                  t('Barra no topo', 'Top bar'),
                                  () => settings.updateVisual(
                                    'classic_navigation',
                                    false,
                                  ),
                                  key: const ValueKey('welcome.navigation.top'),
                                  selected: !side,
                                ),
                                StepChoice(
                                  t('Menu lateral', 'Side menu'),
                                  () => settings.updateVisual(
                                    'classic_navigation',
                                    true,
                                  ),
                                  key: const ValueKey('welcome.navigation.side'),
                                  selected: side,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 16, 48, 28),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 20,
                runSpacing: 12,
                children: [
                  Text(
                    t(
                      'Tudo pode mudar depois, em Configurações.',
                      'You can change it all later, in Settings.',
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('welcome.done'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 54),
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                    ),
                    onPressed: onDone,
                    icon: MtIcon(
                      Icons.play_arrow,
                      size: 20,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                    label: Text(
                      t('Começar', 'Start'),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Shows [WelcomePage] until it is answered once.
class WelcomeGate extends StatefulWidget {
  const WelcomeGate({
    super.key,
    required this.settings,
    required this.child,
    this.returning = false,
    this.windowButtons = false,
  });
  final AppSettings settings;
  final Widget child;
  final bool returning, windowButtons;

  /// The look the person already saw. It goes up when the design changes so
  /// much that it asks to be chosen again.
  static const design = 5;
  static const preference = 'design_version';
  static bool pending(AppSettings settings) =>
      (settings.preferences.getInt(preference) ?? 0) < design;

  @override
  State<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<WelcomeGate> {
  late bool asking = WelcomeGate.pending(widget.settings);

  @override
  Widget build(BuildContext context) => asking
      ? WelcomePage(
          settings: widget.settings,
          returning: widget.returning,
          windowButtons: widget.windowButtons,
          onDone: () async {
            await widget.settings.preferences.setInt(
              WelcomeGate.preference,
              WelcomeGate.design,
            );
            if (mounted) setState(() => asking = false);
          },
        )
      : widget.child;
}

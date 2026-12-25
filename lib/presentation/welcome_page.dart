import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'palette.dart';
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

/// What the welcome page changes, to give it back.
class LookSnapshot {
  LookSnapshot._(this.mode, this.accent, this.language, this.visual);
  final ThemeMode mode;
  final int accent;
  final String language;
  final Map<String, Object?> visual;

  static final _keys = {
    'accent_source',
    'system_accent',
    'background',
    'classic_navigation',
    PaletteScope.preference,
    ...TextSizes.design.keys,
  };

  factory LookSnapshot.of(AppSettings settings) => LookSnapshot._(
    settings.mode,
    settings.accent,
    settings.language,
    {for (final key in _keys) key: settings.preferences.get('visual.$key')},
  );

  Future<void> restore(AppSettings settings) async {
    if (settings.mode != mode || settings.accent != accent) {
      await settings.update(theme: mode, color: accent);
    }
    if (settings.language != language) await settings.setLanguage(language);
    final gone = <String>{};
    for (final MapEntry(:key, :value) in visual.entries) {
      if (settings.preferences.get('visual.$key') == value) continue;
      if (value == null) {
        gone.add(key);
      } else {
        await settings.updateVisual(key, value);
      }
    }
    if (gone.isNotEmpty) await settings.resetVisualKeys(gone);
  }
}

/// How the app looks, one question at a time, with a small copy of the app
/// that shows each answer at once. Before anything else, and only once;
/// Settings opens it again when the person asks ([again]).
///
/// Someone who comes from another version finds what was chosen there already
/// marked; the library, the sources and the playlists are not touched.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    required this.settings,
    required this.onDone,
    this.returning = false,
    this.windowButtons = false,
    this.again = false,
  });
  final AppSettings settings;
  final VoidCallback onDone;

  /// There is already a library.
  final bool returning;
  final bool windowButtons, again;

  static const accents = [
    0xFFFF5B4A,
    0xFFFF8A1F,
    0xFFFF4F8B,
    0xFF8B5CF6,
    0xFF2F7BFF,
    0xFF5573FD,
    0xFF1FC46A,
    0xFF12C2B0,
  ];

  /// Opens the steps over the app; the music goes on.
  static Future<void> redo(BuildContext context, AppSettings settings) =>
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => WelcomePage(
            settings: settings,
            windowButtons: WelcomeGate.ownsWindow,
            again: true,
            onDone: () => Navigator.of(context).pop(),
          ),
        ),
      );

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  static const steps = 5;
  /// Taken when it opens: skipping goes back to it.
  late final LookSnapshot before;
  int step = 0;
  bool leaving = false;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    before = LookSnapshot.of(widget.settings);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void go(int next) {
    if (next < 0 || next >= steps) return;
    setState(() => step = next);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> leave() async {
    if (leaving) return;
    leaving = true;
    await before.restore(widget.settings);
    if (mounted) widget.onDone();
  }

  String t(String pt, String en) => uiFormat(context, pt, en);

  List<String> get names => [
    t('Idioma', 'Language'),
    t('Tema e fundo', 'Theme and background'),
    t('Cor de destaque', 'Accent color'),
    t('Dar um tchan?', 'Make it pop?'),
    t('Letras e navegação', 'Text and navigation'),
  ];

  Tone toneOf(int step) => switch (step) {
    0 => violetTone,
    1 => amberTone,
    2 => accentTone(context),
    3 => nightTone(context),
    _ => tealTone,
  };

  Widget pill(
    Tone tone,
    String key,
    String label,
    bool selected,
    VoidCallback onTap,
  ) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? tone.ink : Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: tone.ink, width: 2)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('welcome.$key'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: selected ? tone.paper : tone.ink,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 10),
                  MtIcon(Icons.check, size: 18, color: tone.paper),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget group(Tone tone, String? name, List<Widget> choices) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name != null) ...[
          Text(
            name,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: tone.ink,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: choices),
      ],
    ),
  );

  Future<void> letters(double factor) async {
    for (final entry in TextSizes.design.entries) {
      await widget.settings.updateVisual(entry.key, entry.value * factor);
    }
  }

  List<Widget> answers(int step, Tone tone) {
    final settings = widget.settings;
    switch (step) {
      case 0:
        return [
          group(tone, t('Escolha um', 'Choose one'), [
            for (final (id, label) in const [
              ('pt', 'Português'),
              ('en', 'English'),
            ])
              pill(
                tone,
                'language.$id',
                label,
                settings.language == id,
                () => settings.setLanguage(id),
              ),
          ]),
        ];
      case 1:
        final background = settings.visualChoice('background', 'solid');
        return [
          group(tone, t('Tema', 'Theme'), [
            for (final (key, label, mode) in [
              ('system', t('Sistema', 'System'), ThemeMode.system),
              ('light', t('Claro', 'Light'), ThemeMode.light),
              ('dark', t('Escuro', 'Dark'), ThemeMode.dark),
            ])
              pill(
                tone,
                'theme.$key',
                label,
                settings.mode == mode,
                () => settings.update(theme: mode),
              ),
          ]),
          group(tone, t('Fundo das páginas', 'Page background'), [
            for (final (key, label) in [
              ('solid', t('Cor lisa', 'Plain color')),
              ('cover', t('Cores da capa', 'Cover colors')),
              ('blur', t('Capa desfocada', 'Blurred cover')),
            ])
              pill(
                tone,
                'background.$key',
                label,
                background == key,
                () => settings.updateVisual('background', key),
              ),
          ]),
        ];
      case 2:
        final cover = settings.accentSource == 'cover';
        return [
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final value in WelcomePage.accents)
                  Tooltip(
                    message: ui(context, AppSettings.accents[value]!),
                    child: Semantics(
                      button: true,
                      selected: settings.accent == value,
                      label: ui(context, AppSettings.accents[value]!),
                      child: InkWell(
                        key: ValueKey(
                          'welcome.accent.${value.toRadixString(16)}',
                        ),
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          if (!cover) await settings.setAccentSource('manual');
                          await settings.update(color: value);
                        },
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Color(value),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tone.ink,
                              width: settings.accent == value ? 5 : 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          group(tone, null, [
            pill(
              tone,
              'accent.manual',
              t('Sempre a mesma', 'Always the same'),
              !cover,
              () => settings.setAccentSource('manual'),
            ),
            pill(
              tone,
              'accent.cover',
              t('Acompanhar a capa', 'Follow the cover'),
              cover,
              () => settings.setAccentSource('cover'),
            ),
          ]),
        ];
      case 3:
        final on = PaletteScope.colorful(settings);
        final accent = Color(settings.effectiveAccent);
        return [
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: LayoutBuilder(
              builder: (context, box) {
                final yes = _PopChoice(
                  id: 'on',
                  tone: tone,
                  selected: on,
                  label: t('Sim, todas as cores', 'Yes, all the colors'),
                  colors: Palette.sample(null, accent),
                  onTap: () =>
                      settings.updateVisual(PaletteScope.preference, true),
                );
                final no = _PopChoice(
                  id: 'off',
                  tone: tone,
                  selected: !on,
                  label: t('Não, só o destaque', 'No, only the accent'),
                  colors: Palette.sample(accent, accent),
                  onTap: () =>
                      settings.updateVisual(PaletteScope.preference, false),
                );
                return box.maxWidth < 440
                    ? Column(children: [yes, const SizedBox(height: 14), no])
                    : Row(
                        children: [
                          Expanded(child: yes),
                          const SizedBox(width: 14),
                          Expanded(child: no),
                        ],
                      );
              },
            ),
          ),
        ];
      default:
        final size = TextSizes.factor(settings, 'font_body');
        final side = settings.visualBool('classic_navigation', fallback: false);
        return [
          group(tone, t('Tamanho das letras', 'Text size'), [
            for (final (key, label, factor) in [
              ('small', t('Pequeno', 'Small'), .9),
              ('normal', 'Normal', 1.0),
              ('large', t('Grande', 'Large'), 1.15),
            ])
              pill(
                tone,
                'letters.$key',
                label,
                (size - factor).abs() < .05,
                () => letters(factor),
              ),
          ]),
          group(tone, t('Navegação', 'Navigation'), [
            for (final (key, label, value) in [
              ('top', t('Barra no topo', 'Top bar'), false),
              ('side', t('Menu lateral', 'Side menu'), true),
            ])
              pill(
                tone,
                'navigation.$key',
                label,
                side == value,
                () => settings.updateVisual('classic_navigation', value),
              ),
          ]),
        ];
    }
  }

  String about(int step) => switch (step) {
    0 => widget.again
        ? t('De todo o aplicativo.', 'Of the whole app.')
        : widget.returning
        ? t(
            'Escolha como o Music Time vai ficar. Sua biblioteca, playlists e histórico continuam como estavam.',
            'Choose how Music Time will look. Your library, playlists and history stay as they were.',
          )
        : t(
            'Escolha como o Music Time vai ficar. Depois, é só adicionar suas músicas.',
            'Choose how Music Time will look. Then just add your music.',
          ),
    1 => t(
      'O que fica atrás dos cards, em todas as páginas.',
      'What stays behind the cards, on every page.',
    ),
    2 => t(
      'Usada nos botões, nos cards principais e no que está tocando.',
      'Used on buttons, main cards and what is playing.',
    ),
    3 => t(
      'Uma cor para cada card ou só tons da cor de destaque. As capas não mudam.',
      'One color for each card, or only shades of the accent. Covers stay the same.',
    ),
    _ => t(
      'Vale na hora, em todas as telas.',
      'Applies at once, on every screen.',
    ),
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final ink = colors.onSurface;
      final tone = toneOf(step), names = this.names;
      final screen = size.biggest;
      final wide = screen.width >= 900 && screen.height >= 560;
      final edge = screen.width < 700 ? 16.0 : 40.0;
      final last = step == steps - 1;
      final question = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t('Etapa ${step + 1} de $steps', 'Step ${step + 1} of $steps'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: tone.ink,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              names[step],
              key: const ValueKey('welcome.title'),
              style: displayStyle(wide ? 64 : 40, color: tone.ink, height: 1.02),
            ),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              about(step),
              style: TextStyle(fontSize: 18, height: 1.45, color: tone.ink),
            ),
          ),
          ...answers(step, tone),
        ],
      );
      final inset = EdgeInsets.symmetric(horizontal: edge < 40 ? 16 : 34);
      Widget label(String text) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16),
      );
      final back = OutlinedButton(
        key: const ValueKey('welcome.back'),
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(0, 56),
          padding: inset,
          side: BorderSide(color: ink, width: 1.5),
          shape: const StadiumBorder(),
        ),
        onPressed: () => go(step - 1),
        child: label(t('Voltar', 'Back')),
      );
      final next = FilledButton(
        key: ValueKey(last ? 'welcome.done' : 'welcome.next'),
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: colors.surface,
          minimumSize: const Size(0, 56),
          padding: inset,
          shape: const StadiumBorder(),
        ),
        onPressed: last ? widget.onDone : () => go(step + 1),
        child: label(
          !last
              ? t('Continuar', 'Continue')
              : widget.again
              ? t('Concluir', 'Finish')
              : t('Começar', 'Start'),
        ),
      );
      return Scaffold(
        body: Column(
          children: [
            if (widget.windowButtons)
              const SizedBox(
                height: 48,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DragToMoveArea(child: SizedBox.expand()),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: WindowControls(height: 48),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                edge,
                widget.windowButtons ? 4 : 20,
                edge,
                12,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 20,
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
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < steps; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Semantics(
                              button: true,
                              selected: i == step,
                              label: names[i],
                              child: InkWell(
                                key: ValueKey('welcome.step.$i'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => go(i),
                                child: SizedBox(
                                  width: i == step ? 64 : 34,
                                  height: 44,
                                  child: Center(
                                    child: Container(
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: i <= step
                                            ? ink
                                            : colors.outlineVariant,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    TextButton(
                      key: const ValueKey('welcome.skip'),
                      style: TextButton.styleFrom(
                        foregroundColor: ink,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: leave,
                      child: Text(
                        widget.again
                            ? t('Sair sem mudar', 'Leave without changing')
                            : widget.returning
                            ? t('Pular e manter como está', 'Skip and keep it as it is')
                            : t('Pular e usar o padrão', 'Skip and use the defaults'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: edge),
                child: Material(
                  key: const ValueKey('welcome'),
                  color: tone.paper,
                  borderRadius: BorderRadius.circular(wide ? 48 : 32),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      children: [
                        Positioned(
                          left: -26,
                          bottom: -box.maxHeight * .32,
                          child: ExcludeSemantics(
                            child: GhostText(
                              '${step + 1}',
                              box.maxHeight * .9,
                              tone.ghost,
                            ),
                          ),
                        ),
                        SingleChildScrollView(
                          controller: scroll,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                              minWidth: box.maxWidth,
                            ),
                            child: Padding(
                              padding: wide
                                  ? const EdgeInsets.fromLTRB(56, 40, 48, 40)
                                  : const EdgeInsets.all(24),
                              child: wide
                                  ? Row(
                                      children: [
                                        Expanded(child: question),
                                        const SizedBox(width: 48),
                                        Expanded(
                                          child: _LookPreview(
                                            settings: widget.settings,
                                            height: math
                                                .min(520, box.maxHeight - 80)
                                                .toDouble(),
                                          ),
                                        ),
                                      ],
                                    )
                                  : question,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 16, edge, 24),
              child: Row(
                children: screen.width < 700
                    ? [
                        if (step > 0) ...[
                          Expanded(child: back),
                          const SizedBox(width: 12),
                        ],
                        Expanded(child: next),
                      ]
                    : [
                        if (step > 0) back,
                        Expanded(
                          child: screen.width < 900
                              ? const SizedBox()
                              : Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    t(
                                      'Tudo pode mudar depois, em Configurações.',
                                      'You can change it all later, in Settings.',
                                    ),
                                    textAlign: TextAlign.end,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                        ),
                        next,
                      ],
              ),
            ),
          ],
        ),
      );
    },
  ),
  );
}

/// One of the two ways to color the cards, with a sample of it.
class _PopChoice extends StatelessWidget {
  const _PopChoice({
    required this.id,
    required this.tone,
    required this.selected,
    required this.label,
    required this.colors,
    required this.onTap,
  });
  final String id, label;
  final Tone tone;
  final bool selected;

  /// The accent and four cards.
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget block(Color color) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const SizedBox.expand(),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? tone.ink : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(32),
          side: BorderSide(
            color: selected ? tone.ink : const Color(0xff8c8577),
            width: 3,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('welcome.pop.$id'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 116,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: mtPaper,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      block(colors[0]),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  block(colors[1]),
                                  const SizedBox(width: 6),
                                  block(colors[2]),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Row(
                                children: [
                                  block(colors[3]),
                                  const SizedBox(width: 6),
                                  block(colors[4]),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: selected ? tone.paper : tone.ink,
                          ),
                        ),
                      ),
                      if (selected)
                        MtIcon(Icons.check, size: 18, color: tone.paper),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of the app with the choices of now. It reads nothing of
/// the library.
class _LookPreview extends StatelessWidget {
  const _LookPreview({required this.settings, required this.height});
  final AppSettings settings;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    String t(String pt, String en) => uiFormat(context, pt, en);
    final paper = theme.scaffoldBackgroundColor;
    final dark = theme.brightness == Brightness.dark;
    final accent = accentTone(context);
    final side = settings.visualBool('classic_navigation', fallback: false);
    const red = Color(0xffc93f35),
        sand = Color(0xffffd2a1),
        wine = Color(0xff6e2236);
    Color mix(Color other, double k) => Color.lerp(paper, other, k)!;
    final back = switch (settings.visualChoice('background', 'solid')) {
      'cover' => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [mix(red, .34), paper, mix(sand, dark ? .24 : .6)],
      ),
      'blur' => LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          mix(sand, dark ? .4 : .8),
          mix(red, dark ? .3 : .34),
          mix(wine, dark ? .7 : .4),
        ],
      ),
      _ => null,
    };
    final pages = [
      t('Início', 'Home'),
      t('Descobrir', 'Discover'),
      t('Biblioteca', 'Library'),
      'Playlists',
    ];
    Widget page(int i) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: i == 0 ? accent.paper : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        pages[i],
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: i == 0 ? accent.ink : colors.onSurface,
        ),
      ),
    );
    Widget card(Tone tone, String name, String number) => Expanded(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tone.paper,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Stack(
          children: [
            Positioned(
              right: 8,
              bottom: -14,
              child: GhostText(number, 84, tone.ghost),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: displayStyle(20, color: tone.ink, height: 1.05),
              ),
            ),
            const SizedBox.expand(),
          ],
        ),
      ),
    );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('Sua música, em todo lugar', 'Your music, everywhere'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayStyle(28, color: colors.onSurface, height: 1.05),
          ),
          const SizedBox(height: 14),
          Expanded(
            flex: 5,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: accent.paper,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: const CustomPaint(painter: _SamplePainter()),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'First Light',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: displayStyle(
                            28,
                            color: accent.ink,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Northbound · 2018',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: accent.ink),
                        ),
                      ],
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final row in [
            [
              card(violetTone, t('Álbuns', 'Albums'), '32'),
              card(amberTone, t('Anos', 'Years'), '64'),
            ],
            [
              card(tealTone, t('Artistas', 'Artists'), '9'),
              card(roseTone, t('Favoritas', 'Favorites'), '95'),
            ],
          ]) ...[
            const SizedBox(height: 12),
            Expanded(
              flex: 4,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: row,
              ),
            ),
          ],
        ],
      ),
    );
    return ExcludeSemantics(
      child: Container(
        key: const ValueKey('welcome.preview'),
        height: math.max(300, height),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: paper,
          gradient: back,
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [
            BoxShadow(
              color: Color(0x47000000),
              blurRadius: 60,
              offset: Offset(0, 24),
            ),
          ],
        ),
        child: side
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 124,
                    color: theme.cardColor,
                    padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [for (var i = 0; i < pages.length; i++) page(i)],
                    ),
                  ),
                  Expanded(child: content),
                ],
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < pages.length; i++) page(i),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: content),
                ],
              ),
      ),
    );
  }
}

/// The cover of a made up album.
class _SamplePainter extends CustomPainter {
  const _SamplePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xffc93f35));
    canvas.drawCircle(
      Offset(w * .71, h * .33),
      w * .22,
      Paint()..color = const Color(0xffffd2a1),
    );
    void hill(double left, double top, double right, Color color) =>
        canvas.drawPath(
          Path()
            ..moveTo(0, h * left)
            ..quadraticBezierTo(w * .27, h * top, w * .55, h * (top + .2))
            ..quadraticBezierTo(w * .8, h * (top + .38), w, h * right)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          Paint()..color = color,
        );
    hill(.73, .46, .56, const Color(0xff6e2236));
    hill(.87, .66, .79, const Color(0xff26132b));
  }

  @override
  bool shouldRepaint(_SamplePainter old) => false;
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

  /// The app draws the buttons of the window.
  static bool ownsWindow = false;
  static bool pending(AppSettings settings) =>
      (settings.preferences.getInt(preference) ?? 0) < design;

  @override
  State<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<WelcomeGate> {
  late bool asking = WelcomeGate.pending(widget.settings);

  @override
  void initState() {
    super.initState();
    WelcomeGate.ownsWindow = widget.windowButtons;
  }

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

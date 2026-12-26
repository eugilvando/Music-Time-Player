import 'page_scrollbar.dart';
import 'vivid_dialog.dart';
import '../library/playlist_folder.dart';
import '../persistence/auto_backup.dart';
import 'playlist_folder_panel.dart';
import '../platform/output_equalizer.dart';
import 'leveling_settings.dart';
import 'playback_transition_settings.dart';
import 'system_card.dart';
import 'design_icon.dart';
import 'icon_settings.dart';
import 'about_page.dart';
import 'own_cloud_switch.dart';
import 'sidebar_settings.dart';
import 'artist_selection_settings.dart';
import 'storage_settings.dart';
import 'artwork_storage_settings.dart';
import 'source_visibility_settings.dart';
import 'settings_controls.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../application/app_update.dart' show AppUpdate;
import '../application/update_check.dart' show UpdateWatch;
import '../library/mix_exclusions.dart';
import 'mix_exclusions_panel.dart';
import 'source_health_panel.dart';
import 'whats_new.dart';

import 'settings_card.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

import '../settings/app_settings.dart';
import '../sources/provider_connections.dart';
import '../domain/track.dart';
import '../offline/download_manager.dart';
import 'sources_dialog.dart';
import 'media_indicators.dart';
import 'now_playing_artwork.dart';
import 'now_playing_page.dart';
import 'downloads_page.dart';
import 'appearance_previews.dart';
import 'text_sizes.dart';
import '../application/player_controller.dart';
import 'equalizer_panel.dart';
import 'data_settings.dart';
import 'player_bar_organizer.dart';
import '../settings/player_bar_layout.dart' show restoreBar;
import 'playback_shortcuts.dart';
import 'global_hotkey_settings.dart';
import 'collection_summary.dart';
import 'library_maintenance.dart';
import 'palette.dart';
import 'welcome_page.dart';
import 'cleanup_panel.dart';
import 'data_folder_settings.dart';
import 'sleep_timer_control.dart';

enum SettingsCategory {
  appearance('Aparência', Icons.palette_outlined),
  interface('Interface e player', Icons.dashboard_customize_outlined),
  playback('Reprodução e áudio', Icons.graphic_eq),
  library('Fontes e biblioteca', Icons.library_music_outlined),
  storage('Armazenamento', Icons.storage_outlined),
  integrations('Integrações', Icons.extension_outlined),
  system('Sistema', Icons.tune),
  about('Sobre', Icons.info_outline);

  const SettingsCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.onAddFiles,
    required this.trackCount,
    this.onAddFolder,
    this.providers,
    this.onImported,
    this.onRelink,
    this.previewTrack,
    this.onOpenDownloads,
    this.downloads,
    this.localSources,
    this.onCustomizeHome,
    this.controller,
    this.outputEqualizer,
    this.onBackup,
    this.onRestore,
    this.onReset,
    this.canOptimizeArtwork,
    this.playlistFolder,
    this.autoBackup,
    this.onRestoreKept,
    this.initialCategory = SettingsCategory.appearance,
    this.initialSection = '',
    this.updates,
    this.update,
    this.onInstall,
    this.report,
  });

  final UpdateWatch? updates;
  final AppUpdate? update;
  final Future<void> Function()? onInstall;
  final Future<String> Function(String version)? report;

  /// The card to show first, by its title.
  final String initialSection;
  final PlaylistFolder? playlistFolder;
  final AutoBackup? autoBackup;
  final Future<void> Function(File file)? onRestoreKept;
  final SettingsCategory initialCategory;
  final PlayerController? controller;
  final OutputEqualizer? outputEqualizer;
  final bool Function()? canOptimizeArtwork;
  final Future<void> Function()? onBackup, onRestore, onReset;
  final VoidCallback? onCustomizeHome;
  final Widget? localSources;
  final AppSettings settings;
  final VoidCallback onAddFiles;
  final VoidCallback? onAddFolder, onImported;
  final Future<void> Function(Future<void> Function())? onRelink;
  final ProviderConnections? providers;
  final Track? previewTrack;
  final VoidCallback? onOpenDownloads;
  final DownloadManager? downloads;
  final int trackCount;

  static const pages = <SettingsCategory, List<String>>{
    SettingsCategory.appearance: [
      'Idioma',
      'Tema e cores',
      'Capas e fundo',
      'Ícones',
      'Tipografia',
    ],
    SettingsCategory.interface: [
      'Navegação e início',
      'Barra de reprodução',
      'Tocando agora',
      'Letras',
      'Movimento e transparência',
    ],
    SettingsCategory.playback: [
      'Equalizador',
      'Igualar o volume',
      'Passagem entre faixas',
      'Play contínuo',
      'Mixes e rádios',
      'Fora dos mixes e rádios',
      'Timer para dormir',
      'Estabilidade do áudio',
    ],
    SettingsCategory.library: [
      'Fontes conectadas',
      'Disponibilidade das fontes',
      'Sincronização automática',
      'Exibição da biblioteca',
      'Pasta de playlists',
      'Manutenção da biblioteca',
      'Nuvem com ID próprio',
    ],
    SettingsCategory.storage: [
      'Downloads e cache',
      'Cache e pré-carregamento',
      'Espaço usado',
      'Limpeza',
    ],
    SettingsCategory.integrations: [
      'Dados da internet',
      'Recomendações e histórico',
      'ListenBrainz',
      'Last.fm',
    ],
    SettingsCategory.system: [
      'Com o sistema',
      'Janela e bandeja',
      'Atalhos de teclado',
      'Configuração inicial',
      'Pasta dos dados',
      'Backup e restauração',
    ],
    SettingsCategory.about: ['Sobre'],
  };
  static const searchTerms = <String, String>{
    'Configuração inicial':
        'welcome boas-vindas setup steps etapas refazer redo aparência look começar primeira vez',
    'Tema e cores': 'make it pop dar um tchan monocromático monochrome colorido colorful menos cores theme colors accent destaque windows claro escuro dark light',
    'Ícones': 'icons solar phosphor material filled outlined contorno preenchido pacote',
    'Idioma': 'language idioma português english inglês',
    'Tipografia': 'font text texto fontes tamanho size primária secundária títulos titles',
    'Movimento e transparência':
        'animation accessibility acessibilidade reduce motion animações transparency transparente desfoque blur vidro glass',
    'Barra de reprodução':
        'barra do player bar style estilo aparência flutuante compacta cartão destaque minimalista floating compact card minimal predefinido preset organize order controls separator volume ordem controles separador fila queue tamanho size bloco blocos block música controles progresso som painéis capa favorita artista álbum volume timer letra transparente transparency',
    'Com o sistema':
        'windows ubuntu linux macos start startup iniciar abrir ligar boot autostart default player padrão associar arquivos files bandeja tray',
    'Janela e bandeja': 'window tray close minimize fechar minimizar',
    'Atalhos de teclado': 'keyboard shortcuts keys teclas espaço space global globais atalhos hotkeys ctrl',
    'Navegação e início': 'home início página inicial cartões cards seções sections menu lateral clássico classic sidebar navigation navegação organizar organize groups grupos ordem order',
    'Exibição da biblioteca':
        'offline only modo offline disponível available disponibilidade sem internet group merge artists albums agrupar artistas álbuns mostrar ocultar fontes sources visibility bibliotecas',
    'Tocando agora':
        'now playing model style classic vinyl minimal cover lyrics modelo capa letras tamanho size formato posição shape position',
    'Capas e fundo':
        'artwork cover background blur gradient capa fundo desfoque degradê cores colors intensidade',
    'Letras': 'lyrics font scroll spacing letras rolagem espaçamento apresentação',
    'Mixes e rádios': 'mix radio rádio artist artista seleção selection',
    'Fora dos mixes e rádios': 'mix radio rádio exclude block bloquear excluir não usar esconder leave out',
    'Estabilidade do áudio':
        'stutter engasgo cortes dropout buffer travando falhas áudio audio',
    'Igualar o volume':
        'volume loudness normalize replaygain r128 normalizar nivelar altura level equal',
    'Passagem entre faixas':
        'gapless sem pausa silêncio pause crossfade transition transição fade mix duração duration smart',
    'Play contínuo':
        'continuous smart flow queue fluxo inteligente fila contínua autoplay',
    'Timer para dormir': 'sleep timer dormir pausar pause desligar',
    'Equalizador': 'equalizer eq áudio audio preset autoeq ganho gain pré-amplificação preamp volume caixas speakers fone headphones graves bass',
    'Manutenção da biblioteca':
        'maintenance repair health converted convert opus mp3 flac relink moved missing duplicates format plays reparar saúde convertidos conversão formato movidos duplicadas repetidas parecidas ausentes não encontradas capa artwork tags csv export exportar catálogo catalog rebuild search index busca refazer reconstruir relatório resumo report sync arquivar fonte archive verificar check',
    'Sincronização automática':
        'auto sync sincronizar sincronização automática intervalo nuvem cloud pasta folder',
    'Pasta de playlists':
        'playlists folder m3u8 onedrive symfonium sync pasta capas covers celular phone',
    'Fontes conectadas':
        'sources onedrive google drive webdav jellyfin emby smb pasta folder nuvem cloud sincronizar sync fonte reparar',
    'Nuvem com ID próprio':
        'advanced avançado onedrive google drive cloud client id oauth',
    'Cache e pré-carregamento':
        'cache automático preload prefetch limit gb pré-carregamento limite fila queue automático automatic',
    'Limpeza':
        'clear cache photos incomplete downloads limpar fotos incompletos optimize artwork capas compactar banco database otimizar diagnóstico diagnostic',
    'Espaço usado':
        'storage space size used tamanho espaço ocupado armazenamento cache',
    'Downloads e cache':
        'offline disk storage space occupied downloads baixados permanentes arquivos espaço ocupação armazenamento overview visão geral',
    'Dados da internet':
        'online local only lyrics lrclib letras biography biografias photos fotos artist artistas theaudiodb musicbrainz genres gêneros metadata metadados tags',
    'Last.fm': 'scrobble keys account import queue pro export índices chaves conta fila importar exportar',
    'Recomendações e histórico':
        'symfonium players history plays reproduções contagem juntar listenbrainz last.fm priority prioridade priorizar recommendations recomendações local offline',
    'ListenBrainz': 'token scrobble favorites favoritos import importar',
    'Disponibilidade das fontes':
        'server down offline network availability servidor fora do ar rede conexão modo offline automático aviso',
    'Pasta dos dados':
        'data folder database appdata roaming pasta banco dados abrir localizar',
    'Backup e restauração': 'export restore reset restart exportar restaurar redefinir começar novamente',
    'Sobre': 'about version versão update atualização licenças pesquisa survey opinião relato report novidades news',
  };

  /// Sections whose category, name or keywords contain [query].
  static List<(SettingsCategory, String)> matches(
    String query, [
    String Function(String)? translate,
  ]) {
    final q = query.toLowerCase().trim();
    final label = translate ?? (value) => value;
    return [
      for (final entry in pages.entries)
        for (final page in entry.value)
          if (' ${label(entry.key.label)} ${label(page)} $page ${entry.key.label} ${searchTerms[page] ?? ''} '
              .toLowerCase()
              .contains(q))
            (entry.key, page),
    ];
  }

  /// The section card that shows [page] inside [category].
  static String sectionTitle(SettingsCategory category, String page) => page;

  /// Pages shown inside the library maintenance screen, not in the main list.
  static const maintenancePages = {'Manutenção da biblioteca'};

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late SettingsCategory category = widget.initialCategory;
  String subpage = '', search = '';
  bool maintenance = false;
  final searchController = TextEditingController();
  final sectionKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    if (widget.initialSection.isNotEmpty) {
      _known = true;
      showSection();
    } else if (!_known) {
      _parts = 1;
      more();
    }
  }

  /// The first time, letters and drawings are prepared, and a whole category
  /// at once held the window. It comes in pieces, one in each frame.
  static bool _known = false;
  int? _parts;
  void more() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _parts == null) return;
    setState(() {
      _parts = _parts! * 2 + 1;
      if (_parts! > 20) {
        _parts = null;
        _known = true;
      }
    });
    if (_parts != null) more();
  });

  void showSection() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = sectionKeys[widget.initialSection]?.currentContext;
    if (mounted && target != null) Scrollable.ensureVisible(target);
  });
  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void navigate(SettingsCategory next, [String page = '']) {
    setState(() {
      category = next;
      _parts = null;
      subpage = page;
      maintenance =
          next == SettingsCategory.library &&
          SettingsPage.maintenancePages.contains(page);
      search = '';
      searchController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final title = SettingsPage.sectionTitle(next, page);
      final target = sectionKeys[title]?.currentContext;
      if (target != null && mounted) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  String get activePage =>
      SettingsPage.pages[category]!.contains(subpage) ? subpage : SettingsPage.pages[category]!.first;
  Widget pageList(
    List<Widget> children, {
    bool boxed = true,
    bool opening = true,
  }) =>
      SingleChildScrollView(
    key: ValueKey('settings.content.${category.name}.$activePage'),
    padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
    child: Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: boxed ? contentMaxWidth : double.infinity,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (opening) ...[banner(), const SizedBox(height: 20)],
            ...switch (_parts) {
              final parts? => children.take(parts),
              null => children,
            },
          ],
        ),
      ),
    ),
  );

  Tone toneOf(SettingsCategory item) => switch (item) {
    SettingsCategory.appearance => accentTone(context),
    SettingsCategory.interface => violetTone,
    SettingsCategory.playback => tealTone,
    SettingsCategory.library => amberTone,
    SettingsCategory.storage => blueTone,
    SettingsCategory.integrations => roseTone,
    SettingsCategory.system => limeTone,
    SettingsCategory.about => clayTone,
  };

  String about(SettingsCategory item) => switch (item) {
    SettingsCategory.appearance => uiFormat(
      context,
      'Idioma, tema, cores, capas, ícones e letras',
      'Language, theme, colors, covers, icons and type',
    ),
    SettingsCategory.interface => uiFormat(
      context,
      'Navegação, barra de reprodução, Tocando agora e biblioteca',
      'Navigation, playback bar, Now playing and library',
    ),
    SettingsCategory.playback => uiFormat(
      context,
      'Equalizador, volume, passagem entre faixas, Play contínuo e mixes',
      'Equalizer, volume, passage between tracks, Continuous play and mixes',
    ),
    SettingsCategory.library => uiFormat(
      context,
      'De onde vêm as músicas e as playlists',
      'Where the music and the playlists come from',
    ),
    SettingsCategory.storage => uiFormat(
      context,
      'Downloads, cache, espaço usado e limpeza',
      'Downloads, cache, space in use and cleanup',
    ),
    SettingsCategory.integrations => uiFormat(
      context,
      'Letras, fotos, recomendações, ListenBrainz e Last.fm',
      'Lyrics, photos, recommendations, ListenBrainz and Last.fm',
    ),
    SettingsCategory.system => uiFormat(
      context,
      '${SystemCard.name}, janela, atalhos, pasta dos dados e backup',
      '${SystemCard.name}, window, shortcuts, data folder and backup',
    ),
    SettingsCategory.about => uiFormat(
      context,
      'Versão, atualizações e licenças',
      'Version, updates and licenses',
    ),
  };

  /// The colored opening of a category.
  Widget banner() {
    final tone = toneOf(category);
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 560;
        final title = ui(context, category.label), detail = about(category);
        // The drawing only shows beside the texts, never behind them.
        final free = box.maxWidth - (narrow ? 24 + 150 : 34 + 24 + 250) - 12;
        final beside = [
          (title, displayStyle(narrow ? 30 : 46, color: tone.ink)),
          (detail, TextStyle(fontSize: narrow ? 14 : 16)),
        ].every((line) {
          final painter = TextPainter(
            text: TextSpan(
              text: line.$1,
              style: DefaultTextStyle.of(context).style.merge(line.$2),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final fits = painter.width <= free;
          painter.dispose();
          return fits;
        });
        return SizedBox(
          height: (narrow ? 132 : 170) * letterGrowth(context),
          child: VividCard(
            tone: tone,
            radius: narrow ? 28 : 38,
            art: [
              if (beside)
              Positioned(
                key: const ValueKey('settings.banner.art'),
                right: narrow ? -30 : 24,
                top: narrow ? -20 : -36,
                child: MtIcon(
                  category.icon,
                  size: narrow ? 180 : 250,
                  color: tone.ghost,
                ),
              ),
            ],
            children: [
              Positioned(
                left: narrow ? 24 : 34,
                right: narrow ? 24 : 34,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CardHeading(
                    title,
                    tone: tone,
                    size: narrow ? 30 : 46,
                    detailSize: narrow ? 14 : 16,
                    maxLines: 1,
                    detail: detail,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static const contentMaxWidth = 1060.0;
  Widget unavailable(String message) => Center(child: UiText(message));

  Future<void> confirmReset(
    String title,
    String message,
    Future<void> Function() reset,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => MtDialog(
        title: UiText(title),
        content: UiText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('settings.reset.confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const UiText('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await reset();
  }

  Widget visualSwitch(
    String key,
    String title, {
    String? subtitle,
    bool fallback = true,
  }) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 4),
    minVerticalPadding: 10,
    title: UiText(title, style: settingLabel),
    subtitle: subtitle == null
        ? null
        : UiText(
            subtitle,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
    value: widget.settings.visualBool(key, fallback: fallback),
    onChanged: widget.settings.saving
        ? null
        : (value) => widget.settings.updateVisual(key, value),
  );
  Widget choice(
    String key,
    String label,
    Map<String, String> choices,
    String fallback,
  ) {
    final value = widget.settings.visualChoice(key, fallback);
    final field = MtSelect<String>(
      key: ValueKey('$key:$value'),
      value: choices.containsKey(value) ? value : fallback,
      items: choices,
      onChanged: widget.settings.saving
          ? null
          : (value) => widget.settings.updateVisual(key, value),
    );
    return settingRow(label, field);
  }

  Widget settingRow(String label, Widget control, {String? description}) =>
      SettingRow(
        label: label,
        description: description,
        controlWidth: 240,
        control: control,
      );

  SettingSlider percentSlider(String key, String label, String description) {
    final design = TextSizes.design[key]!;
    return SettingSlider(
      sliderKey: ValueKey('fonts.$key'),
      label: label,
      description: description,
      value: TextSizes.factor(widget.settings, key) * 100,
      min: TextSizes.smallest * 100,
      max: TextSizes.largest * 100,
      divisions: 14,
      initial: 100,
      format: (value) => '${value.round()}%',
      onChanged: widget.settings.saving
          ? null
          : (value) => widget.settings.updateVisual(
              key,
              (design * value / 100 * 100).roundToDouble() / 100,
            ),
    );
  }

  List<Widget> typography() => [
    fontChoice(
      'primary_font_family',
      'Fonte dos títulos',
      widget.settings.primaryFont,
    ),
    fontChoice(
      'secondary_font_family',
      'Fonte dos textos',
      widget.settings.secondaryFont,
      description: 'Usada também nos menus, botões e campos.',
    ),
    const SizedBox(height: 8),
    DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          key: const ValueKey('fonts.preview'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Music Time',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MtDesign.headingFont,
                fontSize: 32,
                height: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const UiText(
              'Nome da faixa, menus e campos',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 2),
            UiText(
              'Artista, duração e descrições',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 4),
    ExpansionTile(
      key: const ValueKey('settings.fonts.sizes'),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      title: UiText('Tamanhos', style: settingLabel),
      children: ruled([
    percentSlider(
      'font_title',
      'Tamanho dos títulos',
      'Nomes de páginas, seções, álbuns e artistas.',
    ),
    percentSlider(
      'font_body',
      'Tamanho dos textos',
      'Nomes de faixas, botões e campos.',
    ),
    percentSlider(
      'font_secondary',
      'Tamanho das informações secundárias',
      'Descrições, durações e legendas.',
    ),
    percentSlider(
      'font_navigation',
      'Tamanho do menu',
      'Abas do topo e menu lateral.',
    ),
      ]),
    ),
  ];

  List<Widget> lyricsText() => [
    SettingSlider(
      sliderKey: const ValueKey('fonts.lyrics_font'),
      label: 'Tamanho das letras',
      value: widget.settings.visualNumber('lyrics_font', 26),
      min: 10,
      max: 80,
      divisions: 70,
      initial: 26,
      format: (value) => '${value.round()} px',
      onChanged: (value) => widget.settings.updateVisual('lyrics_font', value),
    ),
    SettingSlider(
      sliderKey: const ValueKey('fonts.lyrics_spacing'),
      label: 'Espaço entre as linhas',
      value: widget.settings.visualNumber('lyrics_spacing', 1.25),
      min: .8,
      max: 2,
      divisions: 24,
      initial: 1.25,
      format: (value) => '${uiDecimal(context, value, digits: 2)}×',
      onChanged: (value) =>
          widget.settings.updateVisual('lyrics_spacing', value),
    ),
  ];
  Widget fontChoice(
    String key,
    String label,
    String family, {
    String? description,
  }) => SettingRow(
    label: label,
    description: description,
    controlWidth: 240,
    control: MtSelect<String>(
      key: ValueKey('$key:$family'),
      value: family,
      translate: false,
      items: key == 'secondary_font_family'
          ? AppSettings.textFontFamilies
          : AppSettings.fontFamilies,
      itemStyle: (family) => TextStyle(fontFamily: family),
      onChanged: widget.settings.saving
          ? null
          : (value) => widget.settings.updateVisual(key, value),
    ),
  );

  /// A line between settings that follow one another.
  List<Widget> ruled(List<Widget> children) {
    bool plain(Widget child) =>
        child is SettingRow ||
        child is SettingSlider ||
        child is ExpansionTile ||
        child is SwitchListTile;
    return [
      for (final (i, child) in children.indexed) ...[
        if (i > 0 && plain(child) && plain(children[i - 1]))
          const Divider(height: 1),
        child,
      ],
    ];
  }

  Widget subsection(
    String title,
    List<Widget> children, {
    bool collapsible = false,
    String? keyName,
  }) => SettingsCard(
    key: sectionKeys.putIfAbsent(keyName ?? title, () => GlobalKey()),
    child: Material(
      type: MaterialType.transparency,
      child: collapsible
          ? ExpansionTile(
              key: ValueKey('settings.organizer.$title'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(
                top: SettingsSpacing.controlGap,
              ),
              shape: const Border(),
              collapsedShape: const Border(),
              title: UiText(
                title,
                style: settingsTitle(context),
              ),
              children: ruled(children),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiText(
                  title,
                  style: settingsTitle(context),
                ),
                const SizedBox(height: 10),
                ...ruled(children),
              ],
            ),
    ),
  );
  List<Widget> appearance() => [
    subsection('Tema e cores', [
      SettingRow(
        label: 'Tema',
        description: 'Escuro, Claro ou acompanhar o Sistema.',
        control: PillChoice<ThemeMode>(
          key: ValueKey(widget.settings.mode),
          value: widget.settings.mode,
          items: const {
            ThemeMode.system: 'Sistema',
            ThemeMode.light: 'Claro',
            ThemeMode.dark: 'Escuro',
          },
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.update(theme: value),
        ),
      ),
      visualSwitch(
        PaletteScope.preference,
        'Dar um tchan',
        subtitle:
            'Uma cor para cada card. Desligado, o app usa só tons da cor de destaque.',
      ),
      SettingRow(
        label: 'Origem da cor de destaque',
        description: switch (widget.settings.accentSource) {
          'system' =>
            widget.settings.systemAccent == null
                ? 'Se a cor do sistema estiver indisponível, será usada a cor manual.'
                : 'Acompanha as alterações de cor do Windows.',
          'cover' =>
            'Acompanha a capa do álbum que está tocando. Em capas sem cor, vale a cor escolhida abaixo.',
          _ => 'Usa a cor escolhida abaixo.',
        },
        controlWidth: 240,
        control: MtSelect<String>(
          key: ValueKey('accent.source.${widget.settings.accentSource}'),
          value: widget.settings.accentSource,
          items: const {
            'manual': 'Manual',
            'system': 'Cor do Windows',
            'cover': 'Capa do álbum',
          },
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.setAccentSource(value),
        ),
      ),
      SettingRow(
        label: widget.settings.accentSource == 'cover'
            ? 'Cor reserva'
            : 'Cor de destaque',
        control: AccentSwatches(
          // Order of the 4.0 design: warm tones first.
          colors: {
            for (final value in const [
              0xFFFF5B4A,
              0xFFFF8A1F,
              0xFFFF4F8B,
              0xFF8B5CF6,
              0xFF2F7BFF,
              0xFF1FC46A,
              0xFF12C2B0,
            ])
              if (AppSettings.accents.containsKey(value))
                value: AppSettings.accents[value]!,
            ...AppSettings.accents,
          },
          selected: widget.settings.accent,
          onSelected:
              widget.settings.saving ||
                  widget.settings.accentSource == 'system'
              ? null
              : (value) => widget.settings.update(color: value),
        ),
      ),
    ]),
    subsection('Navegação e início', [
      visualSwitch(
        'classic_navigation',
        'Menu lateral',
        subtitle:
            'As páginas ficam em um menu à esquerda, no lugar da barra de cima.',
        fallback: false,
      ),
      ExpansionTile(
        key: const ValueKey('settings.organizer.Organizar menu lateral'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        shape: const Border(),
        collapsedShape: const Border(),
        title: const UiText('Organizar menu', style: settingLabel),
        children: [SidebarSettings(settings: widget.settings)],
      ),
      if (widget.onCustomizeHome != null) ...[
        const Divider(height: 1),
        SettingRow(
          label: 'Página inicial',
          description: 'As seções, a ordem e o jeito de mostrar cada uma.',
          control: OutlinedButton(
            key: const ValueKey('settings.home.customize'),
            onPressed: widget.onCustomizeHome,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                UiText('Personalizar'),
                MtIcon(Icons.arrow_forward, size: 18),
              ],
            ),
          ),
        ),
      ],
    ]),
    subsection('Tocando agora', [nowPlayingSettings()]),
    subsection('Capas e fundo', [
      UiText(
        'O que aparece atrás de todas as páginas.',
        style: hintStyle,
      ),
      const SizedBox(height: 12),
      PreviewChoices(
        keyPrefix: 'background',
        value: background,
        previewHeight: 96,
        items: const {
          'solid': 'Cor lisa',
          'cover': 'Cores da capa',
          'blur': 'Capa desfocada',
        },
        preview: (mode) => BackgroundPreview(
          mode: mode,
          settings: widget.settings,
          track: widget.previewTrack,
        ),
        onChanged: widget.settings.saving
            ? null
            : (value) => widget.settings.updateVisual('background', value),
      ),
      const SizedBox(height: 12),
      UiText(switch (background) {
        'cover' =>
          'Degradês suaves com a cor principal da capa. Sem capa, vale a cor de destaque.',
        'blur' => 'A própria capa, fora de foco. Sem capa, a página fica lisa.',
        _ => 'A cor do tema, sem imagem.',
      }, style: hintStyle),
      if (background != 'solid')
        SettingSlider(
          sliderKey: const ValueKey('background.intensity'),
          label: 'Intensidade',
          value: widget.settings.visualNumber('background_intensity', .20),
          min: .05,
          max: .45,
          divisions: 8,
          initial: .20,
          format: (value) => '${(value / .45 * 100).round()}%',
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.updateVisual(
                  'background_intensity',
                  value,
                ),
        ),
    ]),
  ];

  String get background =>
      widget.settings.visualChoice('background', 'solid');
  TextStyle get hintStyle => TextStyle(
    fontSize: 13,
    height: 1.45,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  /// Cover size being dragged, shown by the preview before it is saved.
  double? coverDrag;

  Widget nowPlayingSettings() {
    final settings = widget.settings;
    final style = settings.nowPlayingStyle;
    final scale = coverDrag ?? settings.visualNumber('cover_scale', defaultCoverScale);
    // Only what changes the chosen style is offered.
    final shape = const {'classic', 'minimal', 'cover_only'}.contains(style);
    final place = const {'classic', 'vinyl'}.contains(style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NowPlayingPreview(
          key: const ValueKey('nowPlaying.preview'),
          settings: settings,
          scale: scale,
          track: widget.previewTrack,
        ),
        const SizedBox(height: 16),
        PreviewChoices(
          keyPrefix: 'style',
          value: style,
          minWidth: 124,
          previewHeight: 84,
          items: nowPlayingStyles,
          // Previews show only the layout, without badges.
          preview: (id) => Center(
            child: MediaIndicatorScope(
              favorites: const {},
              collections: const {},
              child: NowPlayingArtwork(
                style: id == 'lyrics_only' ? 'lyrics' : id,
                open: true,
                toward: Alignment.center,
                track: widget.previewTrack,
              ),
            ),
          ),
          onChanged: settings.saving
              ? null
              : (value) => settings.updateVisual('style', value),
        ),
        const SizedBox(height: 12),
        if (shape)
          SettingRow(
            label: 'Formato da capa',
            control: MtSegments<String>(
              keyPrefix: 'cover_shape',
              value: settings.visualChoice('cover_shape', 'rounded'),
              items: const {
                'rounded': 'Arredondada',
                'square': 'Quadrada',
                'circle': 'Circular',
              },
              onChanged: (value) =>
                  settings.updateVisual('cover_shape', value),
            ),
          ),
        if (place)
          SettingRow(
            label: 'Posição da capa',
            description: 'Em janelas estreitas ela fica acima.',
            control: MtSegments<String>(
              keyPrefix: 'cover_position',
              value: settings.visualChoice('cover_position', 'left'),
              items: const {
                'left': 'Esquerda',
                'center': 'Centro',
                'right': 'Direita',
                'above': 'Acima',
              },
              onChanged: (value) =>
                  settings.updateVisual('cover_position', value),
            ),
          ),
        if (style != 'lyrics_only')
          SettingSlider(
            sliderKey: const ValueKey('cover.scale'),
            label: 'Tamanho da capa',
            description: 'Em relação ao espaço livre da página.',
            value: settings.visualNumber('cover_scale', defaultCoverScale),
            min: .7,
            max: 2.6,
            divisions: 19,
            initial: defaultCoverScale,
            format: (value) => '${(coverFraction(value) * 100).round()}%',
            onDrag: (value) => setState(() => coverDrag = value),
            onChanged: settings.saving
                ? null
                : (value) async {
                    await settings.updateVisual('cover_scale', value);
                    if (mounted) setState(() => coverDrag = null);
                  },
          ),
        if (style != 'lyrics_only' && style != 'cover_only')
          ExpansionTile(
            key: const ValueKey('settings.nowPlaying.sizes'),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            title: const UiText('Tamanho dos textos', style: settingLabel),
            children: [
              TitleSizeSlider(settings),
              TitleSizeSlider(settings, detail: true),
            ],
          ),
        if (style == 'lyrics_only')
          UiText(
            'Este estilo mostra só as letras. O tamanho delas está em Letras, logo abaixo.',
            style: hintStyle,
          ),
      ],
    );
  }

  List<Widget> language() => [
    subsection('Idioma', [
      SettingRow(
        label: 'Idioma do aplicativo',
        controlWidth: 240,
        control: MtSelect<String>(
          key: ValueKey(widget.settings.language),
          value: widget.settings.language,
          items: const {'pt': 'Português (Brasil)', 'en': 'English'},
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.setLanguage(value),
        ),
      ),
    ]),
  ];
  Widget cacheSettings() => subsection('Cache e pré-carregamento', [
      visualSwitch(
        'cache_enabled',
        'Cache automático de áudio',
        fallback: true,
      ),
      SettingSlider(
        sliderKey: const ValueKey('cache.limit'),
        label: 'Limite',
        value: widget.settings.visualNumber('cache_gb', 10),
        min: 1,
        max: 100,
        divisions: 99,
        initial: 10,
        format: (value) => '${value.round()} GB',
        onChanged: (v) => widget.settings.updateVisual('cache_gb', v),
      ),
      SettingSlider(
        sliderKey: const ValueKey('cache.prefetch'),
        label: 'Baixar as próximas da fila',
        description: 'Faixas preparadas antes de tocar.',
        value: widget.settings.visualNumber('prefetch_count', 5),
        min: 0,
        max: 20,
        divisions: 20,
        initial: 5,
        format: (value) => '${value.round()}',
        onChanged: (v) => widget.settings.updateVisual('prefetch_count', v),
      ),
      const SizedBox(height: 8),
      const UiText(
        'O cache sai sozinho após 30 dias sem uso ou quando chega ao limite. Os downloads ficam até você remover.',
      ),
    ]);
  List<Widget> controls() => [
    subsection('Passagem entre faixas', [
      CrossfadeSettings(settings: widget.settings),
    ]),
    subsection('Play contínuo', [
      ContinuousPlaybackSettings(settings: widget.settings),
    ]),
    if (widget.controller != null)
      subsection('Equalizador', [
        EqualizerPanel(
          outputs: widget.outputEqualizer,
          controller: widget.controller!,
          settings: widget.settings,
        ),
      ]),
  ];
  Widget groupTitle(String title, {String? detail}) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: UiText(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        if (detail != null) Text(detail, style: hintStyle),
      ],
    ),
  );

  /// What shows and how, from the choice for the whole app to the details.
  Widget libraryDisplay() => subsection('Exibição da biblioteca', [
    visualSwitch(
      'offline_only',
      'Modo offline',
      fallback: false,
      subtitle: 'Mostra só o que toca sem internet: músicas deste computador, downloads e cache. Nada é apagado.',
    ),
    if (widget.providers != null) ...[
      const Divider(height: 24),
      SourceVisibilitySettings(
        providers: widget.providers!,
        onChanged: widget.onImported ?? () {},
      ),
      const Divider(height: 24),
    ],
    groupTitle('Nomes e cópias'),
    visualSwitch(
      'merge_artists',
      'Juntar nomes de artistas iguais',
      fallback: true,
      subtitle: 'Ignora maiúsculas e espaços a mais. Para os outros casos, use Mesclar no artista.',
    ),
    visualSwitch(
      'merge_albums',
      'Juntar cópias do mesmo álbum',
      fallback: true,
      subtitle: 'Compara as faixas e a duração. Edições diferentes continuam separadas.',
    ),
  ]);

  Widget motionSettings() => subsection('Movimento e transparência', [
    visualSwitch(
      'top_blur',
      'Barra do topo transparente',
      subtitle: 'A página passa desfocada por baixo dela.',
    ),
    visualSwitch(
      'animations',
      'Disco girando em Tocando agora',
      subtitle: 'No estilo Vinil, enquanto a música toca.',
    ),
    visualSwitch(
      'reduce_motion',
      'Reduzir movimento',
      fallback: false,
      subtitle: 'Tira as animações do app. A opção do sistema também vale.',
    ),
  ]);

  /// Everything about the bar in one card.
  Widget barSettings() => subsection('Barra de reprodução', [
    BarStyleChoices(
      settings: widget.settings,
      preview: (style) => BarStylePreview(
        style: style,
        settings: widget.settings,
        controller: widget.controller,
      ),
    ),
    const SizedBox(height: 18),
    PlayerBarOrganizer(settings: widget.settings),
    const Divider(height: 1),
    visualSwitch(
      'dock_blur',
      'Barra de reprodução transparente',
      subtitle: 'A página passa desfocada por baixo dela.',
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('bar.restore'),
        onPressed: () => restoreBar(widget.settings),
        icon: const MtIcon(Icons.restore, size: 18),
        label: const UiText('Restaurar barra padrão'),
      ),
    ),
  ]);
  /// What the app looks up by itself, without any account.
  Widget internetCard() {
    final p = widget.providers;
    Widget ask(String key, String label, String description) =>
        ListenableBuilder(
          listenable: p!,
          builder: (context, _) => SettingSwitch(
            key: ValueKey(key),
            label: label,
            description: description,
            value: p.preferences.getBool(key) ?? false,
            onChanged: p.busy
                ? null
                : (value) => p.run(() async {
                    await p.preferences.setBool(key, value);
                  }),
          ),
        );
    final rows = [
      visualSwitch(
        'online_lyrics',
        'Letras',
        subtitle: 'Quando a música não tem letra, busca no LRCLIB e no lyrics.ovh. Envia só artista, título, álbum e duração. Não funciona no modo offline.',
      ),
      visualSwitch(
        'artist_photos',
        'Fotos de artistas',
        subtitle: 'Consulta o nome do artista no TheAudioDB e salva a foto neste dispositivo. Fotos já baixadas funcionam offline.',
      ),
      visualSwitch(
        'artist_biographies',
        'Biografias de artistas',
        subtitle: 'Buscar uma breve biografia do artista no TheAudioDB. Descrições em cache ficam disponíveis offline.',
      ),
      if (p != null) ...[
        ask(
          'musicbrainz.enabled',
          'Gêneros de artistas',
          'Quando faltam artistas parecidos na biblioteca, busca os gêneros do artista no MusicBrainz para achar outros. Seus arquivos não mudam.',
        ),
        ask(
          'integrations.local_only',
          'Usar apenas dados locais',
          'Impede novas consultas de metadados, rankings e similaridades. Dados já salvos continuam disponíveis. Os envios de reproduções e favoritos são controlados separadamente abaixo.',
        ),
      ],
    ];
    return subsection('Dados da internet', [
      for (final (i, row) in rows.indexed) ...[
        if (i > 0) const Divider(height: 1),
        row,
      ],
    ]);
  }

  List<Widget> windows() => [
    subsection('Janela e bandeja', [
      SettingRow(
        label: 'Ao fechar a janela',
        controlWidth: 240,
        control: MtSelect<bool>(
          key: ValueKey('close.${widget.settings.closeToTray}'),
          value: widget.settings.closeToTray,
          items: const {
            true: 'Manter na bandeja',
            false: 'Encerrar aplicativo',
          },
          onChanged: widget.settings.saving
              ? null
              : (v) => widget.settings.setWindowBehavior(
                  'windows.close_to_tray',
                  v,
                ),
        ),
      ),
      SettingRow(
        label: 'Ao minimizar a janela',
        controlWidth: 240,
        control: MtSelect<bool>(
          key: ValueKey('minimize.${widget.settings.minimizeToTray}'),
          value: widget.settings.minimizeToTray,
          items: const {
            false: 'Manter na barra de tarefas',
            true: 'Minimizar para a bandeja',
          },
          onChanged: widget.settings.saving
              ? null
              : (v) => widget.settings.setWindowBehavior(
                  'windows.minimize_to_tray',
                  v,
                ),
        ),
      ),
      const SizedBox(height: 16),
      const UiText('Use Sair no menu da bandeja para encerrar o aplicativo.'),
      const UiText(
        'Os controles de mídia do Windows funcionam enquanto o app estiver aberto, inclusive na bandeja.',
      ),
    ]),
  ];
  /// Cover storage optimization and database compaction (Storage → Cleanup).
  Widget artworkStorage() => ArtworkStorageSettings(
    store: widget.downloads!.store,
    canOptimize: () =>
        (widget.canOptimizeArtwork?.call() ?? true) &&
        !(widget.downloads!.running ||
            widget.downloads!.maintaining ||
            (widget.providers?.anyMicrosoftBusy ?? false) ||
            (widget.providers?.additional.busy.isNotEmpty ?? false) ||
            widget.downloads!.store.artwork.running),
  );

  Widget resetButton(
    String label,
    String message,
    Future<void> Function() reset,
  ) => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton.icon(
      onPressed: widget.settings.saving
          ? null
          : () => confirmReset(label, message, reset),
      icon: const MtIcon(Icons.restore),
      label: UiText(label),
    ),
  );

  Widget content() {
    switch (category) {
      case SettingsCategory.appearance:
        return pageList([
          ...language(),
          appearance().first,
          appearance()[3],
          subsection('Ícones', [IconSettings(settings: widget.settings)]),
          subsection('Tipografia', typography()),
          resetButton(
            'Restaurar aparência',
            'Tema, cores, ícones e fontes voltam ao padrão. O idioma, a biblioteca e as playlists não mudam.',
            widget.settings.resetAppearanceGroup,
          ),
        ]);
      case SettingsCategory.interface:
        return pageList([
          appearance()[1],
          barSettings(),
          appearance()[2],
          subsection('Letras', [
            visualSwitch('lyrics_auto_scroll', 'Rolagem automática das letras'),
            ...lyricsText(),
          ]),
          motionSettings(),
          resetButton(
            'Restaurar interface e player',
            'Tocando agora, menu, barra de reprodução, movimento e transparência voltam ao padrão. A biblioteca e as playlists não mudam.',
            widget.settings.resetInterface,
          ),
        ]);
      case SettingsCategory.playback:
        return pageList([
          if (widget.controller != null) controls().last,
          subsection('Igualar o volume', [
            LevelingSettings(
              settings: widget.settings,
              store: widget.downloads?.store,
            ),
          ]),
          controls()[0],
          controls()[1],
          KeyedSubtree(
            key: sectionKeys.putIfAbsent('Mixes e rádios', () => GlobalKey()),
            child: ArtistSelectionSettings(settings: widget.settings),
          ),
          if (MixExclusions.shared case final exclusions?)
            subsection('Fora dos mixes e rádios', [
              MixExclusionsPanel(
                exclusions: exclusions,
                artistPhotos: widget.settings.visualBool('artist_photos'),
              ),
            ]),
          if (widget.controller != null)
            subsection('Timer para dormir', [
              UiText(
                'Pausa a reprodução depois de um tempo ou ao terminar a faixa.',
                style: hintStyle,
              ),
              const SizedBox(height: 14),
              SleepTimerOptions(controller: widget.controller!),
            ]),
          subsection('Estabilidade do áudio', [
            visualSwitch(
              'audio_stability',
              'Reduzir cortes no áudio',
              fallback: false,
              subtitle: 'Usa buffers maiores e reconecta quando a rede falha. Vale na próxima abertura do app.',
            ),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => navigate(
                SettingsCategory.storage,
                'Cache e pré-carregamento',
              ),
              icon: const MtIcon(Icons.arrow_forward),
              label: const UiText('Cache e pré-carregamento'),
            ),
          ),
        ]);
      case SettingsCategory.library:
        if (maintenance && widget.downloads != null) {
          return pageList([
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('settings.library.back'),
                onPressed: () => navigate(SettingsCategory.library),
                icon: const MtIcon(Icons.arrow_back),
                label: const UiText('Voltar para Fontes'),
              ),
            ),
            const SizedBox(height: 8),
            LibraryMaintenance(
              key: sectionKeys.putIfAbsent(
                'Manutenção da biblioteca',
                () => GlobalKey(),
              ),
              store: widget.downloads!.store,
              preferences: widget.settings.preferences,
              onApply: widget.onRelink,
              onChanged: widget.onImported,
            ),
          ], opening: false);
        }
        return pageList([
          if (widget.downloads != null)
            CollectionSummary(store: widget.downloads!.store)
          else
            Text(
              '${widget.trackCount} ${ui(context, 'músicas na biblioteca')}',
              style: settingLabel,
            ),
          const SizedBox(height: 20),
          if (widget.providers != null)
            KeyedSubtree(
              key: sectionKeys.putIfAbsent(
                'Fontes conectadas',
                () => GlobalKey(),
              ),
              child: ProviderSettingsPage(
                providers: widget.providers!,
                onlyMicrosoft: true,
                onAddFolder: widget.onAddFolder,
                onAddFiles: widget.onAddFiles,
                localSources: widget.localSources,
                onImported: widget.onImported ?? () {},
                shrinkWrap: true,
              ),
            ),
          if (widget.providers?.health case final health?
              when widget.downloads != null)
            subsection('Disponibilidade das fontes', [
              SourceHealthPanel(
                health: health,
                providers: widget.providers!,
                downloads: widget.downloads!,
                settings: widget.settings,
                onOpenDownloads: widget.onOpenDownloads,
              ),
            ]),
          if (widget.providers != null)
            subsection('Sincronização automática', [
              choice('auto_sync_hours', 'Intervalo', {
                '0': 'Desligada',
                '1': 'A cada hora',
                '6': 'A cada 6 horas',
                '24': 'Uma vez por dia',
                '168': 'Uma vez por semana',
                '360': 'A cada 15 dias',
                '720': 'Uma vez por mês',
              }, '0'),
              const UiText(
                'Atualiza pastas locais e fontes conectadas com o app aberto. Só começa quando nada está tocando.',
              ),
            ]),
          libraryDisplay(),
          if (widget.playlistFolder != null)
            subsection('Pasta de playlists', [
              PlaylistFolderPanel(
                folder: widget.playlistFolder!,
                preferences: widget.settings.preferences,
              ),
            ]),
          if (widget.downloads != null)
            subsection('Manutenção da biblioteca', [
              const UiText(
                'Diagnóstico, correções e reparos. É de uso ocasional: abra só se algo estiver errado, como músicas que sumiram ou depois de converter arquivos.',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const ValueKey('settings.library.maintenance'),
                  onPressed: () => navigate(
                    SettingsCategory.library,
                    'Manutenção da biblioteca',
                  ),
                  icon: const MtIcon(Icons.tune),
                  label: const UiText('Abrir manutenção'),
                ),
              ),
            ], keyName: 'library.maintenance.link'),
          if (widget.providers != null)
            subsection('Avançado', [
              OwnCloudSwitch(providers: widget.providers!),
            ], keyName: 'Nuvem com ID próprio'),
        ]);
      case SettingsCategory.storage:
        if (widget.downloads == null) {
          return unavailable('Downloads indisponíveis.');
        }
        return pageList([
          subsection('Downloads e cache', [
            DownloadsSummary(
              manager: widget.downloads!,
              onOpen: widget.onOpenDownloads,
            ),
          ]),
          cacheSettings(),
          subsection('Espaço usado', [
            StorageSettings(manager: widget.downloads!, showCleanup: false),
          ]),
          // Everything that removes or compacts data, in one place.
          subsection('Limpeza', [
            CleanupPanel(
              manager: widget.downloads!,
              onApply: widget.onRelink,
              onChanged: widget.onImported,
            ),
            const Divider(height: 32),
            artworkStorage(),
          ]),
        ]);
      case SettingsCategory.integrations:
        return pageList([
          internetCard(),
          if (widget.providers != null)
            ProviderSettingsPage(
              providers: widget.providers!,
              onlyMicrosoft: false,
              onAddFiles: widget.onAddFiles,
              onImported: widget.onImported ?? () {},
              shrinkWrap: true,
            ),
        ]);
      case SettingsCategory.system:
        return pageList([
          subsection(
            SystemCard.title(context),
            const [SystemCard()],
            keyName: 'Com o sistema',
          ),
          ...windows(),
          subsection('Atalhos de teclado', [
            const KeyboardShortcutList(),
            if (defaultTargetPlatform == TargetPlatform.windows)
              GlobalHotkeySettings(settings: widget.settings),
          ], collapsible: true),
          subsection('Configuração inicial', [
            SettingRow(
              label: 'Refazer configuração inicial',
              description:
                  'Escolha de novo idioma, tema, cores, letras e navegação. Sua biblioteca não muda.',
              control: OutlinedButton(
                key: const ValueKey('settings.welcome.redo'),
                onPressed: () => WelcomePage.redo(context, widget.settings),
                child: const UiText('Refazer'),
              ),
            ),
          ]),
          subsection('Pasta dos dados', [const DataFolderSettings()]),
          if (widget.onBackup != null &&
              widget.onRestore != null &&
              widget.onReset != null)
            DataSettings(
              storageHasSurface: true,
              shrinkWrap: true,
              backup: widget.autoBackup,
              onRestoreKept: widget.onRestoreKept,
              onBackup: widget.onBackup!,
              onRestore: widget.onRestore!,
              onReset: widget.onReset!,
            ),
        ]);
      case SettingsCategory.about:
        return pageList([
          MusicTimeAbout(
            updates: widget.updates,
            update: widget.update,
            onInstall: widget.onInstall,
            report: widget.report,
          ),
        ]);
    }
  }

  Widget searchResults() {
    final found = SettingsPage.matches(search, (value) => ui(context, value));
    return ListView(
      padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
      children: [
        if (found.isEmpty)
          const EmptyState(icon: Icons.search, text: 'Nenhum resultado.')
        else
          PaperPanel(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (final (category, page) in found)
                  ListTile(
                    leading: ToneIcon(category.icon, toneOf(category)),
                    title: UiText(page, style: settingLabel),
                    subtitle: UiText(category.label),
                    trailing: const MtIcon(Icons.arrow_forward),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    onTap: () => navigate(category, page),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  bool searching = false;
  /// 4.0 settings: secondary actions are outlined pills and text fields
  /// use the filled, rounded field of the design.
  ThemeData settingsTheme(ThemeData base) {
    final colors = base.colorScheme;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: color),
    );
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        titleLarge: settingsTitle(context),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          // As high as the other buttons that may be beside it.
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          shape: StadiumBorder(side: BorderSide(color: colors.outline)),
          foregroundColor: colors.onSurface,
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: border(colors.outlineVariant),
        enabledBorder: border(colors.outlineVariant),
        focusedBorder: border(colors.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: settingsTheme(Theme.of(context)),
    child: PageScrollbar(child: buildSettings(context)),
  );

  Widget buildSettings(BuildContext context) => AnimatedBuilder(
    animation: widget.settings,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        final ink = Theme.of(context).colorScheme.onSurface;
        final categories = SizedBox(
          width: compact ? 56 : 300,
          child: ListView(
            padding: dockPadding(context),
            children: [
              for (final item in SettingsCategory.values)
                Tooltip(
                  message: compact ? ui(context, item.label) : '',
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: item == category && !compact
                          ? toneOf(item).paper
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(30),
                      clipBehavior: Clip.antiAlias,
                      child: Semantics(
                        selected: item == category,
                        child: InkWell(
                          key: ValueKey('settings.${item.name}'),
                          borderRadius: BorderRadius.circular(30),
                          onTap: () => navigate(item),
                          child: Padding(
                            padding: EdgeInsets.all(compact ? 6 : 9),
                            child: Row(
                              children: [
                                WaitingMark(
                                  waiting: item == SettingsCategory.about
                                      ? UpdateWatch.waiting
                                      : null,
                                  child: ToneIcon(
                                    item.icon,
                                    item == category
                                        ? Tone(
                                            toneOf(item).ink,
                                            toneOf(item).paper,
                                            toneOf(item).ghost,
                                          )
                                        : toneOf(item),
                                  ),
                                ),
                                if (!compact) ...[
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: UiText(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                        color: item == category
                                            ? toneOf(item).ink
                                            : ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 16 : 24,
            compact ? 12 : 20,
            compact ? 16 : 24,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading(
                'Configurações',
                narrow: 0,
                controls: RoundButton(
                  icon: Icons.search,
                  tooltip: 'Buscar nas configurações',
                  selected: searching,
                  onPressed: () => setState(() {
                    searching = !searching;
                    if (!searching) {
                      search = '';
                      searchController.clear();
                    }
                  }),
                ),
              ),
              if (searching)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: TextField(
                    key: const ValueKey('settings.search'),
                    controller: searchController,
                    autofocus: true,
                    onChanged: (v) => setState(() => search = v),
                    style: const TextStyle(fontSize: 17),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 18,
                      ),
                      hintText: ui(context, 'Buscar nas configurações'),
                      prefixIcon: const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: MtIcon(Icons.search),
                      ),
                      suffixIcon: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: IconButton(
                          tooltip: ui(context, 'Limpar busca'),
                          icon: const MtIcon(Icons.close),
                          onPressed: () => setState(() {
                            search = '';
                            searchController.clear();
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              SizedBox(height: compact ? 16 : 24),
              if (widget.settings.saving) const LinearProgressIndicator(),
              if (widget.settings.error != null) UiText(widget.settings.error!),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    categories,
                    SizedBox(width: compact ? 12 : 32),
                    Expanded(
                      child: search.isEmpty ? content() : searchResults(),
                    ),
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

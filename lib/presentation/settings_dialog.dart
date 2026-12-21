import '../platform/output_equalizer.dart';
import 'playback_transition_settings.dart';
import 'design_icon.dart';
import 'icon_settings.dart';
import 'about_page.dart';
import 'sidebar_settings.dart';
import 'artist_selection_settings.dart';
import 'storage_settings.dart';
import 'artwork_storage_settings.dart';
import 'source_visibility_settings.dart';
import 'settings_controls.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'settings_card.dart';

import '../settings/app_settings.dart';
import '../sources/provider_connections.dart';
import '../domain/track.dart';
import '../offline/download_manager.dart';
import 'sources_dialog.dart';
import 'media_indicators.dart';
import 'now_playing_artwork.dart';
import 'now_playing_page.dart';
import 'downloads_dialog.dart';
import '../application/player_controller.dart';
import 'equalizer_panel.dart';
import 'data_settings.dart';
import 'player_bar_organizer.dart';
import 'playback_shortcuts.dart';
import 'global_hotkey_settings.dart';
import 'collection_summary.dart';
import 'library_health_panel.dart';
import 'converted_files_panel.dart';
import 'cleanup_panel.dart';
import 'repair_panel.dart';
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
    this.downloads,
    this.localSources,
    this.onCustomizeHome,
    this.controller,
    this.outputEqualizer,
    this.onBackup,
    this.onRestore,
    this.onReset,
    this.canOptimizeArtwork,
    this.initialCategory = SettingsCategory.appearance,
  });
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
  final DownloadManager? downloads;
  final int trackCount;

  static const pages = <SettingsCategory, List<String>>{
    SettingsCategory.appearance: [
      'Idioma',
      'Tema e cores',
      'Capas e fundo',
      'Ícones',
      'Tipografia',
      'Movimento e acessibilidade',
    ],
    SettingsCategory.interface: [
      'Navegação e início',
      'Menu lateral',
      'Organizar barra de reprodução',
      'Informações da barra',
      'Tocando agora',
      'Letras',
      'Informações e painéis',
      'Exibição da biblioteca',
    ],
    SettingsCategory.playback: [
      'Equalizador',
      'Crossfade',
      'Play contínuo',
      'Mixes e rádios',
      'Timer para dormir',
      'Estabilidade do áudio',
    ],
    SettingsCategory.library: [
      'Fontes conectadas',
      'Sincronização automática',
      'Manutenção da biblioteca',
      'Saúde da biblioteca',
      'Arquivos convertidos',
      'Reparar a biblioteca',
    ],
    SettingsCategory.storage: [
      'Visão geral',
      'Downloads permanentes',
      'Cache e pré-carregamento',
      'Modo offline e disponibilidade',
      'Espaço usado',
      'Limpeza',
    ],
    SettingsCategory.integrations: [
      'Last.fm',
      'ListenBrainz',
      'MusicBrainz',
      'Provedores de letras',
      'Dados de artistas',
      'Dados e recomendações',
    ],
    SettingsCategory.system: [
      'Janela e bandeja',
      'Atalhos de teclado',
      'Pasta dos dados',
      'Backup e restauração',
    ],
    SettingsCategory.about: ['Sobre'],
  };
  static const searchTerms = <String, String>{
    'Tema e cores': 'theme colors accent destaque windows claro escuro dark light',
    'Ícones': 'icons solar phosphor material filled outlined contorno preenchido pacote',
    'Idioma': 'language idioma português english inglês',
    'Tipografia': 'font text texto fontes tamanho size primária secundária títulos titles',
    'Movimento e acessibilidade':
        'animation accessibility reduce motion animações',
    'Janela e bandeja': 'window tray close minimize fechar minimizar',
    'Atalhos de teclado': 'keyboard shortcuts keys teclas espaço space global globais atalhos hotkeys ctrl',
    'Navegação e início': 'home início página inicial cartões cards seções sections menu lateral clássico classic offline',
    'Exibição da biblioteca':
        'group merge artists albums agrupar artistas álbuns mostrar ocultar fontes sources visibility bibliotecas',
    'Menu lateral': 'menu lateral sidebar navigation navegação',
    'Tocando agora':
        'now playing model style classic vinyl minimal cover lyrics modelo capa letras',
    'Capas e fundo':
        'artwork cover background blur size capa fundo desfoque tamanho',
    'Informações e painéis': 'queue panel fila painel álbum information',
    'Organizar barra de reprodução':
        'barra do player organize order controls separator volume ordem controles separador fila queue fluxo flow desfoque blur',
    'Informações da barra':
        'artist album year format source artista ano formato fonte',
    'Letras': 'lyrics font scroll spacing letras rolagem espaçamento apresentação',
    'Mixes e rádios': 'mix radio rádio artist artista seleção selection',
    'Estabilidade do áudio':
        'stutter engasgo cortes dropout buffer travando falhas áudio audio',
    'Crossfade':
        'crossfade transition transição fade mix duração duration smart',
    'Play contínuo':
        'continuous smart flow queue fluxo inteligente fila contínua autoplay',
    'Timer para dormir': 'sleep timer dormir pausar pause desligar',
    'Equalizador': 'equalizer eq áudio audio preset autoeq ganho gain',
    'Dados de artistas': 'biography photos theaudiodb artist biografias fotos artistas',
    'Manutenção da biblioteca':
        'maintenance repair health converted moved duplicates reparar saúde convertidos movidos duplicadas',
    'Sincronização automática':
        'auto sync sincronizar sincronização automática intervalo nuvem cloud pasta folder',
    'Arquivos convertidos':
        'converted convert opus mp3 flac relink vincular conversão formato format plays reproduções',
    'Reparar a biblioteca':
        'repair rebuild search index busca reconstruir relatório report sync reparar',
    'Saúde da biblioteca':
        'health duplicates duplicadas repetidas capa artwork tags csv export exportar catálogo catalog',
    'Fontes conectadas':
        'sources onedrive google drive webdav jellyfin emby smb pasta folder nuvem cloud sincronizar sync fonte reparar',
    'Cache e pré-carregamento':
        'cache automático preload prefetch limit gb pré-carregamento limite fila queue automático automatic',
    'Modo offline e disponibilidade':
        'offline only modo offline disponível available disponibilidade',
    'Downloads permanentes': 'downloads offline permanent permanentes arquivos baixados',
    'Limpeza':
        'clear cache photos incomplete downloads limpar fotos incompletos optimize artwork capas compactar banco database otimizar diagnóstico diagnostic',
    'Espaço usado':
        'storage space size used tamanho espaço ocupado armazenamento cache',
    'Visão geral':
        'offline disk storage space occupied espaço ocupação armazenamento',
    'Provedores de letras': 'lyrics lrclib online fallback letras',
    'Last.fm': 'scrobble keys account import queue pro export índices chaves conta fila importar exportar',
    'Dados e recomendações':
        'listenbrainz last.fm priority prioridade priorizar recommendations recomendações local offline',
    'ListenBrainz': 'token scrobble favorites favoritos import importar',
    'MusicBrainz': 'metadata metadados musicbrainz tags',
    'Pasta dos dados':
        'data folder database appdata roaming pasta banco dados abrir localizar',
    'Backup e restauração': 'export restore reset restart exportar restaurar redefinir começar novamente',
    'Sobre': 'about version versão update atualização licenças',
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
  static const maintenancePages = {
    'Manutenção da biblioteca',
    'Saúde da biblioteca',
    'Arquivos convertidos',
    'Reparar a biblioteca',
  };

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late SettingsCategory category = widget.initialCategory;
  String subpage = '', search = '';
  bool storageFiles = false, maintenance = false;
  final searchController = TextEditingController();
  final sectionKeys = <String, GlobalKey>{};
  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void navigate(SettingsCategory next, [String page = '']) {
    setState(() {
      category = next;
      subpage = page;
      storageFiles = next == SettingsCategory.storage && page == 'Downloads permanentes';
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
  Widget pageList(List<Widget> children, {bool boxed = true}) =>
      SingleChildScrollView(
    key: ValueKey('settings.content.${category.name}.$activePage'),
    padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: boxed ? contentMaxWidth : double.infinity,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
  static const contentMaxWidth = 840.0;
  Widget unavailable(String message) => Center(child: UiText(message));

  Future<void> confirmReset(
    String title,
    String message,
    Future<void> Function() reset,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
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
    contentPadding: const EdgeInsets.symmetric(vertical: 2),
    minVerticalPadding: 6,
    title: UiText(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    subtitle: subtitle == null
        ? null
        : UiText(
            subtitle,
            style: TextStyle(
              fontSize: 12,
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

  /// One setting as in the 4.0 design: name on the left, control on the
  /// right (220 px), stacked when the page is narrow.
  Widget settingRow(String label, Widget control, {String? description}) =>
      LayoutBuilder(
        builder: (context, box) {
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              UiText(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (description != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: UiText(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          );
          if (box.maxWidth < 480) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, const SizedBox(height: 8), control],
              ),
            );
          }
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 16),
                  SizedBox(width: 220, child: control),
                ],
              ),
            ),
          );
        },
      );

  List<Widget> typography({bool lyrics = false}) => [
    if (!lyrics) ...[
      fontChoice(
        'primary_font_family',
        'Fonte primária',
        widget.settings.primaryFont,
      ),
      const SizedBox(height: 16),
      fontChoice(
        'secondary_font_family',
        'Fonte secundária',
        widget.settings.secondaryFont,
      ),
      const SizedBox(height: 16),
      const UiText(
        'A fonte primária é usada nos títulos; a secundária, nos textos, menus e campos.',
      ),
      const SizedBox(height: 8),
      const UiText(
        'As fontes do Google Fonts estão incluídas no app; Segoe UI, Arial, Verdana, Georgia, Times New Roman e Consolas dependem do sistema. Funnel Display, Syne e Unbounded são só para títulos.',
      ),
      const SizedBox(height: 16),
      Text(
        'Music Time — Aa Bb Cc 123',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text(
        ui(context, 'Prévia dos textos, menus e campos.'),
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
    ],
    for (final entry in {
      'font_title': 'Títulos',
      'font_body': 'Textos e campos',
      'font_secondary': 'Informações secundárias',
      'font_navigation': 'Menu lateral',
      'lyrics_font': 'Letras',
      'lyrics_spacing': 'Espaçamento das letras',
    }.entries.where((entry) => entry.key.startsWith('lyrics_') == lyrics)) ...[
      UiText(entry.value),
      Slider(
        value: widget.settings.visualNumber(
          entry.key,
          entry.key == 'lyrics_font'
              ? 26
              : entry.key == 'lyrics_spacing'
              ? 1.25
              : entry.key == 'font_title'
              ? 22
              : entry.key == 'font_secondary'
              ? 12
              : 14,
        ),
        min: entry.key == 'lyrics_spacing' ? .8 : 10,
        max: entry.key == 'lyrics_spacing'
            ? 2
            : entry.key == 'lyrics_font'
            ? 80
            : 40,
        divisions: entry.key == 'lyrics_spacing'
            ? 24
            : entry.key == 'lyrics_font'
            ? 70
            : 30,
        onChanged: (v) => widget.settings.updateVisual(entry.key, v),
      ),
    ],
  ];
  Widget fontChoice(String key, String label, String family) => SettingRow(
    label: label,
    controlWidth: 220,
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
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600, fontSize: 20),
              ),
              children: children,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiText(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600, fontSize: 20),
                ),
                const SizedBox(height: SettingsSpacing.controlGap),
                ...children,
              ],
            ),
    ),
  );
  List<Widget> appearance() => [
    subsection('Tema e cores', [
      SettingRow(
        label: 'Tema',
        description: 'Escuro, Claro ou acompanhar o Sistema.',
        controlWidth: 220,
        control: MtSelect<ThemeMode>(
          key: ValueKey(widget.settings.mode),
          value: widget.settings.mode,
          items: const {
            ThemeMode.dark: 'Escuro',
            ThemeMode.light: 'Claro',
            ThemeMode.system: 'Sistema',
          },
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.update(theme: value),
        ),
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
        controlWidth: 220,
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
        'Menu lateral clássico',
        subtitle:
            'Usa o menu lateral e a barra de reprodução da versão 3 no lugar da barra superior. O restante do novo visual continua.',
        fallback: false,
      ),
      visualSwitch(
        'home_offline_only',
        'Mostrar só músicas offline na Início',
        subtitle:
            'A Início passa a listar apenas faixas já disponíveis offline.',
        fallback: false,
      ),
      if (widget.onCustomizeHome != null)
        TextButton.icon(
          onPressed: widget.onCustomizeHome,
          icon: const MtIcon(Icons.home),
          label: const UiText('Página inicial · personalizar seções'),
        ),
    ]),
    subsection('Tocando agora', [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final entry in nowPlayingStyles.entries)
            SizedBox(
              width: 144,
              child: Semantics(
                button: true,
                selected: widget.settings.nowPlayingStyle == entry.key,
                child: InkWell(
                  key: ValueKey('style.${entry.key}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.settings.saving
                      ? null
                      : () => widget.settings.updateVisual('style', entry.key),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        width: 2,
                        color: widget.settings.nowPlayingStyle == entry.key
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 92,
                          // Previews show only the layout, without badges.
                          child: Center(
                            child: MediaIndicatorScope(
                              favorites: const {},
                              collections: const {},
                              child: NowPlayingArtwork(
                                style: entry.key == 'lyrics_only'
                                    ? 'lyrics'
                                    : entry.key,
                                track: widget.previewTrack,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        UiText(entry.value),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      choice('cover_shape', 'Formato da capa', {
        'rounded': 'Arredondada',
        'square': 'Quadrada',
        'circle': 'Circular',
      }, 'rounded'),
      choice('cover_position', 'Posição da capa', {
        'left': 'À esquerda',
        'center': 'Centralizada',
        'right': 'À direita',
        'above': 'Acima das informações',
      }, 'left'),
      const UiText('Tamanho da capa'),
      Slider(
        value: widget.settings.visualNumber('cover_scale', 1).clamp(.7, 2.6),
        min: .7,
        max: 2.6,
        divisions: 19,
        onChanged:
            widget.settings.saving ||
                widget.settings.nowPlayingStyle == 'lyrics_only'
            ? null
            : (value) => widget.settings.updateVisual('cover_scale', value),
      ),
    ]),
    subsection('Capas e fundo', [
      choice('background', 'Fundo', {
        'solid': 'Sólido',
        'cover': 'Cores da capa',
        'blur': 'Capa desfocada',
      }, 'solid'),
      const UiText('Intensidade do fundo'),
      Slider(
        value: widget.settings
            .visualNumber('background_intensity', .20)
            .clamp(.05, .45),
        min: .05,
        max: .45,
        divisions: 8,
        onChanged: widget.settings.saving
            ? null
            : (value) =>
                  widget.settings.updateVisual('background_intensity', value),
      ),
    ]),
  ];
  List<Widget> language() => [
    subsection('Idioma', [
      SettingRow(
        label: 'Idioma do aplicativo',
        controlWidth: 220,
        control: MtSelect<String>(
          key: ValueKey(widget.settings.language),
          value: widget.settings.language,
          items: const {'pt': 'Português (Brasil)', 'en': 'English'},
          onChanged: widget.settings.saving
              ? null
              : (value) => widget.settings.setLanguage(value),
        ),
      ),
      const SizedBox(height: 8),
      UiText(
        'Português (Brasil) ou English. Aplica-se a toda a interface.',
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
      Text(
        '${ui(context, 'Limite')}: ${widget.settings.visualNumber('cache_gb', 10).round()} GB',
      ),
      Slider(
        value: widget.settings.visualNumber('cache_gb', 10).clamp(1, 100),
        min: 1,
        max: 100,
        divisions: 99,
        onChanged: (v) => widget.settings.updateVisual('cache_gb', v),
      ),
      Text(
        uiFormat(
          context,
          'Pré-carregar ${widget.settings.visualNumber('prefetch_count', 5).round()} faixas',
          'Preload ${widget.settings.visualNumber('prefetch_count', 5).round()} tracks',
        ),
      ),
      Slider(
        value: widget.settings.visualNumber('prefetch_count', 5).clamp(0, 20),
        min: 0,
        max: 20,
        divisions: 20,
        onChanged: (v) => widget.settings.updateVisual('prefetch_count', v),
      ),
      const UiText(
        'Somente arquivos completos. Cache automático é limpo após 30 dias sem uso, respeitando o limite. Downloads explícitos são permanentes até você removê-los.',
      ),
    ]);
  List<Widget> controls() => [
    subsection('Organizar barra de reprodução', [
      visualSwitch(
        'dock_blur',
        'Desfoque na barra flutuante',
        subtitle:
            'Desfoca o que passa por baixo da barra. Desligue se a rolagem engasgar; a barra fica mais opaca.',
      ),
      PlayerBarOrganizer(settings: widget.settings),
    ], collapsible: true),
    subsection('Crossfade', [CrossfadeSettings(settings: widget.settings)]),
    subsection('Play contínuo', [
      ContinuousPlaybackSettings(settings: widget.settings),
    ]),
    subsection('Informações da barra', [
      const UiText(
        'Primeira linha: título. Escolha os campos da segunda linha:',
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final e in {
            'artist': 'Artista',
            'album': 'Álbum',
            'year': 'Ano',
            'format': 'Formato',
            'source': 'Fonte',
          }.entries)
            FilterChip(
              label: UiText(e.value),
              selected: widget.settings
                  .visualList('bar_fields', ['artist', 'album'])
                  .contains(e.key),
              onSelected: (v) {
                final next = List<String>.of(
                  widget.settings.visualList('bar_fields', ['artist', 'album']),
                );
                if (v) {
                  next.add(e.key);
                } else {
                  next.remove(e.key);
                }
                widget.settings.updateVisual('bar_fields', next);
              },
            ),
        ],
      ),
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
  Widget libraryDisplay() => subsection('Exibição da biblioteca', [
    visualSwitch(
      'merge_artists',
      'Agrupar variações de nomes de artistas',
      fallback: true,
      subtitle: 'Normaliza somente caixa e espaços. Não divide nomes por vírgula, ponto ou &. Use mesclar para correções explícitas.',
    ),
    visualSwitch(
      'merge_albums',
      'Agrupar cópias de álbuns por tags e faixas',
      fallback: true,
      subtitle: 'Preserva edições/identificadores diferentes e os arquivos originais. Requer numeração e duração conhecidas.',
    ),
    if (widget.providers != null) ...[
      const SizedBox(height: 12),
      const UiText('Mostrar bibliotecas por fonte'),
      SourceVisibilitySettings(
        providers: widget.providers!,
        onChanged: widget.onImported ?? () {},
      ),
    ],
  ]);
  Widget offlineCard() => subsection('Modo offline e disponibilidade', [
    visualSwitch(
      'offline_only',
      'Modo offline',
      fallback: false,
      subtitle: 'Mostra e toca somente o que funciona sem internet: músicas locais acessíveis, downloads completos e cache válido. Nada é apagado.',
    ),
  ]);
  Widget artistDataCard() => subsection('Dados de artistas', [
    visualSwitch(
      'artist_biographies',
      'Biografias de artistas',
      subtitle: 'Buscar uma breve biografia do artista no TheAudioDB. Descrições em cache ficam disponíveis offline.',
    ),
    visualSwitch(
      'artist_photos',
      'Baixar fotos de artistas automaticamente',
      subtitle: 'Consulta o nome do artista no TheAudioDB e salva a foto neste dispositivo. Fotos já baixadas funcionam offline.',
    ),
  ]);
  Widget lyricsProviderCard() => subsection('Provedores de letras', [
    visualSwitch(
      'online_lyrics',
      'Busca online de letras · LRCLIB / lyrics.ovh',
      subtitle: 'Prepara as letras das próximas faixas. Consulta LRCLIB e depois lyrics.ovh quando suas letras não estão disponíveis. Envia apenas os metadados da música; desativado no modo offline.',
    ),
  ]);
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

  Widget storageSwitch() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SegmentedButton<bool>(
      key: const ValueKey('settings.storage.view'),
      segments: const [
        ButtonSegment(value: false, label: UiText('Resumo e cache')),
        ButtonSegment(value: true, label: UiText('Arquivos offline')),
      ],
      selected: {storageFiles},
      onSelectionChanged: (value) => setState(() => storageFiles = value.first),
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
          subsection('Movimento e acessibilidade', [
            visualSwitch('animations', 'Animações da reprodução'),
            visualSwitch(
              'reduce_motion',
              'Reduzir movimento',
              fallback: false,
              subtitle: 'A preferência de acessibilidade do sistema também é respeitada.',
            ),
          ]),
          resetButton(
            'Restaurar aparência',
            'Tema, cores, ícones, fontes e animações voltam ao padrão. O idioma, a biblioteca e as playlists são preservados.',
            widget.settings.resetAppearanceGroup,
          ),
        ]);
      case SettingsCategory.interface:
        return pageList([
          appearance()[1],
          subsection('Menu lateral', [
            SidebarSettings(settings: widget.settings),
          ], collapsible: true),
          controls().first,
          controls()[3],
          appearance()[2],
          subsection('Letras', [
            visualSwitch('lyrics_auto_scroll', 'Rolagem automática das letras'),
            ...typography(lyrics: true),
          ]),
          subsection('Informações e painéis', [
            visualSwitch('show_queue', 'Mostrar fila lateral'),
            visualSwitch('additional_info', 'Mostrar álbum nas informações'),
          ]),
          libraryDisplay(),
          resetButton(
            'Restaurar interface e player',
            'Fontes, Tocando agora, menu e barra do player voltam ao padrão. A biblioteca e as playlists são preservadas.',
            widget.settings.resetInterface,
          ),
        ]);
      case SettingsCategory.playback:
        return pageList([
          if (widget.controller != null) controls().last,
          controls()[1],
          controls()[2],
          KeyedSubtree(
            key: sectionKeys.putIfAbsent('Mixes e rádios', () => GlobalKey()),
            child: ArtistSelectionSettings(settings: widget.settings),
          ),
          if (widget.controller != null)
            subsection('Timer para dormir', [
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
            subsection('Manutenção da biblioteca', [
              const UiText(
                'Do mais seguro ao que mexe nos dados: primeiro veja a saúde da biblioteca (só leitura); depois use arquivos convertidos e os reparos, que pedem confirmação e salvam uma cópia do banco antes de mover ou remover dados.',
              ),
            ]),
            subsection('Saúde da biblioteca', [
              LibraryHealthPanel(store: widget.downloads!.store),
            ], collapsible: true),
            subsection('Arquivos convertidos', [
              ConvertedFilesPanel(
                store: widget.downloads!.store,
                preferences: widget.settings.preferences,
                onApply: widget.onRelink,
              ),
            ], collapsible: true),
            subsection('Reparar a biblioteca', [
              RepairPanel(
                store: widget.downloads!.store,
                onChanged: widget.onImported,
                preferences: widget.settings.preferences,
                onApply: widget.onRelink,
              ),
            ], collapsible: true),
          ]);
        }
        return pageList([
          if (widget.downloads != null)
            CollectionSummary(store: widget.downloads!.store),
          const SizedBox(height: 12),
          Text('${widget.trackCount} ${ui(context, 'músicas na biblioteca')}'),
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
          if (widget.providers != null)
            subsection('Sincronização automática', [
              choice('auto_sync_hours', 'Intervalo', {
                '0': 'Desligada',
                '1': 'A cada hora',
                '6': 'A cada 6 horas',
                '24': 'Uma vez por dia',
              }, '0'),
              const UiText(
                'Atualiza pastas locais e fontes conectadas com o app aberto. Só começa quando nada está tocando.',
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
        ]);
      case SettingsCategory.storage:
        if (widget.downloads == null) {
          return unavailable('Downloads indisponíveis.');
        }
        if (storageFiles) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              storageSwitch(),
              Expanded(
                child: DownloadsDialog(
                  manager: widget.downloads!,
                  embedded: true,
                ),
              ),
            ],
          );
        }
        return pageList([
          storageSwitch(),
          DownloadsDialog(
            manager: widget.downloads!,
            embedded: true,
            overviewOnly: true,
            shrinkWrap: true,
          ),
          offlineCard(),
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
          ]),
          artworkStorage(),
        ]);
      case SettingsCategory.integrations:
        return pageList([
          if (widget.providers != null)
            ProviderSettingsPage(
              providers: widget.providers!,
              onlyMicrosoft: false,
              onAddFiles: widget.onAddFiles,
              onImported: widget.onImported ?? () {},
              shrinkWrap: true,
            ),
          lyricsProviderCard(),
          artistDataCard(),
        ]);
      case SettingsCategory.system:
        return pageList([
          ...windows(),
          subsection('Atalhos de teclado', [
            const KeyboardShortcutList(),
            if (defaultTargetPlatform == TargetPlatform.windows)
              GlobalHotkeySettings(settings: widget.settings),
          ], collapsible: true),
          subsection('Pasta dos dados', [const DataFolderSettings()]),
          if (widget.onBackup != null &&
              widget.onRestore != null &&
              widget.onReset != null)
            DataSettings(
              storageHasSurface: true,
              shrinkWrap: true,
              onBackup: widget.onBackup!,
              onRestore: widget.onRestore!,
              onReset: widget.onReset!,
            ),
        ]);
      case SettingsCategory.about:
        return pageList([const MusicTimeAbout()]);
    }
  }

  Widget searchResults() {
    return ListView(
      padding: dockPadding(context, const EdgeInsets.all(24)),
      children: [
        for (final (found, page) in SettingsPage.matches(
          search,
          (value) => ui(context, value),
        ))
          Card(
            child: ListTile(
              leading: MtIcon(found.icon),
              title: UiText(page),
              subtitle: UiText(found.label),
              trailing: const MtIcon(Icons.arrow_forward),
              onTap: () => navigate(found, page),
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
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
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
    child: buildSettings(context),
  );

  Widget buildSettings(BuildContext context) => AnimatedBuilder(
    animation: widget.settings,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 16 : 24,
            compact ? 16 : 24,
            compact ? 16 : 24,
            0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: compact ? 48 : 240,
                child: ListView(
                  padding: dockPadding(context),
                  children: [
                    for (final item in SettingsCategory.values)
                      Tooltip(
                        message: ui(context, item.label),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Material(
                            color: item == category
                                ? Theme.of(context)
                                      .colorScheme
                                      .secondaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(22),
                            child: ListTile(
                              key: ValueKey('settings.${item.name}'),
                              minTileHeight: 44,
                              horizontalTitleGap: 8,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: compact ? 0 : 12,
                              ),
                              leading: compact
                                  ? null
                                  : MtIcon(item.icon, size: 20),
                              title: compact
                                  ? Center(child: MtIcon(item.icon, size: 20))
                                  : UiText(
                                      item.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                              selected: item == category,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                              onTap: () => navigate(item),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(width: compact ? 12 : 20),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    // Only the offline-files table uses the full width.
                    final side =
                        category == SettingsCategory.storage && storageFiles
                        ? 0.0
                        : ((box.maxWidth - contentMaxWidth) / 2).clamp(
                            0.0,
                            double.infinity,
                          );
                    return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    Row(
                      children: [
                        Expanded(
                          child: UiText(
                            category.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 36,
                                  height: 46 / 36,
                                ),
                          ),
                        ),
                        IconButton(
                          tooltip: ui(context, 'Buscar nas configurações'),
                          icon: const MtIcon(Icons.search),
                          onPressed: () => setState(() {
                            searching = !searching;
                            if (!searching) {
                              search = '';
                              searchController.clear();
                            }
                          }),
                        ),
                      ],
                    ),
                    if (searching)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextField(
                          key: const ValueKey('settings.search'),
                          controller: searchController,
                          onChanged: (v) => setState(() => search = v),
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            hintText: ui(context, 'Buscar nas configurações'),
                            prefixIcon: const MtIcon(Icons.search),
                            suffixIcon: IconButton(
                              icon: const MtIcon(Icons.close),
                              onPressed: () => setState(() {
                                search = '';
                                searchController.clear();
                              }),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: SettingsSpacing.titleGap),
                    if (widget.settings.saving) const LinearProgressIndicator(),
                    if (widget.settings.error != null)
                      UiText(widget.settings.error!),
                        ],
                      ),
                    ),
                    Expanded(
                      child: search.isEmpty ? content() : searchResults(),
                    ),
                  ],
                );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

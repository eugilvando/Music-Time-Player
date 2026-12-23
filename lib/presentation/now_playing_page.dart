import 'design_tokens.dart';
import 'design_icon.dart';

import 'dart:math' as math;

import 'ui_language.dart';

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';
import '../settings/player_bar_layout.dart';
import '../lyrics/lyrics_view.dart';
import '../lyrics/lyrics.dart';
import '../domain/track.dart';
import 'now_playing_artwork.dart';
import 'stage.dart';

// Map the full saved slider range to the available layout, without an early plateau.
double coverFraction(double value) =>
    .4 + (value.clamp(.7, 2.6) - .7) / 1.9 * .6;

/// Size of the cover before anyone chooses one: most of the free room.
const defaultCoverScale = 2.3;

const nowPlayingStyles = {
  'classic': 'Clássico',
  'vinyl': 'Vinil',
  'minimal': 'Minimalista',
  'cover_only': 'Somente capa',
  'lyrics_only': 'Somente letras',
};

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    super.key,
    required this.controller,
    required this.settings,
    required this.favorite,
    required this.onFavorite,
    required this.onDetails,
    this.onFullscreen,
    this.onMiniPlayer,
    this.showLyrics,
    this.onArtist,
    this.onAlbum,
    this.loadLyrics,
    this.stage,
  });

  /// The colors of the window behind the page; null over the usual background.
  final StageColors? stage;
  final Future<LyricsDocument?> Function(Track, bool)? loadLyrics;
  final bool? showLyrics;
  final VoidCallback? onArtist, onAlbum;
  final PlayerController controller;
  final AppSettings settings;
  final bool favorite;
  final VoidCallback onFavorite, onDetails;
  final VoidCallback? onFullscreen, onMiniPlayer;

  /// Favorite and track actions appear here only when the player bar does not
  /// already offer them.
  List<Widget> trackButtons(BuildContext context) {
    final inBar = playerBarVisible(settings);
    final buttons = [
      if (!inBar.contains('favorite'))
        IconButton(
          tooltip: ui(context, favorite ? 'Remover favorito' : 'Favoritar'),
          isSelected: favorite,
          onPressed: controller.current == null ? null : onFavorite,
          icon: const MtIcon(Icons.favorite),
        ),
      if (!inBar.contains('actions'))
        IconButton(
          tooltip: ui(context, 'Ações da faixa'),
          onPressed: controller.current == null ? null : onDetails,
          icon: const MtIcon(Icons.more_horiz),
        ),
    ];
    return [
      if (buttons.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(children: buttons),
      ],
    ];
  }

  Widget chips(BuildContext context, Track track) {
    final scheme = Theme.of(context).colorScheme;
    Widget chip(String text, Color bg, Color fg, {Color? border, Key? key}) =>
        DecoratedBox(
          key: key,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: border == null ? null : Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: .3,
                color: fg,
              ),
            ),
          ),
        );
    final genre = track.genreNames.firstOrNull;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (track.format.trim().isNotEmpty)
          chip(
            track.format.trim().toUpperCase(),
            scheme.primary,
            scheme.onPrimary,
            key: const ValueKey('nowPlaying.chip.format'),
          ),
        if (genre != null)
          chip(
            genre,
            Theme.of(context).cardColor,
            scheme.onSurface,
            border: scheme.outlineVariant,
          ),
        if (favorite)
          chip(
            ui(context, 'Favorita'),
            scheme.secondaryContainer,
            scheme.onSurface,
          ),
      ],
    );
  }

  Widget information(BuildContext context, {double? size}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        [
          ui(context, 'Tocando agora'),
          if (controller.queueTitle?.trim().isNotEmpty == true)
            controller.queueTitle!.trim(),
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: .56,
          color: mtAccentText(context),
        ),
      ),
      const SizedBox(height: 18),
      // Follows Settings → Typography → Titles and shrinks long words
      // instead of breaking them ("Daydreami / ng").
      FittedTitle(
        controller.current?.title ?? ui(context, 'Escolha uma música'),
        key: const ValueKey('nowPlaying.title'),
        style: TextStyle(
          fontFamily: MtDesign.headingFont,
          fontWeight: FontWeight.w800,
          fontSize:
              size ?? (MediaQuery.sizeOf(context).width >= 1000 ? 80 : 40),
          height: 1.02,
          letterSpacing: -1.6,
        ),
      ),
      const SizedBox(height: 18),
      DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        child: Wrap(
          children: [
            InkWell(
              onTap: onArtist,
              child: Text(
                controller.current?.mainArtist ??
                    ui(context, 'Sua coleção aparece na Biblioteca'),
                key: const ValueKey('nowPlaying.artist'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: controller.current == null
                      ? null
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            if (settings.visualBool('additional_info') &&
                controller.current?.album.isNotEmpty == true) ...[
              const Text(' · '),
              InkWell(
                onTap: onAlbum,
                child: Text(
                  controller.current!.album,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            if (controller.current?.year != null)
              Text(' · ${controller.current!.year}'),
          ],
        ),
      ),
      if (controller.current case final track?) ...[
        if (guestLine(context, track) case final guests when guests.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              guests,
              key: const ValueKey('nowPlaying.guests'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 16),
        chips(context, track),
      ],
      ...trackButtons(context),
    ],
  );

  /// The cover, a little turned, and the name of the track beside the lyrics.
  /// The cover gives up its size first, so nothing needs to scroll.
  Widget besideLyrics(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final inset = box.maxWidth >= 340 ? 24.0 : 12.0;
      final room = box.maxWidth - inset * 2;
      final texts = 250 * MediaQuery.textScalerOf(context).scale(1);
      final side =
          math.max(
            120.0,
            math.min(room, math.max(150, box.maxHeight - texts)),
          ) *
          // The size chosen for the cover still counts, in a shorter range.
          (.72 +
              .28 *
                  ((settings.visualNumber('cover_scale', defaultCoverScale).clamp(.7, 2.6) - .7) /
                      1.9));
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: inset, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(
                key: const ValueKey('nowPlaying.sizedCover'),
                dimension: side,
                child: Transform.rotate(
                  angle: settings.visualChoice('cover_shape', 'rounded') ==
                          'circle'
                      ? 0
                      : -3.5 * math.pi / 180,
                  // The cover itself: a record would need the whole page.
                  child: NowPlayingArtwork(
                    style: 'classic',
                    track: controller.current,
                    coverShape: settings.visualChoice('cover_shape', 'rounded'),
                    playing: false,
                    reduceMotion: true,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              information(context, size: 40),
            ],
          ),
        ),
      );
    },
  );

  Widget composition(
    BuildContext context,
    Widget artwork,
    double width,
    double height,
  ) {
    final position = settings.nowPlayingStyle == 'minimal'
        ? 'above'
        : settings.visualChoice('cover_position', 'left');
    final scale = settings.visualNumber('cover_scale', defaultCoverScale).clamp(.7, 2.6);
    final horizontal = width >= 740 && position != 'above';
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final vinyl = settings.nowPlayingStyle == 'vinyl';
    final availableCover = math.max(
      120.0,
      (height - (horizontal ? 0 : 190 * textScale)) * (vinyl ? 1.4 : 1),
    );
    final maxCover = math.max(
      1.0,
      math.min(
        horizontal
            // The name of the song keeps a third of the page.
            ? math.min(
                math.min(width, 1304) * (vinyl ? .82 : .70),
                width - 64 - (width * .36).clamp(204.0, 620.0),
              )
            : math.min(width, vinyl ? 960.0 : 640.0),
        availableCover,
      ),
    );
    final size = maxCover * coverFraction(scale);
    final cover = SizedBox(
      width: size,
      height: vinyl ? size / 1.4 : size,
      child: artwork,
    );
    if (horizontal && position == 'center') {
      // "Centered" variant of the 4.0 design: cover and text as one group in
      // the middle of the page.
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          cover,
          SizedBox(width: width >= 1100 ? 90 : 48),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: information(context),
            ),
          ),
        ],
      );
    }
    if (horizontal) {
      final gap = width >= 1100 ? 64.0 : 48.0;
      final details = Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: information(context),
          ),
        ),
      );
      return Row(
        children: position == 'right'
            ? [details, SizedBox(width: gap), cover]
            : [cover, SizedBox(width: gap), details],
      );
    }
    // In a wide window the texts get their own room and line up with the
    // cover, instead of breaking at the width of a small one.
    final roomy = width >= 740;
    return Column(
      crossAxisAlignment: roomy
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        cover,
        const SizedBox(height: 24),
        SizedBox(
          width: math.max(size, math.min(width, roomy ? 760 : 240)),
          child: information(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) => OnStage(stage: stage, child: LayoutBuilder(
      builder: (context, constraints) {
        final selectedStyle =
            nowPlayingStyles.containsKey(settings.nowPlayingStyle)
            ? settings.nowPlayingStyle
            : 'classic';
        final content = settings.visualChoice('now_playing_content', '');
        final style = content == 'lyrics'
            ? 'lyrics_only'
            // "Show lyrics" in Customize: the lyrics beside the cover.
            : content == 'side'
            ? (selectedStyle == 'lyrics_only' ? 'lyrics_only' : 'lyrics')
            : content == 'cover'
            ? (selectedStyle == 'lyrics_only' ? 'classic' : selectedStyle)
            : selectedStyle == 'lyrics_only'
            ? selectedStyle
            : showLyrics == true
            ? 'lyrics'
            : showLyrics == false && selectedStyle == 'lyrics'
            ? 'classic'
            : selectedStyle;
        final wide = constraints.maxWidth >= 740;
        final position = settings.visualChoice('cover_position', 'left');
        final artwork = NowPlayingArtwork(
          style: style,
          start: wide,
          open:
              controller.playing || controller.opening || controller.buffering,
          toward: !wide || position == 'above'
              ? Alignment.center
              : position == 'right'
              ? Alignment.centerLeft
              : Alignment.centerRight,
          track: controller.current,
          coverShape: settings.visualChoice('cover_shape', 'rounded'),
          playing:
              controller.playing &&
              !controller.buffering &&
              !controller.opening,
          reduceMotion:
              settings.visualBool('reduce_motion', fallback: false) ||
              !settings.visualBool('animations'),
        );
        return GestureDetector(
          onSecondaryTapDown: controller.current == null
              ? null
              : (_) => onDetails(),
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        NowPlayingCustomize(
                          settings: settings,
                          compact:
                              constraints.maxWidth <
                              1100 * MediaQuery.textScalerOf(context).scale(1),
                        ),
                      ],
                    ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      // Centered above the floating player.
                      padding: EdgeInsets.only(
                        bottom: DockInset.of(context),
                      ),
                      child: Row(
                      children: [
                        Expanded(
                          child: style == 'lyrics_only'
                              // 4.0 design: no cover; the track's name on
                              // top and the lyrics in a centred column.
                              ? Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 860,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (controller.current != null)
                                          Padding(
                                            key: const ValueKey(
                                              'nowPlaying.lyricsHeader',
                                            ),
                                            padding: const EdgeInsets.only(
                                              bottom: 16,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  controller.current!.title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        MtDesign.headingFont,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 40,
                                                    height: 1.1,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  controller.current!.mainArtist,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        Expanded(
                                          child: LyricsView(
                                            loader: loadLyrics,
                                            controller: controller,
                                            settings: settings,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : style == 'cover_only'
                              ? LayoutBuilder(
                                  builder: (context, area) {
                                    final size =
                                        math.max(
                                          1.0,
                                          math.min(
                                                area.maxWidth,
                                                area.maxHeight,
                                              ) -
                                              48,
                                        ) *
                                        coverFraction(
                                          settings.visualNumber(
                                            'cover_scale',
                                            defaultCoverScale,
                                          ),
                                        );
                                    return Center(
                                      child: SizedBox(
                                        key: const ValueKey(
                                          'nowPlaying.sizedCover',
                                        ),
                                        width: size,
                                        height: size,
                                        child: artwork,
                                      ),
                                    );
                                  },
                                )
                              : style == 'lyrics'
                              ? wide
                                    ? Row(
                                        children: [
                                          SizedBox(
                                            key: const ValueKey(
                                              'nowPlaying.lyricsInformation',
                                            ),
                                            width: (constraints.maxWidth * .36)
                                                .clamp(260.0, 520.0),
                                            child: besideLyrics(context),
                                          ),
                                          SizedBox(
                                            width: constraints.maxWidth >= 1100
                                                ? 56
                                                : 20,
                                          ),
                                          Expanded(
                                            child: LyricsView(
                                              loader: loadLyrics,
                                              controller: controller,
                                              settings: settings,
                                              large: true,
                                              dim: stage?.dim,
                                            ),
                                          ),
                                        ],
                                      )
                                    : LyricsView(
                                        loader: loadLyrics,
                                        controller: controller,
                                        settings: settings,
                                      )
                              : LayoutBuilder(
                                  builder: (context, space) =>
                                      SingleChildScrollView(
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minHeight: space.maxHeight,
                                          ),
                                          // Cover on the left, at the page
                                          // margin; centered only in the
                                          // "Centered" and stacked variants.
                                          child: Align(
                                            alignment:
                                                space.maxWidth >= 740 &&
                                                    settings.visualChoice(
                                                          'cover_position',
                                                          'left',
                                                        ) ==
                                                        'left'
                                                ? Alignment.centerLeft
                                                : Alignment.center,
                                            child: ConstrainedBox(
                                              key: const ValueKey(
                                                'nowPlaying.composition',
                                              ),
                                              constraints: BoxConstraints(
                                                // Beside the cover the texts
                                                // use the whole page.
                                                maxWidth: position == 'center'
                                                    ? 1400
                                                    : double.infinity,
                                              ),
                                              child: Padding(
                                                padding: EdgeInsets.symmetric(
                                                  horizontal:
                                                      space.maxWidth < 740
                                                      ? 24
                                                      : 48,
                                                  vertical: 24,
                                                ),
                                                child: composition(
                                                  context,
                                                  artwork,
                                                  (space.maxWidth -
                                                          (space.maxWidth < 740
                                                              ? 48
                                                              : 96))
                                                      .clamp(
                                                        120.0,
                                                        position == 'center'
                                                            ? 1304.0
                                                            : 3000.0,
                                                      ),
                                                  math.max(
                                                    120,
                                                    space.maxHeight - 48,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    )),
  );
}


/// "Customize" popover of the 4.0 design: screen style and cover shape.
class NowPlayingCustomize extends StatelessWidget {
  const NowPlayingCustomize({
    super.key,
    required this.settings,
    this.compact = false,
  });
  final AppSettings settings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: UiText(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: .8,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(theme.colorScheme.surfaceContainerLow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(18)),
      ),
      alignmentOffset: const Offset(-260, 8),
      menuChildren: [
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) => SizedBox(
            width: 440,
            child: Column(
              key: const ValueKey('nowPlaying.customize.panel'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                label('ESTILO DA TELA DE REPRODUÇÃO'),
                MtSegments<String>(
                  keyPrefix: 'nowPlaying.customize.style',
                  value: settings.nowPlayingStyle,
                  items: const {
                    'classic': 'Clássico',
                    'vinyl': 'Vinil',
                    'cover_only': 'Só a capa',
                    'lyrics_only': 'Só letras',
                  },
                  onChanged: (value) => settings.updateVisual('style', value),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const ValueKey('nowPlaying.customize.lyrics'),
                  contentPadding: EdgeInsets.zero,
                  title: const UiText(
                    'Mostrar letras',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  value: settings.visualChoice('now_playing_content', '') ==
                      'side',
                  onChanged: (value) => settings.updateVisual(
                    'now_playing_content',
                    value ? 'side' : 'cover',
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('nowPlaying.customize.fill'),
                  contentPadding: EdgeInsets.zero,
                  title: const UiText(
                    'Cor da capa na janela toda',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  value: settings.visualBool('now_playing_fill'),
                  onChanged: (value) =>
                      settings.updateVisual('now_playing_fill', value),
                ),
                const SizedBox(height: 10),
                label('POSIÇÃO'),
                MtSegments<String>(
                  keyPrefix: 'nowPlaying.customize.position',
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
                const SizedBox(height: 18),
                label('CAPA'),
                MtSegments<String>(
                  keyPrefix: 'nowPlaying.customize.cover',
                  value: settings.visualChoice('cover_shape', 'rounded'),
                  items: const {
                    'rounded': 'Arredondada',
                    'square': 'Quadrada',
                    'circle': 'Circular',
                  },
                  onChanged: (value) =>
                      settings.updateVisual('cover_shape', value),
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => compact
          ? IconButton.outlined(
              key: const ValueKey('nowPlaying.customize'),
              tooltip: ui(context, 'Personalizar'),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              icon: const MtIcon(Icons.tune, size: 18),
            )
          : OutlinedButton.icon(
        key: const ValueKey('nowPlaying.customize'),
        style: OutlinedButton.styleFrom(
          foregroundColor: mtAccentText(context),
          minimumSize: const Size(0, 38),
          shape: const StadiumBorder(),
        ),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const MtIcon(Icons.tune, size: 18),
        label: const UiText('Personalizar'),
      ),
    );
  }
}

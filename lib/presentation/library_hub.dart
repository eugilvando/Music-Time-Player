import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../settings/app_settings.dart';
import 'auto_playlists.dart';
import 'design_tokens.dart';
import 'navigation.dart';
import 'playlists_dialog.dart';
import '../persistence/library_store.dart';
import 'now_playing_artwork.dart';
import 'design_icon.dart';
import 'media_card_size.dart';
import 'ui_language.dart';

class LibraryHub extends StatelessWidget {
  const LibraryHub({
    super.key,
    required this.tracks,
    required this.favorites,
    required this.onNavigate,
    required this.settings,
    this.recent,
    this.onPlay,
    this.store,
    this.onPlaylist,
  });
  final LibraryStore? store;
  final void Function(int)? onPlaylist;
  final Future<List<Track>> Function()? recent;
  final void Function(List<Track>, int)? onPlay;
  final List<Track> tracks;
  final Set<String> favorites;
  final ValueChanged<AppSection> onNavigate;
  final AppSettings settings;

  static const widths = {
    'Extra Small': 160.0,
    'Small': 200.0,
    'Medium': 240.0,
    'Large': 300.0,
    'Extra Large': 360.0,
  };
  static const colors = {
    AppSection.songs: Color(0xFFEB7766),
    AppSection.albums: Color(0xFF9C82E8),
    AppSection.artists: Color(0xFF46BBA2),
    AppSection.years: Color(0xFF64A8E5),
    AppSection.genres: Color(0xFFD8A646),
    AppSection.favorites: Color(0xFFE376A1),
    AppSection.playlists: Color(0xFF838DE5),
    AppSection.history: Color(0xFF54B8C4),
    AppSection.downloads: Color(0xFF7FB77E),
  };

  List<String> get visibleItems => settings.visualList(
    'library_hub_items',
    colors.keys.map((section) => section.name).toList(),
  );

  Future<void> organize(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AnimatedBuilder(
      animation: settings,
      builder: (context, _) => AlertDialog(
        title: Text(
          uiFormat(context, 'Organizar biblioteca', 'Organize library'),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                MediaCardSizePicker(
                  scope: MediaCardSizeScope(
                    value:
                        widths.containsKey(
                          settings.visualChoice(
                            'library_hub_card_size',
                            'Medium',
                          ),
                        )
                        ? settings.visualChoice(
                            'library_hub_card_size',
                            'Medium',
                          )
                        : 'Medium',
                    onChanged: (value) =>
                        settings.updateVisual('library_hub_card_size', value),
                    child: const SizedBox(),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  uiFormat(context, 'Cards visíveis', 'Visible cards'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  uiFormat(
                    context,
                    'Estas escolhas não alteram a sidebar.',
                    'These choices do not change the sidebar.',
                  ),
                ),
                const SizedBox(height: 8),
                for (final section in colors.keys)
                  CheckboxListTile(
                    key: ValueKey('library.visibility.${section.name}'),
                    contentPadding: EdgeInsets.zero,
                    title: UiText(section.label),
                    secondary: MtIcon(section.icon),
                    value: visibleItems.contains(section.name),
                    onChanged: (enabled) {
                      final selected = visibleItems.toSet();
                      if (enabled == true) {
                        selected.add(section.name);
                      } else {
                        selected.remove(section.name);
                      }
                      settings.updateVisual(
                        'library_hub_items',
                        colors.keys
                            .map((s) => s.name)
                            .where(selected.contains)
                            .toList(),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('library.organize.close'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(uiFormat(context, 'Concluir', 'Done')),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) {
      final choice = settings.visualChoice('library_hub_card_size', 'Medium');
      final width = widths[choice] ?? 240;
      // Card size changes the columns and the card's own scale.
      final scale = (width / 240).clamp(.7, 1.4);
      final padding = 22.0 * scale;
      final theme = Theme.of(context);
      final dark = theme.brightness == Brightness.dark;
      final albums = tracks
          .where((t) => t.album.isNotEmpty)
          .map((t) => '${t.albumArtist}|${t.album}')
          .toSet()
          .length;
      final artists = tracks.expand((t) => t.artistNames).toSet().length;
      final minutes =
          tracks.fold<int>(0, (sum, t) => sum + t.duration.inSeconds) ~/ 60;
      final counts = <AppSection, String>{
        AppSection.history: uiFormat(
          context,
          'Suas últimas reproduções',
          'Your recent listening',
        ),
        AppSection.songs: uiCount(context, tracks.length, 'música', 'músicas'),
        AppSection.albums: uiCount(context, albums, 'álbum', 'álbuns'),
        AppSection.artists: uiCount(context, artists, 'artista', 'artistas'),
        AppSection.years: uiCount(context, tracks.map((t) => t.year).whereType<int>().toSet().length, 'ano', 'anos'),
        AppSection.genres: uiCount(context, tracks.expand((t) => t.genreNames).toSet().length, 'gênero', 'gêneros'),
        AppSection.favorites: uiCount(context, tracks.where((t) => favorites.contains(t.id)).length, 'música favorita', 'músicas favoritas'),
        AppSection.playlists: uiFormat(
          context,
          'Suas seleções e descobertas',
          'Your selections and discoveries',
        ),
        AppSection.downloads: uiFormat(
          context,
          'Para ouvir offline',
          'Available offline',
        ),
      };
      return ListView(
        key: const PageStorageKey('library.overview'),
        padding: const EdgeInsets.all(24),
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final titleBlock = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(
                      'Biblioteca',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .4,
                        color: mtAccentText(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      uiFormat(
                        context,
                        'Sua coleção, em um só lugar',
                        'Your collection, all together',
                      ),
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontSize: 40,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      uiFormat(
                        context,
                        '${tracks.length} músicas · $albums álbuns · $artists artistas · ${minutes ~/ 60} h ${minutes % 60} min',
                        '${tracks.length} songs · $albums albums · $artists artists · ${minutes ~/ 60} h ${minutes % 60} min',
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              final organizeButton = OutlinedButton.icon(
                key: const ValueKey('library.organize'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => organize(context),
                icon: const MtIcon(Icons.tune, size: 16),
                label: Text(
                  uiFormat(
                    context,
                    'Organizar biblioteca',
                    'Organize library',
                  ),
                ),
              );
              if (box.maxWidth < 700) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    organizeButton,
                    const SizedBox(height: 16),
                    titleBlock,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 16),
                  organizeButton,
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          if (!colors.keys.any(
            (section) => visibleItems.contains(section.name),
          ))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                uiFormat(
                  context,
                  'Nenhum card selecionado. Use Organizar biblioteca para escolher os atalhos.',
                  'No cards selected. Use Organize library to choose your shortcuts.',
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, size) {
              final columns = math.max(
                1,
                ((size.maxWidth + 16) / (width + 16)).floor(),
              );
              final cardWidth = (size.maxWidth - 16 * (columns - 1)) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final section in colors.keys.where(
                    (s) => visibleItems.contains(s.name),
                  ))
                    for (final entry in [MapEntry(section, counts[section]!)])
                      SizedBox(
                        key: ValueKey('library.card.${entry.key.name}'),
                        width: cardWidth,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: Ink(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: colors[entry.key]!.withValues(
                                  alpha: dark ? .32 : .28,
                                ),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color.alphaBlend(
                                    colors[entry.key]!.withValues(
                                      alpha: dark ? .34 : .30,
                                    ),
                                    theme.colorScheme.surface,
                                  ),
                                  Color.alphaBlend(
                                    colors[entry.key]!.withValues(
                                      alpha: dark ? .16 : .14,
                                    ),
                                    theme.colorScheme.surface,
                                  ),
                                ],
                              ),
                            ),
                            child: InkWell(
                              onTap: () => onNavigate(entry.key),
                              child: Stack(
                                children: [
                                  Padding(
                                    padding: EdgeInsets.all(padding),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        MtIcon(
                                          entry.key.icon,
                                          size: 28 * scale,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                        SizedBox(height: 28 * scale),
                                        UiText(
                                          entry.key.label,
                                          style: TextStyle(
                                            fontFamily: MtDesign.headingFont,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 21 * scale,
                                            color:
                                                theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          entry.value,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
          if (recent != null) ...[
            const SizedBox(height: 32),
            Row(
              children: [
                Expanded(
                  child: UiText(
                    'Sua escuta recente',
                    style: TextStyle(
                      fontFamily: MtDesign.headingFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 26,
                      letterSpacing: -.26,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('library.recent.history'),
                  onPressed: () => onNavigate(AppSection.history),
                  child: const UiText('Ver histórico'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FutureBuilder<List<Track>>(
              future: recent!(),
              builder: (context, snapshot) {
                final seen = <String>{};
                final items = [
                  for (final t in snapshot.data ?? const <Track>[])
                    if (seen.add(t.id)) t,
                ].take(8).toList();
                return Wrap(
                  key: const ValueKey('library.recent'),
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      SizedBox(
                        width: 280,
                        child: Material(
                          color: theme.cardColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onPlay?.call(items, i),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox.square(
                                      dimension: 60,
                                      child: TrackCover(track: items[i]),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          items[i].title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          items[i].artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          if (store != null)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: AutoPlaylistShelf(
                store: store!,
                settings: settings,
                tracks: tracks,
                onPlay: (_, values) => onPlay?.call(values, 0),
              ),
            ),
          if (store != null)
            FutureBuilder<List<Map<String, Object?>>>(
              future: store!.playlists(),
              builder: (context, snapshot) {
                final lists = (snapshot.data ?? const <Map<String, Object?>>[])
                    .where((p) => ((p['track_count'] as num?) ?? 0) > 0)
                    .take(4)
                    .toList();
                if (lists.isEmpty) return const SizedBox.shrink();
                return Column(
                  key: const ValueKey('library.selections'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 32),
                    UiText(
                      'Suas seleções e descobertas',
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 26,
                        letterSpacing: -.26,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, box) {
                        final columns = box.maxWidth >= 800
                            ? 4
                            : box.maxWidth >= 420
                            ? 2
                            : 1;
                        final w = ((box.maxWidth - 24 * (columns - 1)) /
                                columns)
                            .floorToDouble();
                        return Wrap(
                          spacing: 24,
                          runSpacing: 24,
                          children: [
                            for (final p in lists)
                              SizedBox(
                                width: w,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () =>
                                      onPlaylist?.call(p['id'] as int),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AspectRatio(
                                        aspectRatio: 1,
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          child: PlaylistArtwork(
                                            store: store!,
                                            id: p['id'] as int,
                                            hasCover: p['has_cover'] == 1,
                                            revision: 0,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        p['name'] as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        uiCount(
                                          context,
                                          p['track_count'],
                                          'faixa',
                                          'faixas',
                                        ),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
        ],
      );
    },
  );
}

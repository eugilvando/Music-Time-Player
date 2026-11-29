import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../domain/track.dart';
import '../../library/catalog.dart';
import '../design_icon.dart';
import '../navigation.dart';
import '../ui_language.dart';
import 'mobile_catalog.dart';
import 'mobile_host.dart';
import 'mobile_sheets.dart';
import 'mobile_style.dart';

typedef OpenAlbum = void Function(String seed);

class MobileHome extends StatelessWidget {
  const MobileHome({
    super.key,
    required this.host,
    required this.catalog,
    required this.openPlayer,
    required this.openAlbum,
  });
  final MobileHost host;
  final MobileCatalog catalog;
  final VoidCallback openPlayer;
  final OpenAlbum openAlbum;

  /// Up to four mixes with tracks, in the order of the phone design.
  List<(String, String, List<Track>)> mixes(BuildContext context) {
    final all = catalog.data?.mixes ?? const <String, List<Track>>{};
    final result = <(String, String, List<Track>)>[];
    for (final name in [
      for (final key in all.keys)
        if (key.startsWith('Artist mix · ')) key,
      'Mix de favoritos',
      'Mix offline',
      'Redescobertas',
      'Descobertas da biblioteca',
      'Mix pessoal',
    ]) {
      final values = all[name];
      if (values == null || values.isEmpty || result.length == 4) continue;
      final artist = name.startsWith('Artist mix · ');
      result.add((
        artist ? 'Artist mix' : name,
        artist
            ? name.substring(13)
            : uiCount(context, values.length, 'faixa', 'faixas'),
        values,
      ));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final player = host.player;
    final current = player.current;
    final scale = mobileScale(context);
    final data = catalog.data;
    final suggestions = mixes(context);
    return ListView(
      key: const PageStorageKey('mobile.home'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        if (current != null) ...[
          Container(
            key: const ValueKey('mobile.now'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: mobileTint(context, .05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context).colorScheme.primary.withValues(
                  alpha: .28,
                ),
              ),
            ),
            child: Row(
              children: [
                Semantics(
                  button: true,
                  label: ui(context, 'Tocando agora'),
                  child: InkWell(
                    onTap: openPlayer,
                    child: MobileCover(
                      track: current,
                      covers: host.covers,
                      revision: host.revision,
                      size: 96,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UiText(
                        'Ouvindo agora',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: mobileHighlight(context),
                        ),
                      ),
                      Text(
                        current.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mobileTitle(context, 20),
                      ),
                      Text(
                        current.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mobileMuted(context, 13),
                      ),
                      const SizedBox(height: 8),
                      MobileButton(
                        label: player.playing ? 'Pausar' : 'Reproduzir',
                        filled: true,
                        onPressed: () => unawaited(player.toggle()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (data == null)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: catalog.failed
                  ? TextButton(
                      onPressed: catalog.retry,
                      child: const UiText(
                        'Não foi possível preparar o início. Tente novamente.',
                      ),
                    )
                  : const CircularProgressIndicator(),
            ),
          ),
        if (suggestions.isNotEmpty) ...[
          const MobileHeading('Feito para você'),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 84 * scale,
            ),
            itemCount: suggestions.length,
            itemBuilder: (context, i) {
              final (name, subtitle, values) = suggestions[i];
              return Material(
                color: mixColors[i % mixColors.length],
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => unawaited(
                    host.play(
                      values,
                      0,
                      title: name == 'Artist mix'
                          ? '${ui(context, name)} · $subtitle'
                          : ui(context, name),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ui(context, name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mobileTitle(context, 15).copyWith(
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xffe4e7e6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
        ],
        if (data != null && data.recent.isNotEmpty) ...[
          const MobileHeading('Adicionados recentemente'),
          const SizedBox(height: 10),
          SizedBox(
            height: 132 + 48 * scale,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => SizedBox(
                width: 132,
                child: AlbumTile(
                  host: host,
                  group: data.recent[i],
                  onTap: openAlbum,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class AlbumTile extends StatelessWidget {
  const AlbumTile({
    super.key,
    required this.host,
    required this.group,
    required this.onTap,
  });
  final MobileHost host;
  final CatalogGroup group;
  final OpenAlbum onTap;

  @override
  Widget build(BuildContext context) {
    final track =
        group.tracks.where((t) => t.hasArtwork).firstOrNull ??
        group.tracks.first;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onTap(group.tracks.first.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileCover(
            track: track,
            covers: host.covers,
            revision: host.revision,
          ),
          const SizedBox(height: 4),
          MobileLabel(group.name, track.albumArtistNames.join('; ')),
        ],
      ),
    );
  }
}

const _categories = [
  AppSection.songs,
  AppSection.artists,
  AppSection.genres,
  AppSection.years,
  AppSection.playlists,
  AppSection.favorites,
  AppSection.history,
  AppSection.insights,
];

class MobileLibrary extends StatelessWidget {
  const MobileLibrary({
    super.key,
    required this.host,
    required this.catalog,
    required this.openCategory,
    required this.openAlbum,
  });
  final MobileHost host;
  final MobileCatalog catalog;
  final ValueChanged<AppSection> openCategory;
  final OpenAlbum openAlbum;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = mobileScale(context);
      final width = max(0.0, (constraints.maxWidth - 54) / 2);
      final albums = catalog.data?.albums ?? const <CatalogGroup>[];
      return CustomScrollView(
        key: const PageStorageKey('mobile.library'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 64 * scale,
              ),
              itemCount: _categories.length,
              itemBuilder: (context, i) => Material(
                color: categoryColors[i],
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: ValueKey('mobile.category.${_categories[i].name}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => openCategory(_categories[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        ui(context, _categories[i].label),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: mobileTitle(context, 15).copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (albums.isNotEmpty)
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
              sliver: SliverToBoxAdapter(child: MobileHeading('Álbuns')),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                mainAxisExtent: width + 48 * scale,
              ),
              itemCount: albums.length,
              itemBuilder: (context, i) =>
                  AlbumTile(host: host, group: albums[i], onTap: openAlbum),
            ),
          ),
        ],
      );
    },
  );
}

class MobileSearch extends StatefulWidget {
  const MobileSearch({
    super.key,
    required this.host,
    required this.catalog,
    required this.openAlbum,
    required this.openEqualizer,
  });
  final MobileHost host;
  final MobileCatalog catalog;
  final OpenAlbum openAlbum;
  final VoidCallback openEqualizer;
  @override
  State<MobileSearch> createState() => _MobileSearchState();
}

class _MobileSearchState extends State<MobileSearch> {
  final input = TextEditingController();
  Timer? delay;
  String query = '';
  final _keys = <String, String>{};
  int _revision = -1;
  List<Track> _found = const [];
  Object? _searched;

  @override
  void dispose() {
    delay?.cancel();
    input.dispose();
    super.dispose();
  }

  List<Track> get results {
    final host = widget.host;
    if (_revision != host.revision) {
      _revision = host.revision;
      _keys.clear();
    }
    final words = searchKey(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isEmpty) return const [];
    final offline =
        host.settings.visualBool('offline_only', fallback: false)
        ? widget.catalog.data?.offline ?? const <String>{}
        : null;
    // Playback rebuilds this screen often; large libraries are filtered once.
    final searched = (query, host.revision, host.tracks.length, offline);
    if (searched == _searched) return _found;
    _searched = searched;
    return _found = host.tracks.where((t) {
      if (t.libraryHidden || (offline != null && !offline.contains(t.id))) {
        return false;
      }
      final key = _keys[t.id] ??= searchKey(
        '${t.title} ${t.artist} ${t.album}',
      );
      return words.every(key.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final values = results;
    final shown = min(values.length, 200);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            key: const ValueKey('mobile.search.field'),
            controller: input,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: ui(context, 'Músicas, álbuns, artistas'),
              prefixIcon: const MtIcon(Icons.search),
            ),
            onChanged: (value) {
              delay?.cancel();
              delay = Timer(const Duration(milliseconds: 200), () {
                if (mounted) setState(() => query = value);
              });
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            query.trim().isEmpty
                ? ui(context, 'Digite para buscar')
                : values.isEmpty
                ? ui(context, 'Nada encontrado. Tente outro termo.')
                : uiCount(context, values.length, 'faixa', 'faixas'),
            style: mobileMuted(context),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            itemCount: shown,
            itemBuilder: (context, i) => TrackRow(
              host: host,
              track: values[i],
              onTap: () => unawaited(host.play(values, i)),
              onMore: () => showTrackSheet(
                context,
                host,
                values[i],
                openAlbum: widget.openAlbum,
                openEqualizer: widget.openEqualizer,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.host,
    required this.track,
    required this.onTap,
    required this.onMore,
  });
  final MobileHost host;
  final Track track;
  final VoidCallback onTap, onMore;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(left: 20, right: 8, top: 6, bottom: 6),
      child: Row(
        children: [
          MobileCover(
            track: track,
            covers: host.covers,
            revision: host.revision,
            size: 44,
            radius: 8,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MobileLabel(
              track.title,
              track.artist,
              highlight: host.player.current?.id == track.id,
            ),
          ),
          MobileIcon(
            icon: Icons.more_horiz,
            label: 'Ações da faixa',
            onPressed: onMore,
          ),
        ],
      ),
    ),
  );
}

class MobileAlbum extends StatelessWidget {
  const MobileAlbum({
    super.key,
    required this.host,
    required this.catalog,
    required this.seed,
    required this.openAlbum,
    required this.openEqualizer,
  });
  final MobileHost host;
  final MobileCatalog catalog;
  final String seed;
  final OpenAlbum openAlbum;
  final VoidCallback openEqualizer;

  @override
  Widget build(BuildContext context) {
    final values = catalog.album(seed);
    if (values.isEmpty) {
      return const Center(child: UiText('Nenhum item encontrado.'));
    }
    final first = values.first;
    final title = first.album.isEmpty ? first.title : first.album;
    final downloaded = values.every(
      (t) => catalog.data?.offline.contains(t.id) ?? false,
    );
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: values.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: MobileCover(
                    track:
                        values.where((t) => t.hasArtwork).firstOrNull ?? first,
                    covers: host.covers,
                    revision: host.revision,
                    size: 200,
                    radius: 16,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: mobileTitle(context, 24),
                ),
                const SizedBox(height: 4),
                Text(
                  first.albumArtistNames.join('; '),
                  textAlign: TextAlign.center,
                  style: mobileMuted(context, 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: MobileButton(
                        label: 'Reproduzir',
                        filled: true,
                        onPressed: () =>
                            unawaited(host.selectionAction('play', values)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MobileButton(
                        label: 'Aleatório',
                        onPressed: () =>
                            unawaited(host.selectionAction('shuffle', values)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MobileButton(
                        label: downloaded ? 'Baixado' : 'Baixar',
                        onPressed: downloaded
                            ? null
                            : () => unawaited(
                                host.selectionAction('offline', values),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }
        final i = index - 1;
        final track = values[i];
        final current = host.player.current?.id == track.id;
        return InkWell(
          onTap: () => unawaited(host.play(values, i, title: title)),
          child: Padding(
            padding: const EdgeInsets.only(left: 20, right: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      '${track.trackNumber ?? i + 1}',
                      style: mobileMuted(context, 13),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: current ? mobileHighlight(context) : null,
                      ),
                    ),
                  ),
                  if (track.duration > Duration.zero)
                    Text(
                      mobileTime(track.duration),
                      style: mobileMuted(context),
                    ),
                  MobileIcon(
                    icon: Icons.more_horiz,
                    label: 'Ações da faixa',
                    onPressed: () => showTrackSheet(
                      context,
                      host,
                      track,
                      openAlbum: openAlbum,
                      openEqualizer: openEqualizer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// First use: the three ways of bringing music to the phone.
class MobileSetup extends StatelessWidget {
  const MobileSetup({
    super.key,
    required this.host,
    required this.connectOneDrive,
  });
  final MobileHost host;
  final VoidCallback connectOneDrive;

  Widget card(
    BuildContext context,
    String title,
    String help,
    VoidCallback onTap, {
    bool recommended = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Material(
      color: recommended ? mobileTint(context, .05) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          width: recommended ? 2 : 1,
          color: recommended
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (recommended)
                UiText(
                  'Recomendado',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: mobileHighlight(context),
                  ),
                ),
              UiText(title, style: mobileTitle(context, 19)),
              const SizedBox(height: 6),
              UiText(help, style: mobileMuted(context, 13)),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListView(
    key: const ValueKey('mobile.setup'),
    padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
    children: [
      UiText('Traga sua música', style: mobileTitle(context, 32)),
      const SizedBox(height: 12),
      UiText(
        'Escolha como começar. Você pode adicionar outras fontes depois.',
        style: mobileMuted(context, 14),
      ),
      const SizedBox(height: 22),
      card(
        context,
        'Importar backup do computador',
        'Catálogo, playlists, favoritos e histórico de um arquivo .mtbackup.',
        () => unawaited(host.restoreBackupFile()),
        recommended: true,
      ),
      card(
        context,
        'Conectar o OneDrive',
        'Entre com um código no navegador. Usa seu próprio Client ID.',
        connectOneDrive,
      ),
      card(
        context,
        'Músicas deste aparelho',
        'O Android vai pedir acesso aos arquivos de áudio.',
        () => unawaited(host.addMusicFolder()),
      ),
    ],
  );
}

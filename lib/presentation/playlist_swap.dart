import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../application/playlist_workshop.dart';
import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/song_versions.dart';
import 'design_icon.dart';
import 'dialog_fields.dart';
import 'page_wait.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// A place of a playlist: the song in it now, or its name when it is not in
/// the library.
typedef SwapPlace = ({Track? track, String title, String artist});

SongQuestion _ask(SwapPlace place) => (
  id: place.track?.id,
  title: place.title,
  artists: place.track == null
      ? [place.artist]
      : [
          ...place.track!.mainArtists,
          ...place.track!.albumArtistNames,
        ],
);

String? _kindOf(Track? track, String title) =>
    recordingKind(track?.title ?? title, track?.album ?? '');

/// "Studio", "Live"…; nothing when it is not known.
Widget? kindPill(BuildContext context, String? kind) {
  final (pt, en, tone) = switch (kind) {
    '' => ('Estúdio', 'Studio', tealTone),
    'live' => ('Ao vivo', 'Live', amberTone),
    'acoustic' => ('Acústica', 'Acoustic', roseTone),
    'remix' => ('Remix', 'Remix', violetTone),
    'instrumental' => ('Instrumental', 'Instrumental', blueTone),
    'demo' => ('Demo', 'Demo', clayTone),
    'karaoke' => ('Karaokê', 'Karaoke', plumTone),
    _ => ('', '', tealTone),
  };
  return pt.isEmpty ? null : TonePill(uiFormat(context, pt, en), tone);
}

/// Listens to a song without leaving the window; the second time it pauses.
/// Says whether it is playing.
typedef Listen = Future<bool> Function(Track track);

/// Another song for the place [position] of a playlist.
class SwapSongDialog extends StatefulWidget {
  const SwapSongDialog({
    super.key,
    required this.workshop,
    required this.place,
    required this.position,
    required this.here,
    this.onListen,
  });
  final PlaylistWorkshop workshop;
  final SwapPlace place;
  final int position;

  /// The songs of the playlist now, by their place.
  final List<String?> here;
  final Listen? onListen;
  @override
  State<SwapSongDialog> createState() => _SwapSongDialogState();
}

/// Songs by the words of their title, artist and album.
List<String> _words(CatalogIndex index, String text) {
  final words = searchKey(text).split(' ')..removeWhere((w) => w.isEmpty);
  return [
    for (final t
        in index.tracks
            .where(
              (t) =>
                  !t.libraryHidden &&
                  words.every(
                    searchKey('${t.title} ${t.artist} ${t.album}').contains,
                  ),
            )
            .take(80))
      t.id,
  ];
}

class _SwapSongDialogState extends State<SwapSongDialog> {
  final search = TextEditingController();
  CatalogIndex? index;
  List<SongVersion>? versions;
  List<String>? found;
  bool other = false, failed = false;
  String? pick, listening;
  int request = 0;
  Timer? soon;

  /// Without room for the times.
  bool get narrow => MediaQuery.sizeOf(context).width < 620;

  bool get searching => other || versions?.isEmpty == true;

  @override
  void initState() {
    super.initState();
    unawaited(read());
  }

  @override
  void dispose() {
    request++;
    soon?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> read() async {
    try {
      final all = await widget.workshop.index();
      final result = await widget.workshop.desk.ask(all, versionsOf, [
        _ask(widget.place),
      ]);
      if (!mounted) return;
      setState(() {
        index = all;
        versions = result.single;
        pick = versions!.firstOrNull?.id;
      });
      if (versions!.isEmpty) await find();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> find() async {
    final ticket = ++request, all = index;
    if (all == null) return;
    try {
      final ids = await widget.workshop.desk.ask(all, _words, search.text);
      if (!mounted || ticket != request) return;
      setState(() {
        found = [for (final id in ids) if (id != widget.place.track?.id) id];
        if (!found!.contains(pick)) pick = null;
      });
    } catch (_) {
      if (mounted && ticket == request) setState(() => found = const []);
    }
  }

  void turn(bool value) {
    setState(() {
      other = value;
      pick = value ? null : versions?.firstOrNull?.id;
    });
    if (value && found == null) unawaited(find());
  }

  String get note {
    final at = pick == null ? -1 : widget.here.indexOf(pick);
    return at >= 0
        ? uiFormat(
            context,
            'Esta música já está na posição ${at + 1}. Ela vai aparecer duas vezes.',
            'This song is already in position ${at + 1}. It will show up twice.',
          )
        : uiFormat(
            context,
            'Entra na mesma posição. Só vale depois de salvar.',
            'It goes in the same position. It counts only after you save.',
          );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final place = widget.place, track = place.track;
    final shown = searching
        ? [for (final id in found ?? const <String>[]) (id: id, kind: null)]
        : versions ?? const <SongVersion>[];
    final waiting = !failed && (searching ? found == null : versions == null);
    final pill = kindPill(context, _kindOf(track, place.title));
    return MtDialog(
      tone: tealTone,
      title: const UiText('Trocar música'),
      content: SizedBox(
        width: 780,
        height: min(560, MediaQuery.sizeOf(context).height * .66),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(22),
              ),
              child: DialogLine(
                picture: dialogCover(track, 52),
                title: place.title,
                detail: [
                  uiFormat(
                    context,
                    'Posição ${widget.position + 1}',
                    'Position ${widget.position + 1}',
                  ),
                  if (place.artist.isNotEmpty) place.artist,
                  if (track?.album.isNotEmpty ?? false) track!.album,
                ].join(' · '),
                end: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ?pill,
                    if (!narrow) ...[
                      const SizedBox(width: 12),
                      Text(clock(track?.duration ?? Duration.zero)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (versions?.isNotEmpty ?? false) ...[
              PillChoice<bool>(
                value: other,
                items: {
                  false:
                      '${ui(context, 'Outras versões')} · ${versions!.length}',
                  true: 'Outra música',
                },
                onChanged: turn,
              ),
              const SizedBox(height: 10),
            ] else if (versions != null) ...[
              UiText(
                'Você só tem esta versão',
                style: displayStyle(24, color: colors.onSurface),
              ),
              const SizedBox(height: 8),
            ],
            if (searching) ...[
              DialogSearch(
                key: const ValueKey('playlist.swap.search'),
                controller: search,
                hint: 'Músicas da biblioteca',
                autofocus: true,
                onChanged: (_) {
                  soon?.cancel();
                  soon = Timer(const Duration(milliseconds: 220), find);
                },
              ),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: waiting
                  ? const PageWait.rows()
                  : shown.isEmpty
                  ? const Center(child: UiText('Nada encontrado.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) => line(shown[i]),
                    ),
            ),
            if (pick != null) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(
                  note,
                  key: const ValueKey('playlist.swap.note'),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlist.swap.confirm'),
          onPressed: index?.byId[pick] == null
              ? null
              : () => Navigator.pop(context, index!.byId[pick]),
          child: Text(uiFormat(context, 'Trocar', 'Swap')),
        ),
      ],
    );
  }

  Widget line(SongVersion version) {
    final track = index?.byId[version.id];
    if (track == null) return const SizedBox.shrink();
    final on = pick == version.id, colors = Theme.of(context).colorScheme;
    final sounding = listening == track.id;
    final kind = searching ? _kindOf(track, '') : version.kind;
    // Among any songs, only what is not of the studio is worth saying.
    final pill = searching && kind == '' ? null : kindPill(context, kind);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: DialogLine(
        key: ValueKey('playlist.swap.${track.id}'),
        picture: dialogCover(track, 46),
        pictureSize: 46,
        // Of other versions, the album is what tells one from the other.
        title: searching || track.album.isEmpty ? track.title : track.album,
        detail: [
          if (searching) track.mainArtist else track.title,
          if (searching && track.album.isNotEmpty) track.album,
          if (track.year case final year?) '$year',
        ].join(' · '),
        selected: on,
        onTap: () => setState(() => pick = track.id),
        end: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?pill,
            if (!narrow) ...[
              const SizedBox(width: 12),
              Text(clock(track.duration)),
            ],
            if (widget.onListen case final listen?)
              IconButton(
                key: ValueKey('playlist.swap.listen.${track.id}'),
                tooltip: sounding
                    ? uiFormat(
                        context,
                        'Pausar ${track.title}',
                        'Pause ${track.title}',
                      )
                    : uiFormat(
                        context,
                        'Ouvir ${track.title}',
                        'Listen to ${track.title}',
                      ),
                onPressed: () async {
                  final playing = await listen(track);
                  if (mounted) {
                    setState(() => listening = playing ? track.id : null);
                  }
                },
                icon: MtIcon(sounding ? Icons.pause : Icons.play_arrow, size: 20),
              ),
            const SizedBox(width: 6),
            ExcludeSemantics(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: on ? colors.primary : colors.outline,
                    width: on ? 7 : 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Another version of several songs at once: what to put in each of
/// [places]. The studio is suggested for the ones that are not of it; for the
/// others, an edition of another album or any song may be chosen.
class SwapVersionsDialog extends StatefulWidget {
  const SwapVersionsDialog({
    super.key,
    required this.workshop,
    required this.places,
    required this.positions,
    required this.here,
    this.onListen,
  });
  final PlaylistWorkshop workshop;
  final List<SwapPlace> places;

  /// Where each of [places] is in the playlist.
  final List<int> positions;
  final List<String?> here;
  final Listen? onListen;
  @override
  State<SwapVersionsDialog> createState() => _SwapVersionsDialogState();
}

class _SwapVersionsDialogState extends State<SwapVersionsDialog> {
  /// How many other versions each place has; null until they are read.
  List<int>? others;

  /// What goes in each place, suggested or chosen.
  final next = <int, Track>{};
  final off = <int>{};
  bool failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(read());
  }

  Future<void> read() async {
    try {
      final all = await widget.workshop.index();
      final found = await widget.workshop.desk.ask(all, versionsOf, [
        for (final place in widget.places) _ask(place),
      ]);
      if (!mounted) return;
      setState(() {
        others = [for (final versions in found) versions.length];
        for (final (i, place) in widget.places.indexed) {
          if (place.track != null && _kindOf(place.track, '') == '') continue;
          final studio = found[i].where((v) => v.kind == '').firstOrNull;
          if (all.byId[studio?.id] case final track?) next[i] = track;
        }
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> choose(int i) async {
    final covers = coversOf(context);
    final track = await showDialog<Track>(
      context: context,
      builder: (_) => covers(
        SwapSongDialog(
          workshop: widget.workshop,
          place: widget.places[i],
          position: widget.positions[i],
          here: widget.here,
          onListen: widget.onListen,
        ),
      ),
    );
    if (track == null || !mounted) return;
    setState(() {
      next[i] = track;
      off.remove(i);
    });
  }

  Widget song(Track? track, String title, String detail) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: SizedBox.square(dimension: 46, child: dialogCover(track, 46)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Nothing suggested: what there is to choose from.
  Widget open(int i) {
    final n = others![i];
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: ValueKey('playlist.versions.choose.$i'),
        onPressed: () => choose(i),
        icon: MtIcon(n == 0 ? Icons.search : Icons.swap_horiz, size: 18),
        label: Text(
          n == 0
              ? uiFormat(context, 'Buscar outra faixa', 'Find another song')
              : n == 1
              ? uiFormat(context, 'Ver 1 outra versão', 'See 1 other version')
              : uiFormat(
                  context,
                  'Ver $n outras versões',
                  'See $n other versions',
                ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget line(int i, bool narrow) {
    final place = widget.places[i], track = next[i];
    final from = song(
      place.track,
      place.title,
      [
        if (place.artist.isNotEmpty) place.artist,
        if (place.track?.album.isNotEmpty ?? false) place.track!.album,
      ].join(' · '),
    );
    final to = track == null
        ? open(i)
        : Row(
            children: [
              Expanded(
                child: Opacity(
                  opacity: off.contains(i) ? .45 : 1,
                  child: song(
                    track,
                    track.title,
                    [
                      if (track.album.isNotEmpty)
                        track.album
                      else
                        track.mainArtist,
                      if (track.year case final year?) '$year',
                      clock(track.duration),
                    ].where((t) => t.isNotEmpty).join(' · '),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('playlist.versions.choose.$i'),
                tooltip: uiFormat(
                  context,
                  'Escolher outra no lugar de ${place.title}',
                  'Choose another in place of ${place.title}',
                ),
                onPressed: () => choose(i),
                icon: const MtIcon(Icons.search, size: 20),
              ),
              Semantics(
                label: uiFormat(
                  context,
                  'Trocar ${place.title}',
                  'Swap ${place.title}',
                ),
                child: Switch(
                  key: ValueKey('playlist.versions.$i'),
                  value: !off.contains(i),
                  onChanged: (on) =>
                      setState(() => on ? off.remove(i) : off.add(i)),
                ),
              ),
            ],
          );
    const arrow = MtIcon(Icons.arrow_forward, size: 20);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                from,
                const SizedBox(height: 10),
                Row(
                  children: [
                    arrow,
                    const SizedBox(width: 12),
                    Expanded(child: to),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: from),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: arrow,
                ),
                Expanded(flex: 5, child: to),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final going = {
      for (final MapEntry(:key, :value) in next.entries)
        if (!off.contains(key)) key: value,
    };
    return MtDialog(
      tone: tealTone,
      title: const UiText('Trocar versões'),
      content: SizedBox(
        width: 860,
        height: min(480, MediaQuery.sizeOf(context).height * .6),
        child: failed
            ? const Center(child: UiText('Não foi possível ler a biblioteca.'))
            : others == null
            ? const PageWait.rows()
            : LayoutBuilder(
                builder: (_, box) => ListView.separated(
                  itemCount: widget.places.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => line(i, box.maxWidth < 620),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlist.versions.confirm'),
          onPressed: going.isEmpty ? null : () => Navigator.pop(context, going),
          child: Text(
            [
              uiFormat(context, 'Trocar', 'Swap'),
              if (going.isNotEmpty) '${going.length}',
            ].join(' '),
          ),
        ),
      ],
    );
  }
}

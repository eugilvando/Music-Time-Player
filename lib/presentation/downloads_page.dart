import 'vivid_dialog.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../offline/download_manager.dart';
import '../settings/app_settings.dart';
import 'collection_browser.dart' show validOfflineFiles;
import 'design_icon.dart';
import 'design_tokens.dart';
import 'information_cards.dart';
import 'item_action_region.dart';
import 'now_playing_artwork.dart';
import 'settings_controls.dart';
import 'storage_settings.dart' show storageSize;
import 'ui_language.dart';
import 'palette.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

/// Downloads, automatic copies and what was asked to stay offline.
class OfflineCopies {
  const OfflineCopies({
    this.downloads = const [],
    this.cache = const [],
    this.selections = const [],
    this.playlists = const {},
    this.valid = const {},
  });
  final List<Map<String, Object?>> downloads, cache, selections;
  final Map<int, String> playlists;
  final Set<String> valid;

  static int size(Map<String, Object?> row) =>
      ((row['received'] ?? row['bytes']) as num?)?.toInt() ?? 0;

  List<Map<String, Object?>> get complete => [
    for (final row in downloads)
      if (row['status'] == 'complete' && valid.contains('download:${row['id']}'))
        row,
  ];
  List<Map<String, Object?>> get active => [
    for (final row in downloads)
      if (row['status'] == 'pending' || row['status'] == 'downloading') row,
  ];
  List<Map<String, Object?>> get stopped => [
    for (final row in downloads)
      if (row['status'] == 'failed' || row['status'] == 'paused') row,
  ];
  List<Map<String, Object?>> get cached => [
    for (final row in cache)
      if (valid.contains('cache:${row['track_id']}')) row,
  ];
}

/// Keeps [OfflineCopies] up to date for the page and for the summary.
mixin OfflineCopiesReader<W extends StatefulWidget> on State<W> {
  DownloadManager get manager;
  OfflineCopies copies = const OfflineCopies();
  bool loadingCopies = true, _reading = false, _again = false;
  String? copiesError;
  Timer? _next;

  void startCopies() {
    manager.addListener(_changed);
    manager.cache?.addListener(_changed);
    final known = manager.store.remembered.peek<OfflineCopies>('downloads');
    if (known != null) {
      copies = known;
      loadingCopies = false;
    }
    unawaited(refreshCopies());
  }

  void stopCopies() {
    _next?.cancel();
    manager.removeListener(_changed);
    manager.cache?.removeListener(_changed);
  }

  /// A download reports its progress many times a second; the list follows
  /// it once a second.
  void _changed() => _next ??= Timer(const Duration(seconds: 1), () {
    _next = null;
    unawaited(refreshCopies());
  });

  Future<void> refreshCopies() async {
    if (_reading) {
      _again = true;
      return;
    }
    _reading = true;
    try {
      final store = manager.store;
      final tasks = await store.downloadTasks(includeCovers: false);
      final cached =
          await manager.cache?.rows(validOnly: true) ??
          <Map<String, Object?>>[];
      final selected = await store.offlineSelections();
      final playlists = {
        for (final row in await store.playlists())
          row['id'] as int: row['name'] as String,
      };
      final valid = await compute(validOfflineFiles, [
        for (final row in tasks)
          if (row['status'] == 'complete' && row['download_path'] is String)
            <String, Object?>{
              'id': 'download:${row['id']}',
              'path': row['download_path'],
              if ((row['received'] as int) > 0) 'bytes': row['received'],
            },
        for (final row in cached)
          <String, Object?>{
            'id': 'cache:${row['track_id']}',
            'path': row['path'],
            'bytes': row['bytes'],
          },
      ]);
      final next = OfflineCopies(
        downloads: tasks,
        cache: cached,
        selections: selected,
        playlists: playlists,
        valid: valid,
      );
      store.remembered.put('downloads', next);
      if (mounted) {
        setState(() {
          copies = next;
          loadingCopies = false;
          copiesError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loadingCopies = false;
          copiesError = 'Não foi possível consultar os downloads.';
        });
      }
    } finally {
      _reading = false;
      if (_again && mounted) {
        _again = false;
        unawaited(refreshCopies());
      }
    }
  }
}

int _bytes(Iterable<Map<String, Object?>> rows) =>
    rows.fold(0, (sum, row) => sum + OfflineCopies.size(row));

/// Numbers of Settings → Storage. The files themselves are in Library →
/// Downloads.
class DownloadsSummary extends StatefulWidget {
  const DownloadsSummary({super.key, required this.manager, this.onOpen});
  final DownloadManager manager;
  final VoidCallback? onOpen;
  @override
  State<DownloadsSummary> createState() => _DownloadsSummaryState();
}

class _DownloadsSummaryState extends State<DownloadsSummary>
    with OfflineCopiesReader {
  @override
  DownloadManager get manager => widget.manager;
  @override
  void initState() {
    super.initState();
    startCopies();
  }

  @override
  void dispose() {
    stopCopies();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final complete = copies.complete, cached = copies.cached;
    final waiting = copies.active.length + copies.stopped.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loadingCopies) const LinearProgressIndicator(),
        if (copiesError != null) UiText(copiesError!),
        InformationCards(
          values: {
            'Faixas baixadas': '${complete.length}',
            'Tamanho dos downloads': storageSize(_bytes(complete), context),
            'Faixas em cache': '${cached.length}',
            'Tamanho do cache': storageSize(_bytes(cached), context),
          },
        ),
        if (waiting > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              uiFormat(
                context,
                waiting == 1
                    ? '1 download em andamento ou parado.'
                    : '$waiting downloads em andamento ou parados.',
                waiting == 1
                    ? '1 download running or stopped.'
                    : '$waiting downloads running or stopped.',
              ),
            ),
          ),
        if (widget.onOpen != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextButton.icon(
                key: const ValueKey('settings.storage.downloads'),
                onPressed: widget.onOpen,
                icon: const MtIcon(Icons.download, size: 18),
                label: const UiText('Ver os downloads na Biblioteca'),
              ),
            ),
          ),
      ],
    );
  }
}

/// Library → Downloads: what plays without internet, by track or by album.
class DownloadsPage extends StatefulWidget {
  const DownloadsPage({
    super.key,
    required this.manager,
    this.settings,
    this.tracks = const [],
    this.onPlay,
    this.onPlaylist,
    this.trackActions,
  });
  final DownloadManager manager;
  final AppSettings? settings;
  final List<Track> tracks;
  final void Function(List<Track>, int)? onPlay;
  final void Function(int)? onPlaylist;
  final Widget Function(Track)? trackActions;
  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage>
    with OfflineCopiesReader {
  /// `downloads`, `cache` or `selections`.
  String tab = 'downloads';
  String search = '';

  /// Search, order and grouping, folded until they are asked for.
  bool controls = false;
  String? error;
  late String sort, group;
  late bool descending;
  final expanded = <String>{};
  final searchController = TextEditingController();
  Map<String, Track> byId = {};

  @override
  DownloadManager get manager => widget.manager;

  @override
  void initState() {
    super.initState();
    final saved = (widget.settings?.visualChoice('downloads_order', '') ?? '')
        .split(':');
    sort = saved.first.isEmpty ? 'title' : saved.first;
    descending = saved.length > 1 && saved[1] == 'desc';
    group = widget.settings?.visualChoice('downloads_group', 'tracks') ??
        'tracks';
    byId = {for (final track in widget.tracks) track.id: track};
    startCopies();
  }

  @override
  void didUpdateWidget(DownloadsPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.tracks, widget.tracks) ||
        byId.length != widget.tracks.length) {
      byId = {for (final track in widget.tracks) track.id: track};
    }
  }

  @override
  void dispose() {
    stopCopies();
    searchController.dispose();
    super.dispose();
  }

  void setOrder(String value, bool down) {
    setState(() {
      sort = value;
      descending = down;
    });
    unawaited(
      widget.settings?.updateVisual(
            'downloads_order',
            '$value:${down ? 'desc' : 'asc'}',
          ) ??
          Future.value(),
    );
  }

  String idOf(Map<String, Object?> row) =>
      '${row['track_id'] ?? row['id']}';

  Track trackOf(Map<String, Object?> row) {
    final known = byId[idOf(row)];
    if (known != null) return known;
    if (row['track_id'] == null) return manager.store.trackFromRow(row);
    return Track(
      id: idOf(row),
      title: '${row['title'] ?? ''}',
      artist: '${row['artist'] ?? ''}',
    );
  }

  DateTime usedAt(Map<String, Object?> row) =>
      DateTime.tryParse('${row['last_played'] ?? row['cached_at'] ?? ''}') ??
      DateTime(1970);

  String day(Map<String, Object?> row) {
    final value = usedAt(row).toLocal();
    if (value.year < 1980) return '';
    String two(int n) => '$n'.padLeft(2, '0');
    return uiFormat(
      context,
      '${two(value.day)}/${two(value.month)}/${value.year}',
      '${value.year}-${two(value.month)}-${two(value.day)}',
    );
  }

  /// Rows found by the search, in the chosen order.
  List<(Map<String, Object?>, Track)> ordered(
    List<Map<String, Object?>> rows,
  ) {
    final words = search.trim().toLowerCase();
    final result = [
      for (final row in rows)
        if (trackOf(row) case final track
            when words.isEmpty ||
                '${track.title} ${track.artist} ${track.album}'
                    .toLowerCase()
                    .contains(words))
          (row, track),
    ];
    int text(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    result.sort((a, b) {
      final by = switch (sort) {
        'artist' => text(a.$2.artist, b.$2.artist),
        'album' => text(a.$2.album, b.$2.album),
        'size' => OfflineCopies.size(a.$1).compareTo(OfflineCopies.size(b.$1)),
        'used' => usedAt(a.$1).compareTo(usedAt(b.$1)),
        _ => 0,
      };
      final chosen = by != 0 ? by : text(a.$2.title, b.$2.title);
      return descending ? -chosen : chosen;
    });
    return result;
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => MtDialog(
          title: Text(title),
          content: SizedBox(width: 420, child: UiText(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const UiText('Remover'),
            ),
          ],
        ),
      ) ==
      true;

  String removeTitle(int count) => uiFormat(
    context,
    count == 1 ? 'Remover 1 download?' : 'Remover $count downloads?',
    count == 1 ? 'Remove 1 download?' : 'Remove $count downloads?',
  );

  Future<void> removeAll(List<String> ids, {required bool cached}) async {
    if (ids.isEmpty ||
        !await confirm(
          removeTitle(ids.length),
          'As músicas continuam na biblioteca e nas playlists. Só a cópia deste computador é apagada.',
        )) {
      return;
    }
    var kept = 0;
    for (final id in ids) {
      try {
        if (cached) {
          await manager.cache?.remove(id);
        } else {
          await manager.removePermanentTrack(id);
        }
      } catch (_) {
        kept++;
      }
    }
    await refreshCopies();
    if (mounted) {
      setState(
        () => error = kept == 0
            ? null
            : 'O que está tocando agora não foi removido.',
      );
    }
  }

  Widget iconButton(
    String tooltip,
    IconData icon,
    VoidCallback? onPressed, {
    Key? key,
  }) => IconButton(
    key: key,
    tooltip: ui(context, tooltip),
    icon: MtIcon(icon, size: 18),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    onPressed: onPressed,
  );

  TextStyle get muted => TextStyle(
    fontSize: 12,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  Widget line({
    required Widget art,
    required String title,
    required String detail,
    required List<Widget> trailing,
    VoidCallback? onTap,
    double indent = 0,
    Key? key,
  }) => ItemActionRegion(
    key: key,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + indent, 8, 8, 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.square(dimension: 44, child: art),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ...trailing,
          ],
        ),
      ),
      ),
    ),
  );

  Widget trackLine(
    (Map<String, Object?>, Track) item,
    List<Track> queue,
    int index,
    SongColumns fields, {
    bool nested = false,
    bool last = false,
  }) {
    final (row, track) = item;
    final cached = tab == 'cache';
    final id = idOf(row);
    final playing = manager.cache?.pinned == id;
    return Padding(
      key: ValueKey('downloads.track.$id'),
      padding: EdgeInsets.only(left: nested ? 40 : 0),
      child: SongLine(
        track: track,
        columns: fields,
        last: last,
        when: storageSize(OfflineCopies.size(row), context),
        detail: cached && day(row).isNotEmpty
            ? '${track.mainArtist} · ${ui(context, 'Último uso')} ${day(row)}'
            : null,
        actions: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.trackActions != null && byId.containsKey(id))
              widget.trackActions!(track)
            else
              const SizedBox(width: 40),
            iconButton(
              playing
                  ? 'Tocando agora'
                  : cached
                  ? 'Remover do cache'
                  : 'Remover download',
              Icons.delete_outline,
              playing ? null : () => removeAll([id], cached: cached),
              key: ValueKey('download.remove.$id'),
            ),
          ],
        ),
        onTap: widget.onPlay == null
            ? () {}
            : () => widget.onPlay!(queue, index),
      ),
    );
  }

  Widget albumLine(
    String key,
    List<(Map<String, Object?>, Track)> items,
  ) {
    final first = items.first.$2;
    final open = expanded.contains(key);
    return line(
      key: ValueKey('downloads.album.$key'),
      art: TrackCover(track: first, album: true, indicators: false),
      title: first.album.isEmpty ? ui(context, 'Sem álbum') : first.album,
      detail: [
        first.albumArtist.isEmpty ? first.artist : first.albumArtist,
        uiCount(context, items.length, 'faixa', 'faixas'),
      ].join(' · '),
      onTap: () => setState(() {
        if (!expanded.remove(key)) expanded.add(key);
      }),
      trailing: [
        Text(
          storageSize(_bytes(items.map((item) => item.$1)), context),
          style: muted,
        ),
        const SizedBox(width: 8),
        iconButton(
          'Remover os downloads do álbum',
          Icons.delete_outline,
          () => removeAll([
            for (final item in items) idOf(item.$1),
          ], cached: tab == 'cache'),
        ),
        MtIcon(open ? Icons.expand_less : Icons.expand_more, size: 20),
        const SizedBox(width: 8),
      ],
    );
  }

  /// Downloads waiting, running, paused or failed, above the list.
  Widget? inProgress() {
    final active = copies.active, stopped = copies.stopped;
    // Up to two are already in the card.
    if (tab != 'downloads' || active.length + stopped.length < 3) return null;
    Widget task(Map<String, Object?> row) {
      final track = trackOf(row);
      final status = row['status'];
      final total = (row['total'] as num?)?.toInt() ?? 0;
      final received = OfflineCopies.size(row);
      final id = idOf(row);
      return line(
        key: ValueKey('downloads.task.$id'),
        art: TrackCover(track: track, indicators: false),
        title: track.title,
        detail: [
          ui(context, switch (status) {
            'failed' => 'Falhou',
            'paused' => 'Pausado',
            'pending' => 'Na fila',
            _ => 'Baixando',
          }),
          track.mainArtist,
        ].join(' · '),
        trailing: [
          if (status == 'downloading')
            SizedBox(
              width: 96,
              child: LinearProgressIndicator(
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
                value: total > 0 ? (received / total).clamp(0, 1) : null,
              ),
            ),
          const SizedBox(width: 8),
          if (status == 'downloading')
            iconButton('Pausar', Icons.pause, () => manager.pause(id))
          else if (status != 'pending')
            iconButton(
              'Tentar novamente',
              Icons.refresh,
              () => manager.retry(id),
            ),
        ],
      );
    }

    final rows = [...active, ...stopped];
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: PaperPanel(
      radius: 32,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (active.isNotEmpty)
                        '${active.length} ${ui(context, 'em andamento')}',
                      if (stopped.isNotEmpty)
                        '${stopped.length} ${ui(context, stopped.length == 1 ? 'parado' : 'parados')}',
                    ].join(' · '),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (stopped.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      for (final row in stopped) {
                        await manager.retry(idOf(row));
                      }
                    },
                    child: const UiText('Retomar todos'),
                  ),
                if (active.isNotEmpty && !manager.running)
                  TextButton(
                    onPressed: manager.process,
                    child: const UiText('Continuar'),
                  ),
              ],
            ),
          ),
          for (final row in rows.take(6)) task(row),
          if (rows.length > 6)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                uiFormat(
                  context,
                  'Mais ${rows.length - 6} na fila',
                  '${rows.length - 6} more in the queue',
                ),
                style: muted,
              ),
            ),
        ],
      ),
      ),
    );
  }

  /// What is ready, what is coming and the room all of it takes.
  Widget cards() {
    final complete = copies.complete, cached = copies.cached;
    final active = copies.active, stopped = copies.stopped;
    final albums = {
      for (final row in complete)
        if (trackOf(row) case final t when t.album.isNotEmpty)
          '${t.albumArtist.isEmpty ? t.artist : t.albumArtist}|${t.album}',
    }.length;
    final down = _bytes(complete), auto = _bytes(cached);
    final night = nightTone(context);
    final ready = VividCard(
      key: const ValueKey('downloads.card.ready'),
      tone: tealTone,
      onTap: complete.isEmpty || widget.onPlay == null
          ? null
          : () => widget.onPlay!([for (final row in complete) trackOf(row)], 0),
      art: [
        Positioned(
          right: 4,
          bottom: -26,
          child: MtIcon(Icons.download, size: 200, color: tealTone.ghost),
        ),
      ],
      children: [
        Positioned(
          left: 28,
          right: 24,
          top: 26,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                uiFormat(
                  context,
                  'Prontas para ouvir offline',
                  'Ready to play offline',
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: tealTone.ink,
                ),
              ),
              const SizedBox(height: 6),
              BigNumber(
                thousands(context, complete.length),
                104,
                tealTone.ink,
              ),
              const SizedBox(height: 8),
              if (albums > 0)
                Text(
                  uiFormat(
                    context,
                    'faixas de ${albums == 1 ? '1 álbum' : '$albums álbuns'}',
                    'tracks from ${albums == 1 ? '1 album' : '$albums albums'}',
                  ),
                  style: TextStyle(fontSize: 14, color: tealTone.ink),
                ),
            ],
          ),
        ),
      ],
    );
    final rows = [...active, ...stopped];
    Widget task(Map<String, Object?> row) {
      final track = trackOf(row);
      final id = idOf(row), status = row['status'];
      final total = (row['total'] as num?)?.toInt() ?? 0;
      final share = total > 0
          ? (OfflineCopies.size(row) / total).clamp(0.0, 1.0)
          : 0.0;
      final running = status == 'downloading' || status == 'pending';
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          children: [
            ToneCover(track, 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: amberTone.ink,
                          ),
                        ),
                      ),
                      Text(
                        switch (status) {
                          'failed' => ui(context, 'Falhou'),
                          'paused' => ui(context, 'Pausado'),
                          'pending' => ui(context, 'Na fila'),
                          _ => '${(share * 100).round()}%',
                        },
                        style: TextStyle(fontSize: 13, color: amberTone.ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    color: amberTone.ink,
                    backgroundColor: amberTone.ghost,
                    value: status == 'downloading' && total == 0 ? null : share,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PlayDot(
              key: ValueKey('downloads.card.task.$id'),
              tooltip: running ? 'Pausar' : 'Tentar novamente',
              icon: running ? Icons.pause : Icons.refresh,
              size: 40,
              onPressed: () => running ? manager.pause(id) : manager.retry(id),
            ),
          ],
        ),
      );
    }

    final coming = rows.isEmpty
        ? null
        : VividCard(
            key: const ValueKey('downloads.card.active'),
            tone: amberTone,
            children: [
              Positioned(
                left: 28,
                right: 24,
                top: 22,
                bottom: 8,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              active.isEmpty
                                  ? uiFormat(context, 'Parados', 'Stopped')
                                  : uiFormat(
                                      context,
                                      'Baixando agora',
                                      'Downloading now',
                                    ),
                              maxLines: 1,
                              style: displayStyle(26, color: amberTone.ink),
                            ),
                          ),
                          if (rows.length > 2)
                            Text(
                              uiFormat(
                                context,
                                'Mais ${rows.length - 2} na fila',
                                '${rows.length - 2} more in the queue',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                color: amberTone.ink,
                              ),
                            ),
                        ],
                      ),
                      for (final row in rows.take(2)) task(row),
                    ],
                  ),
                ),
              ),
            ],
          );
    Widget legend(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 13, color: night.ink)),
      ],
    );
    final mint = vividColor(const Color(0xff53c2ae)),
        lilac = vividColor(const Color(0xffc9b6ff));
    final space = VividCard(
      key: const ValueKey('downloads.card.space'),
      tone: night,
      children: [
        Positioned(
          left: 28,
          right: 28,
          top: 26,
          bottom: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                uiFormat(context, 'Espaço usado', 'Space used'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: night.ink,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: BigNumber(
                    storageSize(down + auto, context),
                    64,
                    night.ink,
                  ),
                ),
              ),
              if (down + auto > 0)
                ExcludeSemantics(
                  child: Row(
                    spacing: 4,
                    children: [
                      for (final (bytes, color) in [
                        (down, mint),
                        (auto, lilac),
                      ])
                        if (bytes > 0)
                          Expanded(
                            flex: math.max(1, bytes * 1000 ~/ (down + auto)),
                            child: Container(
                              height: 20,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  legend(mint, 'Downloads ${storageSize(down, context)}'),
                  legend(lilac, 'Cache ${storageSize(auto, context)}'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final shown = [ready, ?coming, space];
    return EvenGrid(
      least: 300,
      most: shown.length,
      row: 240,
      full: true,
      children: shown,
    );
  }

  /// Collections kept offline as a whole. Single tracks are in the list.
  List<Map<String, Object?>> get collections => [
    for (final row in copies.selections)
      if (!'${row['selection']}'.startsWith('track:')) row,
  ];

  /// The tracks of the selections that were opened.
  final selectionTracks = <String, List<String>>{};

  Future<void> toggleSelection(String id) async {
    if (expanded.contains(id)) {
      setState(() => expanded.remove(id));
      return;
    }
    final ids = await manager.store.offlineSelectionTracks(id);
    if (!mounted) return;
    setState(() {
      selectionTracks[id] = ids;
      expanded.add(id);
    });
  }

  /// What is known of the tracks of an opened selection.
  List<(Map<String, Object?>, Track)> selectionItems(String id) {
    final kept = {for (final row in copies.downloads) idOf(row): row};
    return [
      for (final track in selectionTracks[id] ?? const <String>[])
        if (kept[track] case final row?)
          (row, trackOf(row))
        else if (byId[track] case final known?)
          (<String, Object?>{'id': track}, known),
    ];
  }

  Widget selectionLine(Map<String, Object?> row) {
    final id = '${row['selection']}';
    final open = expanded.contains(id);
    final cut = id.indexOf(':');
    final kind = cut < 0 ? '' : id.substring(0, cut);
    final rest = cut < 0 ? id : id.substring(cut + 1);
    final playlist = kind == 'playlist' ? int.tryParse(rest) : null;
    final name = switch (kind) {
      'playlist' =>
        copies.playlists[playlist] ?? ui(context, 'Playlist removida'),
      'selection' => ui(context, 'Faixas escolhidas'),
      _ => rest,
    };
    return line(
      key: ValueKey('downloads.selection.$id'),
      art: ColoredBox(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .08),
        child: Center(
          child: MtIcon(switch (kind) {
            'playlist' => Icons.playlist_play,
            'album' => Icons.album,
            'artist' || 'artists' => Icons.person,
            _ => Icons.checklist,
          }, size: 22),
        ),
      ),
      title: name,
      detail: uiCount(context, row['count'], 'faixa', 'faixas'),
      onTap: playlist == null || widget.onPlaylist == null
          ? () => toggleSelection(id)
          : () => widget.onPlaylist!(playlist),
      trailing: [
        iconButton('Não manter offline', Icons.delete_outline, () async {
          if (await confirm(
            name,
            'Deixa de manter estas faixas offline. As que você baixou por outra playlist ou seleção continuam.',
          )) {
            await manager.unselect(id);
            await refreshCopies();
          }
        }),
        iconButton(
          open ? 'Esconder as faixas' : 'Ver as faixas',
          open ? Icons.expand_less : Icons.expand_more,
          () => toggleSelection(id),
          key: ValueKey('downloads.selection.open.$id'),
        ),
      ],
    );
  }

  Widget heading(int count, int bytes) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeading(
        'Downloads',
        controls: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: MtSegments<String>(
            keyPrefix: 'downloads.tab',
            value: tab,
            items: {
              'downloads': 'Baixados',
              if (collections.isNotEmpty || tab == 'selections')
                'selections': 'Playlists e seleções',
              'cache': 'Cache automático',
            },
            onChanged: (value) => setState(() {
              tab = value;
              error = null;
            }),
                ),
              ),
              if (tab != 'selections') ...[
                const SizedBox(width: 8),
                RoundButton(
                  key: const ValueKey('downloads.controls.toggle'),
                  tooltip: 'Busca e ordenação',
                  selected: controls,
                  size: 40,
                  icon: controls ? Icons.expand_less : Icons.tune,
                  onPressed: () => setState(() {
                    controls = !controls;
                    // Hidden, a search would keep files out of sight.
                    if (!controls) {
                      search = '';
                      searchController.clear();
                    }
                  }),
                ),
              ],
            ],
          ),
      ),
      const SizedBox(height: 24),
      cards(),
      const SizedBox(height: 24),
      if (tab != 'selections') ...[
        if (controls) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              height: 40,
              child: TextField(
                key: const ValueKey('downloads.search'),
                controller: searchController,
                onChanged: (value) => setState(() => search = value),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  hintText: ui(context, 'Buscar nos downloads'),
                  prefixIcon: const Padding(
                    padding: EdgeInsets.all(10),
                    child: MtIcon(Icons.search, size: 18),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 170,
              child: MtSelect<String>(
                key: ValueKey('downloads.sort.$sort'),
                value: sort == 'used' && tab != 'cache' ? 'title' : sort,
                items: {
                  'title': 'Título',
                  'artist': 'Artista',
                  'album': 'Álbum',
                  'size': 'Tamanho',
                  if (tab == 'cache') 'used': 'Último uso',
                },
                onChanged: (value) => setOrder(value, descending),
              ),
            ),
            IconButton(
              key: const ValueKey('downloads.direction'),
              tooltip: ui(
                context,
                descending ? 'Ordem decrescente' : 'Ordem crescente',
              ),
              icon: MtIcon(
                descending ? Icons.arrow_downward : Icons.arrow_upward,
              ),
              onPressed: () => setOrder(sort, !descending),
            ),
            MtSegments<String>(
              keyPrefix: 'downloads.group',
              value: group,
              items: const {'tracks': 'Faixas', 'albums': 'Álbuns'},
              onChanged: (value) {
                setState(() => group = value);
                widget.settings?.updateVisual('downloads_group', value);
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                '${uiCount(context, count, 'faixa', 'faixas')} · ${storageSize(bytes, context)}'
                '${tab == 'cache' ? ' · ${ui(context, 'some após 30 dias sem uso ou no limite de espaço')}' : ''}',
                key: const ValueKey('downloads.total'),
                maxLines: 2,
                style: muted.copyWith(fontSize: 13),
              ),
            ),
            if (count > 0)
              OutlinedButton.icon(
                key: ValueKey('downloads.clear.$tab'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => removeAll([
                  for (final item in ordered(
                    tab == 'cache' ? copies.cached : copies.complete,
                  ))
                    if (manager.cache?.pinned != idOf(item.$1)) idOf(item.$1),
                ], cached: tab == 'cache'),
                icon: const MtIcon(Icons.delete_outline, size: 18),
                label: UiText(
                  search.trim().isEmpty ? 'Remover tudo' : 'Remover encontrados',
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
      if (error != null || copiesError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: UiText(
            error ?? copiesError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (loadingCopies) return const Center(child: CircularProgressIndicator());
    final cached = tab == 'cache';
    final rows = tab == 'selections'
        ? const <(Map<String, Object?>, Track)>[]
        : ordered(cached ? copies.cached : copies.complete);
    final queue = [for (final item in rows) item.$2];
    final lines = <Widget Function(SongColumns fields)>[];
    if (tab == 'selections') {
      for (final row in collections) {
        lines.add((_) => selectionLine(row));
        final id = '${row['selection']}';
        if (!expanded.contains(id)) continue;
        final items = selectionItems(id);
        final chosen = [for (final item in items) item.$2];
        for (var i = 0; i < items.length; i++) {
          lines.add(
            (fields) => KeyedSubtree(
              key: ValueKey('$id.$i'),
              child: trackLine(items[i], chosen, i, fields, nested: true),
            ),
          );
        }
      }
    } else if (group == 'albums') {
      final albums = <String, List<(Map<String, Object?>, Track)>>{};
      for (final item in rows) {
        final track = item.$2;
        final owner = track.albumArtist.isEmpty
            ? track.artist
            : track.albumArtist;
        (albums['${track.album.isEmpty ? '' : owner}|${track.album}'] ??= [])
            .add(item);
      }
      final order = albums.entries.toList();
      if (sort == 'size') {
        order.sort((a, b) {
          final by = _bytes(a.value.map((item) => item.$1))
              .compareTo(_bytes(b.value.map((item) => item.$1)));
          return descending ? -by : by;
        });
      } else if (sort == 'title' || sort == 'album') {
        order.sort((a, b) {
          final by = a.value.first.$2.album.toLowerCase()
              .compareTo(b.value.first.$2.album.toLowerCase());
          return descending ? -by : by;
        });
      }
      for (final album in order) {
        lines.add((_) => albumLine(album.key, album.value));
        if (!expanded.contains(album.key)) continue;
        final tracks = List.of(album.value)
          ..sort((a, b) => compareAlbumPlace(a.$2, b.$2));
        final albumQueue = [for (final item in tracks) item.$2];
        for (var i = 0; i < tracks.length; i++) {
          lines.add(
            (fields) =>
                trackLine(tracks[i], albumQueue, i, fields, nested: true),
          );
        }
      }
    } else {
      for (var i = 0; i < rows.length; i++) {
        lines.add(
          (fields) => trackLine(
            rows[i],
            queue,
            i,
            fields,
            last: i == rows.length - 1,
          ),
        );
      }
    }
    final waiting = inProgress();
    final songs = tab != 'selections' && group != 'albums';
    return LayoutBuilder(
      builder: (context, box) {
        final fields = SongColumns(
          box.maxWidth - 48,
          year: false,
          genre: false,
          time: false,
        );
        return CustomScrollView(
      key: PageStorageKey('downloads.$tab'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, TopInset.of(context) + 12, 24, 0),
            child: heading(
              rows.length,
              _bytes(rows.map((item) => item.$1)),
            ),
          ),
        ),
        SliverPadding(
          padding: dockPadding(context, const EdgeInsets.fromLTRB(24, 0, 24, 24)),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (waiting != null) SliverToBoxAdapter(child: waiting),
              if (lines.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: search.trim().isNotEmpty
                        ? Icons.search
                        : Icons.download,
                    tone: tealTone,
                    text: search.trim().isNotEmpty
                        ? 'Nada encontrado nos downloads.'
                        : cached
                        ? 'O cache guarda sozinho o que você ouve e as próximas da fila.'
                        : 'Nada baixado ainda. Use Disponibilizar offline no menu de uma faixa, álbum ou playlist.',
                  ),
                )
              else
                PanelSliver(
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      if (songs && fields.wide)
                        SliverToBoxAdapter(
                          child: SongHeader(
                            fields,
                            when: 'Tamanho',
                            tail: 84,
                          ),
                        ),
                      SliverList.builder(
                        itemCount: lines.length,
                        itemBuilder: (_, i) => lines[i](fields),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
        );
      },
    );
  }
}

/// Disc and track order inside an album.
int compareAlbumPlace(Track a, Track b) {
  final disc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
  if (disc != 0) return disc;
  final place = (a.trackNumber ?? 9999).compareTo(b.trackNumber ?? 9999);
  return place != 0
      ? place
      : a.title.toLowerCase().compareTo(b.title.toLowerCase());
}

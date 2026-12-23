import 'vivid_dialog.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart' show searchKey;
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'artist_portrait.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

/// One time a song was played.
class _Play {
  const _Play(this.track, this.at, this.heard);
  final Track track;
  final DateTime at;
  final Duration heard;
}

/// Library → History: what was played, day by day.
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.store,
    required this.onPlay,
    required this.trackActions,
    this.settings,
    this.onArtist,
  });
  final LibraryStore store;
  final Future<void> Function(List<Track>, int) onPlay;
  final Widget Function(Track) trackActions;
  final AppSettings? settings;

  /// Opens the artist of this song.
  final void Function(Track track)? onArtist;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const periods = {
    7: 'Últimos 7 dias',
    30: 'Últimos 30 dias',
    90: 'Últimos 3 meses',
    3650: 'Tudo',
  };
  int days = 7;

  /// Until the person picks a period, the first one with something in it.
  bool automatic = true;
  bool searching = false;
  String search = '';
  final input = TextEditingController();

  /// Days shown with all their songs.
  final opened = <DateTime>{};
  List<_Play>? plays;
  bool failed = false;
  int request = 0;

  String get cacheName => 'history.$days';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final ticket = ++request;
    final reads = widget.store.remembered;
    final known = reads.peek<List<Map<String, Object?>>>(cacheName);
    if (known != null) plays = decode(known);
    final now = DateTime.now();
    final since = DateTime(now.year, now.month, now.day - days + 1);
    try {
      // The long periods can be thousands of rows: they are not kept.
      final rows = days > 30
          ? await widget.store.historySince(since)
          : await reads.read(
              cacheName,
              () => widget.store.historySince(since),
              version: widget.store.historyVersion,
            );
      if (!mounted || ticket != request) return;
      if (automatic && rows.isEmpty && days < periods.keys.last) {
        final order = periods.keys.toList();
        days = order[order.indexOf(days) + 1];
        unawaited(load());
        return;
      }
      setState(() {
        plays = decode(rows);
        failed = false;
      });
    } catch (_) {
      if (mounted && ticket == request) setState(() => failed = plays == null);
    }
  }

  List<_Play> decode(List<Map<String, Object?>> rows) => [
    for (final row in rows)
      if (DateTime.tryParse('${row['started_at'] ?? ''}')?.toLocal()
          case final at?)
        _Play(
          widget.store.trackFromRow(row),
          at,
          Duration(milliseconds: (row['listened_ms'] as num?)?.toInt() ?? 0),
        ),
  ];

  static DateTime dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

  /// Today, yesterday, the weekday or the date.
  String dayName(DateTime day) {
    final now = dayOf(DateTime.now());
    final ago = now.difference(day).inHours / 24;
    if (ago < .6) return uiFormat(context, 'Hoje', 'Today');
    if (ago < 1.6) return uiFormat(context, 'Ontem', 'Yesterday');
    if (ago < 6.6) {
      final (pt, en) = const [
        ('Segunda', 'Monday'),
        ('Terça', 'Tuesday'),
        ('Quarta', 'Wednesday'),
        ('Quinta', 'Thursday'),
        ('Sexta', 'Friday'),
        ('Sábado', 'Saturday'),
        ('Domingo', 'Sunday'),
      ][day.weekday - 1];
      return uiFormat(context, pt, en);
    }
    final (pt, en) = const [
      ('jan', 'Jan'),
      ('fev', 'Feb'),
      ('mar', 'Mar'),
      ('abr', 'Apr'),
      ('mai', 'May'),
      ('jun', 'Jun'),
      ('jul', 'Jul'),
      ('ago', 'Aug'),
      ('set', 'Sep'),
      ('out', 'Oct'),
      ('nov', 'Nov'),
      ('dez', 'Dec'),
    ][day.month - 1];
    final year = day.year == now.year ? '' : ' ${day.year}';
    return uiFormat(context, '${day.day} de $pt$year', '$en ${day.day}$year');
  }

  String span(Iterable<_Play> plays) {
    final minutes = plays
        .fold(Duration.zero, (sum, p) => sum + p.heard)
        .inMinutes;
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60} h ${minutes % 60} min';
  }

  String songs(int n) =>
      '${thousands(context, n)} ${ui(context, n == 1 ? 'faixa' : 'faixas')}';

  String two(int n) => '$n'.padLeft(2, '0');

  Future<void> playAll(List<_Play> plays, [int index = 0]) =>
      widget.onPlay([for (final p in plays) p.track], index);

  /// Everything listed, once each, as a playlist.
  Future<void> createPlaylist(List<_Play> shown) async {
    final now = DateTime.now();
    final field = TextEditingController(
      text: uiFormat(
        context,
        'Ouvidas até ${two(now.day)}/${two(now.month)}',
        'Played until ${now.year}-${two(now.month)}-${two(now.day)}',
      ),
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => MtDialog(
        title: const UiText('Criar playlist'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: field,
            autofocus: true,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: ui(context, 'Nome da playlist'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = field.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const UiText('Salvar'),
          ),
        ],
      ),
    );
    field.dispose();
    if (name == null || !mounted) return;
    final ids = {for (final p in shown) p.track.id};
    final messenger = ScaffoldMessenger.maybeOf(context);
    final done = uiFormat(
      context,
      'Playlist criada com ${ids.length == 1 ? '1 faixa' : '${ids.length} faixas'}.',
      'Playlist created with ${ids.length == 1 ? '1 track' : '${ids.length} tracks'}.',
    );
    final id = await widget.store.createPlaylist(name);
    await widget.store.appendTracksToPlaylist(id, ids.toList());
    messenger?.showSnackBar(Notice(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final all = plays;
    if (all == null) {
      return failed
          ? EmptyState(
              icon: Icons.refresh,
              text: 'Não foi possível carregar o histórico.',
              action: 'Tentar novamente',
              onAction: load,
            )
          : const Center(child: CircularProgressIndicator());
    }
    final words = searchKey(search.trim());
    final shown = words.isEmpty
        ? all
        : [
            for (final p in all)
              if (searchKey(
                '${p.track.title} ${p.track.artist} ${p.track.album}',
              ).contains(words))
                p,
          ];
    final byDay = <DateTime, List<_Play>>{};
    for (final p in shown) {
      byDay.putIfAbsent(dayOf(p.at), () => []).add(p);
    }
    final order = byDay.keys.toList();
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 48;
        return CustomScrollView(
          key: const PageStorageKey('history'),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                24,
                TopInset.of(context) + 12,
                24,
                0,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(child: heading(all, shown)),
                  if (all.isEmpty)
                    SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.history,
                        tone: amberTone,
                        text: days >= 3650
                            ? 'Ouça músicas para preencher o histórico.'
                            : 'Nada tocou neste período.',
                      ),
                    )
                  else ...[
                    if (words.isEmpty)
                      SliverToBoxAdapter(child: cards(all, byDay)),
                    SliverToBoxAdapter(
                      child: SectionTitle(
                        uiFormat(context, 'Dia a dia', 'Day by day'),
                        trailing: period(),
                      ),
                    ),
                    if (order.isEmpty)
                      const SliverToBoxAdapter(
                        child: EmptyState(
                          icon: Icons.search,
                          text: 'Nenhuma faixa corresponde à busca.',
                        ),
                      ),
                    SliverList.separated(
                      itemCount: order.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 20),
                      itemBuilder: (_, i) =>
                          day(order[i], byDay[order[i]]!, i, width),
                    ),
                  ],
                  if (all.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(child: period()),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(height: DockInset.of(context) + 24),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget period() => SizedBox(
    width: 200,
    child: MtSelect<int>(
      key: const ValueKey('history.period'),
      value: days,
      items: periods,
      onChanged: (value) {
        setState(() {
          automatic = false;
          days = value;
          opened.clear();
        });
        load();
      },
    ),
  );

  Widget heading(List<_Play> all, List<_Play> shown) => PageHeading(
    'Histórico',
    about: uiFormat(
      context,
      '${thousands(context, all.length)} ${all.length == 1 ? 'reprodução' : 'reproduções'}${days >= 3650 ? '' : ' nos últimos $days dias'}',
      '${thousands(context, all.length)} ${all.length == 1 ? 'play' : 'plays'}${days >= 3650 ? '' : ' in the last $days days'}',
    ),
    controls: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (searching)
          SizedBox(
            width: 260,
            height: 44,
            child: TextField(
              key: const ValueKey('history.search'),
              controller: input,
              autofocus: true,
              onChanged: (value) => setState(() => search = value),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                hintText: ui(context, 'Buscar no histórico'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ),
          ),
        RoundButton(
          key: const ValueKey('history.search.toggle'),
          icon: searching ? Icons.close : Icons.search,
          tooltip: searching ? 'Fechar busca' : 'Buscar no histórico',
          onPressed: () => setState(() {
            searching = !searching;
            if (!searching) {
              search = '';
              input.clear();
            }
          }),
        ),
        PlayPill(
          key: const ValueKey('history.playlist'),
          label: 'Criar playlist',
          icon: Icons.playlist_add,
          onPressed: shown.isEmpty ? null : () => createPlaylist(shown),
        ),
      ],
    ),
  );

  Widget cards(List<_Play> all, Map<DateTime, List<_Play>> byDay) {
    final first = byDay.keys.first, last = byDay[first]!;
    final today = first == dayOf(DateTime.now());
    final artists = {for (final p in last) ...p.track.mainArtists}.length;
    final accent = accentTone(context), night = nightTone(context);
    final hours = List.filled(24, 0);
    final counts = <String, int>{};
    for (final p in all) {
      hours[p.at.hour] += p.heard.inSeconds;
      for (final name in p.track.mainArtists) {
        if (name.trim().isNotEmpty) counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    final top = counts.isEmpty
        ? null
        : counts.entries.reduce((a, b) => b.value > a.value ? b : a);
    final ofTop = top == null
        ? const <Track>[]
        : {
            for (final p in all)
              if (p.track.mainArtists.contains(top.key)) p.track.id: p.track,
          }.values.toList();
    final shown = [
      VividCard(
        key: const ValueKey('history.card.day'),
        tone: accent,
        action: Positioned(
          left: 28,
          bottom: 24,
          child: Theme(
            data: inkTheme(context, accent),
            child: FilledButton.icon(
              onPressed: () => playAll(last),
              icon: MtIcon(Icons.play_arrow, size: 18, color: accent.paper),
              label: UiText(uiFormat(context, 'Ouvir de novo', 'Play again')),
            ),
          ),
        ),
        children: [
          Positioned(
            left: 28,
            right: 24,
            top: 26,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  today
                      ? uiFormat(context, 'Hoje até agora', 'Today so far')
                      : dayName(first),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: accent.ink,
                  ),
                ),
                const SizedBox(height: 8),
                BigNumber(span(last), 60, accent.ink),
                const SizedBox(height: 10),
                Text(
                  uiFormat(
                    context,
                    '${songs(last.length)} de ${artists == 1 ? '1 artista' : '$artists artistas'}',
                    '${songs(last.length)} by ${artists == 1 ? '1 artist' : '$artists artists'}',
                  ),
                  style: TextStyle(fontSize: 14, color: accent.ink),
                ),
              ],
            ),
          ),
        ],
      ),
      VividCard(
        key: const ValueKey('history.card.hours'),
        tone: night,
        children: [
          Positioned(
            left: 28,
            right: 28,
            top: 26,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardHeading(
                  uiFormat(
                    context,
                    'Suas horas de música',
                    'Your hours of music',
                  ),
                  tone: night,
                  size: 26,
                  maxLines: 1,
                ),
                const SizedBox(height: 14),
                Expanded(child: HourBars(hours, limeTone.paper)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final hour in const [0, 6, 12, 18, 23])
                      Text(
                        '${hour}h',
                        style: TextStyle(fontSize: 12, color: night.ink),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      if (top != null)
        VividCard(
          key: const ValueKey('history.card.artist'),
          tone: violetTone,
          onTap: widget.onArtist == null
              ? null
              : () => widget.onArtist!(
                  ofTop.firstWhere(
                    (t) => t.mainArtists.first == top.key,
                    orElse: () => ofTop.first,
                  ),
                ),
          art: [
            Positioned(
              right: -40,
              top: -10,
              child: RingPicture(
                size: 270,
                tone: violetTone,
                share: .5,
                child: ArtistPortrait(
                  artist: top.key,
                  enabled:
                      widget.settings?.visualBool('artist_photos') ?? true,
                  fallbackTrack: ofTop.where((t) => t.hasArtwork).firstOrNull,
                  cachedOnly:
                      widget.settings?.visualBool(
                        'offline_only',
                        fallback: false,
                      ) ??
                      false,
                ),
              ),
            ),
          ],
          action: Positioned(
            left: 28,
            bottom: 24,
            child: PlayDot(
              tooltip: 'Reproduzir',
              size: 52,
              onPressed: () => widget.onPlay(ofTop, 0),
            ),
          ),
          children: [
            Positioned(
              left: 28,
              top: 26,
              right: 200,
              child: CardHeading(
                top.key,
                tone: violetTone,
                size: 34,
                detail: uiFormat(
                  context,
                  'Quem mais tocou, ${top.value == 1 ? '1 vez' : '${top.value} vezes'}',
                  'Played the most, ${top.value == 1 ? 'once' : '${top.value} times'}',
                ),
              ),
            ),
          ],
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: EvenGrid(
        least: 320,
        most: shown.length,
        row: 240,
        full: true,
        children: shown,
      ),
    );
  }

  /// A colored card with the day and, beside it, its songs.
  Widget day(DateTime day, List<_Play> plays, int place, double width) {
    final tone = toneAt(context, place + 2);
    final beside = width >= 900;
    final columns = width >= 1080 ? 2 : 1;
    final few = columns * 4;
    final open = opened.contains(day);
    final shown = open ? plays : plays.take(few).toList();
    final height = 280.0 * letterGrowth(context);
    final card = SizedBox(
      height: beside ? height : 170,
      child: VividCard(
        key: ValueKey('history.day.${day.toIso8601String().substring(0, 10)}'),
        tone: tone,
        onTap: () => playAll(plays),
        art: [
          Positioned(
            left: beside ? 14 : null,
            right: beside ? null : 110,
            bottom: -26,
            child: GhostText('${day.day}', beside ? 188 : 160, tone.ghost),
          ),
        ],
        action: Positioned(
          right: 22,
          bottom: 22,
          child: PlayDot(
            tooltip: 'Reproduzir',
            size: 52,
            onPressed: () => playAll(plays),
          ),
        ),
        children: [
          Positioned(
            left: 28,
            right: 20,
            top: 26,
            child: CardHeading(
              dayName(day),
              tone: tone,
              size: 32,
              maxLines: 1,
              detail: '${songs(plays.length)}, ${span(plays)}',
            ),
          ),
        ],
      ),
    );
    Widget line(int i) {
      final p = shown[i];
      return Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              '${two(p.at.hour)}:${two(p.at.minute)}',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SongLine(
              track: p.track,
              columns: SongColumns(0),
              detail: [
                p.track.mainArtist,
                if (guestLine(context, p.track) case final guests
                    when guests.isNotEmpty)
                  guests,
              ].join(' · '),
              last: true,
              actions: widget.trackActions(p.track),
              onTap: () => playAll(plays, i),
            ),
          ),
        ],
      );
    }

    final rows = (shown.length / columns).ceil();
    final list = PaperPanel(
      padding: const EdgeInsets.fromLTRB(28, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var column = 0; column < columns; column++) ...[
                if (column > 0) const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    children: [
                      for (
                        var i = column * rows;
                        i < math.min(shown.length, (column + 1) * rows);
                        i++
                      )
                        line(i),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (plays.length > few)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() {
                  if (!opened.remove(day)) opened.add(day);
                }),
                child: Text(
                  open
                      ? ui(context, 'Ver menos')
                      : uiFormat(
                          context,
                          'Ver as ${plays.length} faixas',
                          'See the ${plays.length} tracks',
                        ),
                ),
              ),
            ),
        ],
      ),
    );
    return beside
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 300, child: card),
              const SizedBox(width: 20),
              Expanded(child: list),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [card, const SizedBox(height: 14), list],
          );
  }
}

/// How much was heard in each hour of the day.
class HourBars extends StatelessWidget {
  const HourBars(this.values, this.color, {super.key});
  final List<int> values;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final most = values.fold(0, math.max);
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, value) in values.indexed)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: i == values.length - 1 ? 0 : 5,
                ),
                child: value == 0 || most == 0
                    ? const SizedBox.shrink()
                    : Container(
                        height: math.max(6, box.maxHeight * value / most),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../library/catalog.dart' show searchKey;
import '../domain/track.dart';
import '../library/listening_insights.dart';
import '../library/year_review.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'year_image.dart';
import 'year_ring.dart';

/// The plays of a report by week, month or year, the last one first.
List<({String key, int plays})> reportPeriods(
  ListeningReport report,
  String group,
) {
  final groups = <String, int>{};
  for (final row in report.days.entries) {
    final date = DateTime.parse(row.key);
    final key = switch (group) {
      'year' => row.key.substring(0, 4),
      'month' => row.key.substring(0, 7),
      _ => DateTime(
        date.year,
        date.month,
        date.day - date.weekday + 1,
      ).toIso8601String().substring(0, 10),
    };
    groups.update(key, (v) => v + row.value, ifAbsent: () => row.value);
  }
  final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final key in keys) (key: key, plays: groups[key]!)];
}

/// The plays of a month or of all the months of a year.
MonthPlays reportPlays(ListeningReport report, String key) {
  final artists = <String, int>{}, albums = <String, int>{};
  for (final entry in report.months.entries) {
    if (!entry.key.startsWith(key)) continue;
    entry.value.artists.forEach(
      (name, n) => artists.update(name, (v) => v + n, ifAbsent: () => n),
    );
    entry.value.albums.forEach(
      (name, n) => albums.update(name, (v) => v + n, ifAbsent: () => n),
    );
  }
  return (artists: artists, albums: albums);
}

/// What changed from one period to the next: who grew the most, the album
/// that was never played before and who was left behind.
({
  ({String key, int from, int to})? risen,
  ({String key, int plays})? fresh,
  ({String key, int from, int to})? fallen,
})
reportChanges(ListeningReport report, String current, String previous) {
  final now = reportPlays(report, current),
      before = reportPlays(report, previous);
  ({String key, int from, int to})? risen, fallen;
  for (final entry in now.artists.entries) {
    final from = before.artists[entry.key] ?? 0;
    final rise = entry.value - from;
    if (rise > 0 && rise > (risen == null ? 0 : risen.to - risen.from)) {
      risen = (key: entry.key, from: from, to: entry.value);
    }
  }
  for (final entry in before.artists.entries) {
    final to = now.artists[entry.key] ?? 0;
    final fall = entry.value - to;
    if (entry.value >= 5 &&
        fall > (fallen == null ? 0 : fallen.from - fallen.to)) {
      fallen = (key: entry.key, from: entry.value, to: to);
    }
  }
  final known = <String>{
    for (final month in report.months.entries)
      if (month.key.compareTo(current) < 0 && !month.key.startsWith(current))
        ...month.value.albums.keys,
  };
  ({String key, int plays})? fresh;
  for (final entry in now.albums.entries) {
    if (!known.contains(entry.key) && entry.value > (fresh?.plays ?? 0)) {
      fresh = (key: entry.key, plays: entry.value);
    }
  }
  return (risen: risen, fresh: fresh, fallen: fallen);
}

/// The listening told by weeks, months or years: the current one big, all of
/// them side by side, what changed and a card for each one before.
class ListeningReports extends StatelessWidget {
  const ListeningReports({
    super.key,
    required this.report,
    required this.group,
    required this.onGroup,
    required this.picture,
    required this.onOpen,
    required this.onPlay,
    required this.onWiden,
    this.open,
    this.onOpenMonth,
    this.monthOf,
    this.faceOf,
    this.onImage,
    this.onPlayMonth,
  });

  /// The month shown big ("2026-11"); the current one without it.
  final String? open;
  final ValueChanged<String>? onOpenMonth;

  /// What is known of a month: the hours come from its plays.
  final MonthReview? Function(String key)? monthOf;
  final Track? Function(HeardPeriod period)? faceOf;

  /// Of the month, with the color of its card.
  final void Function(String key, Tone tone)? onImage;
  final void Function(String key)? onPlayMonth;
  final ListeningReport report;
  final String group;
  final ValueChanged<String> onGroup;

  /// Of an artist or of an album ("artists", "albums").
  final Widget Function(String kind, ListeningRank row) picture;

  /// Null when it is not in the library.
  final VoidCallback? Function(String kind, ListeningRank row) onOpen, onPlay;

  /// Reads a longer period, when this one is too short to compare.
  final VoidCallback? onWiden;

  static const tones = [
    violetTone,
    amberTone,
    tealTone,
    blueTone,
    roseTone,
    limeTone,
  ];

  @override
  Widget build(BuildContext context) {
    String t(String en, String pt) => uiFormat(context, pt, en);
    final colors = Theme.of(context).colorScheme;
    final dates = MaterialLocalizations.of(context);
    final periods = reportPeriods(report, group);
    final switcher = MtSegments<String>(
      keyPrefix: 'insights.group',
      value: group,
      items: {
        'week': t('Weekly', 'Semanal'),
        'month': t('Monthly', 'Mensal'),
        'year': t('Yearly', 'Anual'),
      },
      onChanged: onGroup,
    );
    if (periods.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 20,
        children: [
          switcher,
          Text(
            t(
              'No listening data in this period.',
              'Nenhuma escuta neste período.',
            ),
          ),
        ],
      );
    }
    String upper(String text) =>
        text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';
    // "dezembro de 2026" and "December 2026" are the month and the year.
    String month(String key) => upper(
      dates
          .formatMonthYear(DateTime.parse('$key-01'))
          .split(RegExp(r'\s+'))
          .first,
    );
    String name(String key) => switch (group) {
      'year' => key,
      'month' => month(key),
      _ => t(
        'Week of ${dates.formatShortMonthDay(DateTime.parse(key))}',
        'Semana de ${dates.formatShortMonthDay(DateTime.parse(key))}',
      ),
    };
    String short(String key) => switch (group) {
      'year' => key,
      'month' => () {
        final text = month(key);
        return text.length > 3 ? text.substring(0, 3) : text;
      }(),
      _ => dates.formatShortMonthDay(DateTime.parse(key)),
    };
    final artists = {
      for (final row in report.artists) searchKey(row.title): row,
    };
    final albums = {
      for (final row in report.albums)
        listeningTrackKey(row.artist, row.title): row,
    };
    ListeningRank? most(Map<String, int> plays, Map<String, ListeningRank> of) {
      final best = plays.entries.fold<MapEntry<String, int>?>(
        null,
        (top, e) => top == null || e.value > top.value ? e : top,
      );
      return best == null ? null : of[best.key];
    }

    ({ListeningRank? artist, ListeningRank? album}) tops(String key) {
      if (group == 'week') return (artist: null, album: null);
      final plays = reportPlays(report, key);
      return (
        artist: most(plays.artists, artists),
        album: most(plays.albums, albums),
      );
    }

    final monthButtons = group == 'month' && onPlayMonth != null;
    Widget line(String kind, ListeningRank row, Tone tone) {
      // The month has one button for everything.
      final play = monthButtons ? null : onPlay(kind, row);
      return Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onOpen(kind, row),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      kind == 'artists' ? 30 : 12,
                    ),
                    child: SizedBox.square(
                      dimension: 48,
                      child: picture(kind, row),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: tone.ink,
                          ),
                        ),
                        Text(
                          kind == 'artists'
                              ? monthButtons
                                    ? t('Artist of the month', 'Artista do mês')
                                    : t('Top artist', 'Artista mais ouvido')
                              : monthButtons
                              ? t('Album of the month', 'Álbum do mês')
                              : t('Top album', 'Álbum mais ouvido'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: tone.ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (play != null) ...[
            const SizedBox(width: 10),
            PlayDot(tooltip: 'Reproduzir', onPressed: play, size: 42),
          ],
        ],
      );
    }

    List<Widget> lines(String key, Tone tone) {
      final top = tops(key);
      return [
        if (top.artist case final row?) line('artists', row, tone),
        if (top.album case final row?) line('albums', row, tone),
      ];
    }

    final monthly = group == 'month';
    final place = !monthly
        ? 0
        : math.max(0, periods.indexWhere((p) => p.key == open));
    final current = periods[place];
    final previous = periods.length > place + 1 ? periods[place + 1] : null;
    final last = report.until.toLocal().subtract(const Duration(seconds: 1));
    // Only a period that was read from its first day can be compared.
    final compared = previous != null && _whole(previous.key);
    // The current period is compared with the same part of the one before.
    final growth = !compared
        ? null
        : _growth(
            previous.key,
            current.plays,
            place == 0 ? last : DateTime(2000, 1, 31),
          );
    final going = place == 0 && DateTime.now().difference(last).inHours < 48;
    // Each month keeps its color, open or not.
    Tone toneOf(int i) =>
        i == 0 ? accentTone(context) : tones[(i - 1) % tones.length];
    final accent = toneOf(place);
    final review = monthly ? monthOf?.call(current.key) : null;
    final past = place > 0 && review != null;
    final scale = letterGrowth(context);
    final hero = VividCard(
      tone: accent,
      radius: 40,
      art: [
        if (past)
          Positioned(
            right: -46,
            top: -46,
            child: YearRing.of(
              review,
              size: 250,
              tone: accent,
              face: faceOf?.call(review),
            ),
          )
        else
        Positioned(
          right: 2,
          bottom: -34,
          child: GhostText(
            switch (group) {
              'year' => current.key.substring(2),
              'month' => '${int.parse(current.key.substring(5, 7))}',
              _ => '${int.parse(current.key.substring(8, 10))}',
            },
            210,
            accent.ghost,
          ),
        ),
      ],
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  !going
                      ? name(current.key)
                      : t(
                          '${name(current.key)}, so far',
                          '${name(current.key)}, até agora',
                        ),
                  style: past
                      ? displayStyle(30, color: accent.ink)
                      : TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: accent.ink,
                        ),
                ),
                SizedBox(height: past ? 78 : 10),
                BigNumber(
                  past
                      ? heardTime(context, review.listened)
                      : thousands(context, current.plays),
                  past ? 84 : 96,
                  accent.ink,
                ),
                const SizedBox(height: 6),
                Text(
                  past
                      ? heardSongs(context, review.plays)
                      : [
                          ui(
                            context,
                            current.plays == 1 ? 'reprodução' : 'reproduções',
                          ),
                          if (review != null)
                            t(
                              'in ${heardTime(context, review.listened)} of music',
                              'em ${heardTime(context, review.listened)} de música',
                            ),
                        ].join(' '),
                  style: TextStyle(fontSize: 16, color: accent.ink),
                ),
                if (growth != null) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 9,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: accent.ink,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Text(
                            '${growth > 0 ? '+' : ''}$growth%',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: accent.paper,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        monthly
                            ? place == 0
                                  ? t(
                                      'than ${name(previous!.key)}, up to the same day',
                                      'sobre ${name(previous!.key).toLowerCase()}, até o mesmo dia',
                                    )
                                  : t(
                                      'than ${name(previous!.key)}',
                                      'em relação a ${name(previous!.key).toLowerCase()}',
                                    )
                            : t(
                                'than the one before, up to the same day',
                                'sobre o período anterior, até o mesmo dia',
                              ),
                        style: TextStyle(fontSize: 14.5, color: accent.ink),
                      ),
                    ],
                  ),
                ],
                const Spacer(),
                if (monthly && onPlayMonth != null)
                  Row(
                    spacing: 10,
                    children: [
                      Flexible(
                        child: InkPill(
                          key: const ValueKey('insights.month.play'),
                          label: t('Play what you heard', 'Ouvir o que tocou'),
                          onPressed: () => onPlayMonth!(current.key),
                        ),
                      ),
                      ImageDot(
                        key: const ValueKey('insights.month.image'),
                        ink: accent.ink,
                        onPressed: () => onImage?.call(current.key, accent),
                      ),
                    ],
                  )
                else
                for (final (i, row) in lines(current.key, accent).indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                    child: row,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    final shownBars = periods.take(12).toList().reversed.toList();
    final chart = PaperPanel(
      padding: const EdgeInsets.fromLTRB(30, 26, 30, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            switch (group) {
              'year' => t('Year by year', 'Ano a ano'),
              'month' => t('Month by month', 'Mês a mês'),
              _ => t('Week by week', 'Semana a semana'),
            },
            style: displayStyle(24, color: colors.onSurface, height: 1.1),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: PeriodBars(
              [
                for (final p in shownBars)
                  (
                    label: short(p.key),
                    value: p.plays,
                    on: p.key == current.key,
                  ),
              ],
              color: place == 0 ? null : accent.ghost,
              onTap: monthly && onOpenMonth != null
                  ? (i) => onOpenMonth!(shownBars[i].key)
                  : null,
            ),
          ),
        ],
      ),
    );
    final brief = !compared && group != 'week' && onWiden != null;
    final changes = !compared || group == 'week'
        ? null
        : reportChanges(report, current.key, previous.key);
    final changed = <Widget>[
      if (changes?.risen case final c? when artists[c.key] != null)
        _Change(
          tone: tealTone,
          kind: t('Grew the most', 'Quem mais subiu'),
          title: artists[c.key]!.title,
          detail: t(
            'From ${c.from} to ${c.to} plays',
            'De ${c.from} para ${c.to} reproduções',
          ),
          picture: picture('artists', artists[c.key]!),
          round: true,
          onTap: onOpen('artists', artists[c.key]!),
        ),
      if (changes?.fresh case final c? when albums[c.key] != null)
        _Change(
          tone: amberTone,
          kind: t('New to your ears', 'Novidade'),
          title: albums[c.key]!.title,
          detail: t(
            '${c.plays} plays, never played before',
            '${c.plays} reproduções, nunca tinha tocado',
          ),
          picture: picture('albums', albums[c.key]!),
          onTap: onOpen('albums', albums[c.key]!),
        ),
      if (changes?.fallen case final c? when artists[c.key] != null)
        _Change(
          tone: roseTone,
          kind: t('Left behind', 'Ficou para trás'),
          title: artists[c.key]!.title,
          detail: t(
            'From ${c.from} to ${c.to} plays',
            'De ${c.from} para ${c.to} reproduções',
          ),
          picture: picture('artists', artists[c.key]!),
          round: true,
          onTap: onOpen('artists', artists[c.key]!),
        ),
    ];
    final before = [
      for (final (i, p) in periods.take(49).indexed)
        if (i != place) (i: i, key: p.key, plays: p.plays),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final columns = box.maxWidth >= 1040
            ? 3
            : box.maxWidth >= 660
            ? 2
            : 1;
        Widget grid(List<Widget> cards, double height, {bool fill = false}) {
          final per = fill
              ? math.min(columns, math.max(1, cards.length))
              : columns;
          return Column(
            children: [
              for (var i = 0; i < cards.length; i += columns)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 20),
                  child: Row(
                    spacing: 20,
                    children: [
                      for (var j = i; j < i + per; j++)
                        Expanded(
                          child: SizedBox(
                            height: height,
                            child: j < cards.length ? cards[j] : null,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        }

        return Column(
          key: const ValueKey('insights.reports'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: switcher),
            const SizedBox(height: 20),
            if (wide)
              SizedBox(
                height: 440 * scale,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 20,
                  children: [
                    SizedBox(width: math.min(440, box.maxWidth * .4), child: hero),
                    Expanded(child: chart),
                  ],
                ),
              )
            else ...[
              SizedBox(height: 440 * scale, child: hero),
              const SizedBox(height: 20),
              SizedBox(height: 340 * scale, child: chart),
            ],
            if (brief) ...[
              const SizedBox(height: 20),
              PaperPanel(
                padding: const EdgeInsets.fromLTRB(28, 18, 18, 18),
                child: Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t(
                        'With a longer period you can compare one month with another.',
                        'Com um período maior dá para comparar um mês com o outro.',
                      ),
                      style: const TextStyle(fontSize: 15),
                    ),
                    OutlinedButton(
                      key: const ValueKey('insights.reports.widen'),
                      onPressed: onWiden,
                      child: Text(t('See the last 365 days', 'Ver os últimos 365 dias')),
                    ),
                  ],
                ),
              ),
            ],
            if (changed.isNotEmpty) ...[
              SectionTitle(
                t(
                  'What changed since ${name(previous!.key)}',
                  'O que mudou desde ${name(previous.key).toLowerCase()}',
                ),
              ),
              grid(changed, 140 * scale, fill: true),
            ],
            if (before.isNotEmpty) ...[
              SectionTitle(
                switch (group) {
                  'year' => t('Years before', 'Anos anteriores'),
                  'month' => place == 0
                      ? t('Months before', 'Meses anteriores')
                      : t('Other months', 'Outros meses'),
                  _ => t('Weeks before', 'Semanas anteriores'),
                },
              ),
              grid(
                [
                  for (final p in before)
                    if (toneOf(p.i) case final tone)
                      VividCard(
                        key: ValueKey('insights.period.card.${p.key}'),
                        tone: tone,
                        radius: 36,
                        onTap: monthly && onOpenMonth != null
                            ? () => onOpenMonth!(p.key)
                            : null,
                        action: monthly && onPlayMonth != null
                            ? Positioned(
                                right: 22,
                                bottom: 22,
                                child: Row(
                                  spacing: 8,
                                  children: [
                                    ImageDot(
                                      key: ValueKey(
                                        'insights.month.image.${p.key}',
                                      ),
                                      ink: tone.ink,
                                      onPressed: () =>
                                          onImage?.call(p.key, tone),
                                    ),
                                    PlayDot(
                                      tooltip: 'Reproduzir',
                                      size: 44,
                                      onPressed: () => onPlayMonth!(p.key),
                                    ),
                                  ],
                                ),
                              )
                            : null,
                        art: [
                          Positioned(
                            right: 6,
                            top: -22,
                            child: GhostText(
                              switch (group) {
                                'year' => p.key.substring(2),
                                'month' => '${int.parse(p.key.substring(5, 7))}',
                                _ => '${int.parse(p.key.substring(8, 10))}',
                              },
                              170,
                              tone.ghost,
                            ),
                          ),
                        ],
                        children: [
                          Positioned(
                            left: 26,
                            right: 26,
                            top: 24,
                            child: CardHeading(
                              name(p.key),
                              tone: tone,
                              size: group == 'week' ? 22 : 30,
                              detail: [
                                uiCount(
                                  context,
                                  thousands(context, p.plays),
                                  'reprodução',
                                  'reproduções',
                                ),
                                if (p.i == 0 && place > 0)
                                  t('so far', 'até agora'),
                                // Another year needs to be said.
                                if (group == 'month' &&
                                    p.key.substring(0, 4) !=
                                        current.key.substring(0, 4))
                                  p.key.substring(0, 4),
                              ].join(' · '),
                            ),
                          ),
                          Positioned(
                            left: 24,
                            right: monthly && onPlayMonth != null ? 126 : 22,
                            bottom: 22,
                            child: Column(
                              spacing: 10,
                              children: lines(p.key, tone),
                            ),
                          ),
                        ],
                      ),
                ],
                (group == 'week' ? 136 : 262) * scale,
              ),
            ],
          ],
        );
      },
    );
  }

  bool _whole(String key) {
    final start = switch (group) {
      'year' => DateTime(int.parse(key)),
      'month' => DateTime.parse('$key-01'),
      _ => DateTime.parse(key),
    };
    // "All time" starts long before the first play.
    return report.complete && !report.from.toLocal().isAfter(start);
  }

  /// Percentage over the same number of days of the period before.
  int? _growth(String previous, int now, DateTime last) {
    var plays = 0;
    for (final row in report.days.entries) {
      final day = DateTime.parse(row.key);
      final same = switch (group) {
        'year' =>
          row.key.startsWith(previous) &&
              (day.month < last.month ||
                  day.month == last.month && day.day <= last.day),
        'month' => row.key.startsWith(previous) && day.day <= last.day,
        _ =>
          !day.isBefore(DateTime.parse(previous)) &&
              day.difference(DateTime.parse(previous)).inHours < 7 * 24 - 2 &&
              day.weekday <= last.weekday,
      };
      if (same) plays += row.value;
    }
    return plays == 0 ? null : ((now - plays) * 100 / plays).round();
  }
}

/// Bars with their value over them and their name below. The current one has
/// the accent.
class PeriodBars extends StatelessWidget {
  const PeriodBars(this.values, {super.key, this.color, this.onTap});

  /// Of the one that is on; the accent without it.
  final Color? color;
  final ValueChanged<int>? onTap;
  final List<({String label, int value, bool on})> values;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final most = values.fold(1, (m, v) => math.max(m, v.value));
    return LayoutBuilder(
      builder: (context, box) {
        // Few bars don't become walls.
        final slot = math.min(120.0, box.maxWidth / values.length);
        final roomy = slot >= 44;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, v) in values.indexed)
              _tap(
                i,
                SizedBox(
                width: slot,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: roomy ? 6 : 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, bar) {
                            final text = 24 * letterGrowth(context);
                            return Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (roomy)
                                  SizedBox(
                                    height: text,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        thousands(context, v.value),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                Container(
                                  height: math.max(
                                    6,
                                    (bar.maxHeight - (roomy ? text : 0)) *
                                        v.value /
                                        most,
                                  ),
                                  decoration: BoxDecoration(
                                    color: v.on
                                        ? color ?? colors.primary
                                        : colors.onSurface.withValues(
                                            alpha: .16,
                                          ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 9),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          v.label,
                          semanticsLabel: '${v.label}: ${v.value}',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: v.on ? FontWeight.w600 : FontWeight.w400,
                            color: v.on
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
          ],
        );
      },
    );
  }

  Widget _tap(int i, Widget bar) => onTap == null
      ? bar
      : Semantics(
          button: true,
          child: InkWell(
            key: ValueKey('insights.bar.$i'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => onTap!(i),
            child: bar,
          ),
        );
}

class _Change extends StatelessWidget {
  const _Change({
    required this.tone,
    required this.kind,
    required this.title,
    required this.detail,
    required this.picture,
    this.round = false,
    this.onTap,
  });
  final Tone tone;
  final String kind, title, detail;
  final Widget picture;
  final bool round;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => VividCard(
    tone: tone,
    radius: 34,
    onTap: onTap,
    children: [
      Positioned.fill(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(round ? 60 : 18),
                child: SizedBox.square(dimension: 92, child: picture),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: tone.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    CardHeading(
                      title,
                      tone: tone,
                      size: 24,
                      maxLines: 2,
                      detail: detail,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

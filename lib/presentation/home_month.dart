import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/track.dart';
import '../library/year_review.dart';
import '../library/year_reviews.dart';
import 'artist_portrait.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'year_image.dart';
import 'year_ring.dart';

/// The period Home shows on a date: the month that ended, in the first seven
/// days of the next one; the year that ended, until January 15.
({int year, int? month})? homePeriod(DateTime now) {
  final day = now.toLocal();
  if (day.month == 1 && day.day <= 15) return (year: day.year - 1, month: null);
  if (day.day > 7) return null;
  final before = DateTime(day.year, day.month - 1);
  return (year: before.year, month: before.month);
}

/// Finds out what Home says of the period that ended. Nothing is read on the
/// other days, and never before Home is on the screen.
class HomeMonth extends ChangeNotifier {
  HomeMonth({
    required this.preferences,
    required this.library,
    required this.revision,
    required this.reviews,
    required this.onOpen,
    this.now = DateTime.now,
    this.wait = const Duration(seconds: 3),
  });
  final SharedPreferences preferences;
  final List<Track> Function() library;
  final int Function() revision;
  final (YearReviews, String user) Function() reviews;

  /// Opens the period in the statistics.
  final void Function(({int year, int? month}) period) onOpen;
  final DateTime Function() now;
  final Duration wait;

  /// The one of the open app.
  static HomeMonth? shared;

  /// The period the person closed.
  static const hiddenKey = 'home.month.hidden';

  HeardPeriod? shown;
  Track? face;
  Timer? _timer;
  bool _reading = false, _again = false, _disposed = false;
  String? _done;

  static String nameOf(({int year, int? month}) period) =>
      period.month == null ? '${period.year}' : '${period.year}-${period.month}';

  /// Home was opened, or the history or the library changed.
  void check({bool soon = false}) {
    if (_disposed) return;
    final period = homePeriod(now());
    if (period == null || preferences.getString(hiddenKey) == nameOf(period)) {
      _done = null;
      if (shown != null) {
        shown = null;
        // Home may be in the middle of a frame.
        scheduleMicrotask(() {
          if (!_disposed) notifyListeners();
        });
      }
      return;
    }
    if (!soon && _done == nameOf(period)) return;
    if (_reading) {
      _again = true;
      return;
    }
    if (_timer?.isActive ?? false) return;
    _timer = Timer(wait, () => unawaited(_read(period)));
  }

  Future<void> _read(({int year, int? month}) period) async {
    _reading = true;
    try {
      final songs = List.of(library());
      if (songs.isEmpty) {
        _again = true;
        return;
      }
      final (all, user) = reviews();
      HeardPeriod? found;
      if (period.month case final month?) {
        if (await all.monthComplete(user, period.year, month)) {
          final review = await all.readMonth(
            user,
            period.year,
            month,
            songs,
            revision: revision(),
          );
          if (review != null && review.enough) found = review;
        }
      } else if (await all.complete(user, period.year)) {
        final review = await all.read(
          user,
          period.year,
          songs,
          revision: revision(),
        );
        if (review != null && review.enough) found = review;
      }
      if (_disposed) return;
      _done = nameOf(period);
      if (identical(found, shown)) return;
      shown = found;
      face = found == null ? null : faceOfPeriod(found, songs);
      notifyListeners();
    } catch (_) {
      // Home is complete without it.
    } finally {
      _reading = false;
      if (_again && !_disposed) {
        _again = false;
        check(soon: true);
      }
    }
  }

  /// Not this one again; the next one comes in its time.
  Future<void> hide() async {
    final period = shown;
    if (period == null) return;
    shown = null;
    notifyListeners();
    await preferences.setString(
      hiddenKey,
      nameOf((year: period.year, month: period.month)),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (identical(shared, this)) shared = null;
    super.dispose();
  }
}

/// The month that ended, on Home. It takes no room on the other days.
class HomeMonthCard extends StatefulWidget {
  const HomeMonthCard({
    super.key,
    required this.library,
    this.top = 0,
    this.photos = true,
    this.onPlay,
  });
  final List<Track> library;
  final double top;
  final bool photos;
  final Future<void> Function(List<Track>, int, String)? onPlay;
  @override
  State<HomeMonthCard> createState() => _HomeMonthCardState();
}

class _HomeMonthCardState extends State<HomeMonthCard> {
  @override
  void initState() {
    super.initState();
    HomeMonth.shared?.check();
  }

  @override
  void didUpdateWidget(HomeMonthCard old) {
    super.didUpdateWidget(old);
    HomeMonth.shared?.check(soon: old.library.length != widget.library.length);
  }

  @override
  Widget build(BuildContext context) {
    final home = HomeMonth.shared;
    if (home == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: home,
      builder: (context, _) {
        final period = home.shown;
        return period == null
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.only(top: widget.top),
                child: LayoutBuilder(
                  builder: (context, box) => card(
                    context,
                    home,
                    period,
                    box.maxWidth / letterGrowth(context),
                  ),
                ),
              );
      },
    );
  }

  Widget card(
    BuildContext context,
    HomeMonth home,
    HeardPeriod period,
    double width,
  ) {
    String t(String pt, String en) => uiFormat(context, pt, en);
    final month = period.month;
    final tone = month == null ? accentTone(context) : violetTone;
    final wide = width >= 1160, narrow = width < 640;
    final title = month == null
        ? t('Seu ${period.year}\nem música', 'Your ${period.year}\nin music')
        : t(
            'Seu ${monthName(context, month)}\nem música',
            'Your ${monthName(context, month)}\nin music',
          );
    void open([int? of]) =>
        home.onOpen((year: period.year, month: of ?? month));
    final songs = songsOfPeriod(period, widget.library);
    final buttons = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        InkPill(
          key: const ValueKey('home.month.open'),
          label: month == null
              ? t('Ver o ano', 'See the year')
              : t('Ver o mês', 'See the month'),
          icon: null,
          onPressed: open,
        ),
        if (month == null)
          OutlinedButton(
            key: const ValueKey('home.month.december'),
            style: OutlinedButton.styleFrom(
              foregroundColor: tone.ink,
              side: BorderSide(color: tone.ink, width: 2),
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder(),
            ),
            onPressed: () => open(12),
            child: Text(t('Dezembro', 'December')),
          )
        else if (widget.onPlay != null && songs.isNotEmpty)
          IconButton.outlined(
            key: const ValueKey('home.month.play'),
            tooltip: t('Ouvir o que tocou', 'Play what you heard'),
            style: IconButton.styleFrom(
              foregroundColor: tone.ink,
              side: BorderSide(color: tone.ink, width: 2),
              minimumSize: const Size.square(48),
            ),
            onPressed: () =>
                unawaited(widget.onPlay!(songs, 0, title.replaceAll('\n', ' '))),
            icon: MtIcon(Icons.play_arrow, size: 21, color: tone.ink),
          ),
        ImageDot(
          key: const ValueKey('home.month.image'),
          ink: tone.ink,
          size: 48,
          onPressed: () => unawaited(
            savePeriodImage(context, period, widget.library, tone: tone),
          ),
        ),
      ],
    );
    Widget line(Widget picture, String name, String about, bool round) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(round ? 30 : 12),
          child: SizedBox.square(dimension: 48, child: picture),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: tone.ink,
                ),
              ),
              Text(
                about,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, color: tone.ink),
              ),
            ],
          ),
        ),
      ],
    );
    final artist = period.artists.firstOrNull;
    final song = period.tracks.firstOrNull;
    Track? of(String id) => id.isEmpty
        ? null
        : widget.library.where((track) => track.id == id).firstOrNull;
    final who = artist == null
        ? null
        : line(
            ArtistPortrait(
              artist: artist.title,
              enabled: widget.photos,
              fallbackTrack: of(artist.id),
            ),
            artist.title,
            month == null
                ? t('Artista do ano', 'Artist of the year')
                : t('Artista do mês', 'Artist of the month'),
            true,
          );
    final what = song == null
        ? null
        : line(
            ToneCover(of(song.id), 48, radius: 12),
            song.title,
            month == null
                ? t('Música do ano', 'Song of the year')
                : t('Música do mês', 'Song of the month'),
            false,
          );
    final scale = letterGrowth(context);
    final time = heardTime(context, period.listened);
    final heard = heardSongs(context, period.plays);
    final close = Positioned(
      left: narrow ? 14 : null,
      right: narrow ? null : 18,
      top: 14,
      child: IconButton(
        key: const ValueKey('home.month.hide'),
        tooltip: t('Esconder', 'Hide'),
        onPressed: () => unawaited(home.hide()),
        icon: MtIcon(
          Icons.close,
          size: 20,
          color: narrow || month != null ? tone.ink : mtInk,
        ),
      ),
    );
    return SizedBox(
      height: (narrow ? 560 : 272) * scale,
      child: VividCard(
        tone: tone,
        radius: narrow ? 36 : 40,
        art: [
          Positioned(
            right: narrow
                ? -60
                : wide
                ? 72
                : width >= 860
                ? 24
                : -110,
            top: narrow ? -54 : -60 + 136 * (scale - 1),
            child: YearRing.of(
              period,
              size: narrow ? 340 : 392,
              tone: tone,
              face: home.face,
            ),
          ),
        ],
        action: close,
        children: narrow
            ? [
                Positioned(
                  left: 28,
                  right: 28,
                  bottom: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: displayStyle(42, color: tone.ink)),
                      const SizedBox(height: 14),
                      Text(
                        '$time · $heard',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tone.ink,
                        ),
                      ),
                      if (who != null) ...[const SizedBox(height: 18), who],
                      const SizedBox(height: 24),
                      buttons,
                    ],
                  ),
                ),
              ]
            : [
                Positioned(
                  left: 40,
                  top: 36,
                  bottom: 34,
                  width: (wide ? 420 : 380) * scale,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topLeft,
                          child: Text(
                            title,
                            style: displayStyle(
                              wide ? 54 : 46,
                              color: tone.ink,
                            ),
                          ),
                        ),
                      ),
                      if (!wide)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            '$time · $heard',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: tone.ink,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      buttons,
                    ],
                  ),
                ),
                if (wide)
                  Positioned(
                    left: 500 * scale,
                    right: 440,
                    top: 36,
                    bottom: 34,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BigNumber(time, 54, tone.ink),
                        const SizedBox(height: 8),
                        Text(
                          heard,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: tone.ink,
                          ),
                        ),
                        const Spacer(),
                        if (width >= 1240)
                          Row(
                            children: [
                              if (who != null) Flexible(child: who),
                              if (what != null) ...[
                                const SizedBox(width: 22),
                                Flexible(child: what),
                              ],
                            ],
                          )
                        else
                          ?who,
                      ],
                    ),
                  ),
              ],
      ),
    );
  }
}

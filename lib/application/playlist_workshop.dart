import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BuildContext;

import '../domain/track.dart';
import '../library/artist_similarity.dart';
import '../library/catalog.dart';
import '../library/insight_artist_templates.dart';
import '../library/library_desk.dart';
import '../library/listening_insights.dart';
import '../library/listening_playlist.dart';
import '../library/mix_exclusions.dart';
import '../library/moment_moods.dart';
import '../library/mood_playlist.dart';
import '../library/playlist_maker.dart';
import '../persistence/library_store.dart';
import '../persistence/ready_lists.dart';

/// Songs chosen for a playlist and why. [local] while the rankings of the
/// services did not arrive, or when there is none.
typedef WorkshopResult = ({
  List<Track> tracks,
  List<PickReason> reasons,
  bool local,

  /// Of a period: why each song is here, what was heard and is not in the
  /// library, and the plays it was made with.
  PeriodResult? period,

  /// Of a mood: why each song is here, and how many of the library have it.
  MoodResult? mood,
});

typedef MoodResult = ({Map<String, MoodNote> notes, int fits});

typedef PeriodResult = ({
  Map<String, PeriodNote> notes,
  List<({String title, String artist})> missing,
  ListeningReport report,
});

/// Makes playlists with what the app knows: the library, what was heard, the
/// rankings of the services and the similar artists.
class PlaylistWorkshop {
  PlaylistWorkshop({
    required this.store,
    required this.library,
    required this.favorites,
    required this.templates,
    required this.similarity,
    required this.offline,
    required this.unusable,
    this.here,
    this.listening,
    this.firstDay,
    LibraryDesk? desk,
  }) : desk = desk ?? LibraryDesk.shared;

  final LibraryStore store;
  final List<Track> Function() library;
  final Set<String> Function() favorites;
  final InsightArtistTemplates templates;
  final ArtistSimilarity similarity;

  /// Whether the services are not to be asked.
  final bool Function() offline;

  /// Songs that cannot play now.
  final Future<Set<String>> Function() unusable;
  final LibraryDesk desk;

  /// Songs that play without a connection.
  final Future<Set<String>> Function()? here;

  /// The plays of the period of a recipe; without it nothing is made from a
  /// period.
  final Future<ListeningReport> Function(PlaylistRecipe recipe)? listening;

  /// The first day there can be plays from.
  final Future<DateTime> Function(String source)? firstDay;

  /// Set by the app: brings one playlist back from a backup, the last one
  /// when no [file] is given. True when something changed.
  Future<bool> Function(BuildContext context, {File? file, String? name})?
  recover;

  /// The one of the open app.
  static PlaylistWorkshop? shared;

  /// Similar artists that count, as in the radios of before.
  static const near = 12;

  Future<CatalogIndex> index() async => CatalogIndex(
    tracks: List.of(library()),
    favorites: Set.of(favorites()),
    offline: const {},
    stats: await store.listeningStats(),
    sources: const {},
  );

  /// An hour of each mood, with what is on this computer; with [wider],
  /// with what the services say too. Only the draw is new each time: the
  /// songs of each mood are kept until the library or the services have
  /// something else.
  Future<List<MoodPick>> moments({
    required int seed,
    bool wider = false,
    bool Function()? ahead,
  }) async {
    final tracks = List.of(library());
    final without = {...await unusable(), ...?MixExclusions.shared?.ids};
    final lists = ReadyLists(store), stamp = await lists.stamp(tracks);
    final kept = stamp == null ? null : await lists.read(moodsName, stamp);
    var songs = _moodsKept(kept);
    if (songs == null || wider) {
      final genres = await templates.artistGenres();
      final tags = <List<MoodTag>>[];
      for (final mood in moods.keys) {
        tags.add(
          await templates.moodTags(mood, offline: !wider || offline()),
        );
      }
      final known = '${textsMark([
        for (final list in tags) ...[
          for (final t in list) '${t.artist}\u0000${t.title}\u0000${t.ofArtist}',
          '',
        ],
        for (final MapEntry(:key, :value) in genres.entries)
          '$key\u0000${value.join('\u0000')}',
      ])}';
      if (songs == null || kept?['known'] != known) {
        // Only the songs: with counts of its own, all of them would be sent
        // again, and once more for the next page.
        final found = await desk.askTracks(
          tracks,
          moodSongs,
          (tags: tags, artistGenres: genres),
          ahead: wider || (ahead?.call() ?? false),
          name: moodsName,
        );
        int all(List<Uint32List> lists) =>
            lists.fold(0, (sum, list) => sum + list.length);
        // A service that did not answer takes nothing away.
        if (songs == null || all(found) >= all(songs)) {
          songs = found;
          if (stamp != null && await lists.stamp(tracks) == stamp) {
            await lists.save(moodsName, stamp, {
              'known': known,
              'moods': moods.keys.toList(),
              'songs': [for (final list in found) placesText(list)],
            });
          }
        }
      }
    }
    return drawMoments(tracks, songs, seed: seed, without: without);
  }

  static List<Uint32List>? _moodsKept(Map<String, dynamic>? kept) {
    // Another version of the app may have other moods.
    if (kept == null || !listEquals(kept['moods'] as List?, [...moods.keys])) {
      return null;
    }
    return [for (final text in kept['songs'] as List) placesOfText(text)];
  }

  /// The moods in the line of the desk.
  static const moodsName = 'moods';

  /// What the window opens with from the card of a mood.
  static PlaylistRecipe momentRecipe(String mood) => PlaylistRecipe(
    from: MadeFrom.mood,
    values: [mood],
    by: PickBy.discover,
    count: 30,
  );

  /// The titles of an artist, the most heard in the world first.
  Future<List<String>> _titles(String artist, bool offline) async {
    try {
      return await templates.topTitles(artist, offline: offline);
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> _similar(List<String> artists, bool offline) async {
    final lists = await Future.wait([
      for (final artist in artists)
        similarity
            .nearest(artist, offline: offline)
            .then((found) => found.names)
            .catchError((Object _) => <String>[]),
    ]);
    final seen = {for (final artist in artists) artistNameKey(artist)};
    return joinLists(
      lists,
      alternate: true,
      once: artistNameKey,
    ).where((name) => !seen.contains(artistNameKey(name))).take(near).toList();
  }

  /// Artists like [artists], with who each one is like.
  Future<Map<String, String>> _like(List<String> artists, bool offline) async {
    final seen = <String>{};
    final from = [
      for (final artist in artists)
        if (seen.add(artistNameKey(artist))) artist,
    ].take(10).toList();
    final lists = await Future.wait([
      for (final artist in from) _similar([artist], offline),
    ]);
    final result = <String, String>{};
    for (final (i, names) in lists.indexed) {
      for (final name in names) {
        if (!seen.contains(artistNameKey(name))) {
          result.putIfAbsent(artistNameKey(name), () => from[i]);
        }
      }
    }
    return result;
  }

  /// First with what is on this computer; [better] comes later, when the
  /// services bring something else. [cancelled] stops the second part.
  Future<WorkshopResult> make(
    PlaylistRecipe recipe, {
    List<(int, String)> kept = const [],
    Set<String> without = const {},
    int? seed,
    CatalogIndex? over,
    void Function(WorkshopResult result)? better,
    bool Function()? cancelled,
    ListeningReport? report,
    bool again = false,
  }) async {
    final index = over ?? await this.index();
    final draw = seed ?? Random().nextInt(1 << 30);
    final song = recipe.from == MadeFrom.song
        ? index.byId[recipe.values.firstOrNull]
        : null;
    final artists = switch (recipe.from) {
      MadeFrom.artist => recipe.values,
      MadeFrom.song => [?song?.mainArtists.firstOrNull],
      _ => const <String>[],
    };
    final exclusions = MixExclusions.shared;
    var out = <String>{...without, ...await unusable()};
    if (recipe.offline) {
      final here = await this.here?.call() ?? const <String>{};
      out.addAll([
        for (final track in index.tracks)
          if (!here.contains(track.id)) track.id,
      ]);
    }
    if (exclusions != null) {
      out.addAll(
        artists.length == 1
            ? exclusions.besides(index.tracks, artists.single)
            : exclusions.ids,
      );
    }
    if (recipe.from == MadeFrom.period) {
      final plays = report ?? await listening!(recipe);
      if (recipe.pick.compares && !canCompareListening(plays)) {
        // Who asked learns from the report that nothing can be compared.
        return (
          tracks: const <Track>[],
          reasons: const <PickReason>[],
          local: true,
          period: (
            notes: const <String, PeriodNote>{},
            missing: const <({String title, String artist})>[],
            report: plays,
          ),
          mood: null,
        );
      }
      final made = await desk.ask(index, periodPlaces, (
        recipe: recipe,
        report: plays,
        without: out,
        kept: kept,
        seed: again ? draw : null,
      ));
      return (
        tracks: [for (final id in made.ids) ?index.byId[id]],
        reasons: made.reasons,
        local: true,
        period: (
          notes: {
            for (final (i, id) in made.ids.indexed) id: made.notes[i],
          },
          missing: made.missing,
          report: plays,
        ),
        mood: null,
      );
    }
    if (recipe.from == MadeFrom.mood) {
      final name = recipe.values.firstOrNull ?? 'calm';
      final genres = await templates.artistGenres();
      Future<WorkshopResult> work(List<MoodTag> tags, bool offline) async {
        Future<MoodPlaces> ask([Map<String, String> near = const {}]) =>
            desk.ask(index, moodPlaces, (
              recipe: recipe,
              tags: tags,
              artistGenres: genres,
              near: near,
              without: out,
              kept: kept,
              seed: draw,
            ));
        var made = await ask();
        if (recipe.near && made.ids.length < recipe.count) {
          final near = await _like(
            [for (final id in made.ids) ?index.byId[id]?.mainArtist],
            offline,
          );
          if (near.isNotEmpty) made = await ask(near);
        }
        return (
          tracks: [for (final id in made.ids) ?index.byId[id]],
          reasons: made.reasons,
          local: tags.isEmpty,
          period: null,
          mood: (
            notes: {
              for (final (i, id) in made.ids.indexed) id: made.notes[i],
            },
            fits: made.fits,
          ),
        );
      }

      final atHand = await templates.moodTags(name, offline: true);
      final first = await work(atHand, true);
      if (better != null && !offline()) {
        () async {
          try {
            final more = await templates.moodTags(name, offline: false);
            if (cancelled?.call() ?? false) return;
            if (listEquals(more, atHand) && !recipe.near) return;
            final next = await work(more, false);
            if (!(cancelled?.call() ?? false)) better(next);
          } catch (_) {
            // The first list stays.
          }
        }();
      }
      return first;
    }
    final radio = recipe.from == MadeFrom.song || recipe.radio;
    Future<(List<String>, Map<String, List<String>>)> known(
      bool offline,
    ) async {
      final similar = radio && artists.isNotEmpty
          ? await _similar(artists, offline)
          : const <String>[];
      // Rankings of a genre or of a decade: only the ones already kept.
      final names = artists.isNotEmpty
          ? [...artists, ...similar]
          : offline
          ? _artistsOf(index, recipe)
          : const <String>[];
      final titles = await Future.wait([
        for (final name in names) _titles(name, offline),
      ]);
      return (
        similar,
        {
          for (final (i, name) in names.indexed)
            if (titles[i].isNotEmpty) artistNameKey(name): titles[i],
        },
      );
    }

    Future<WorkshopResult> work(
      (List<String>, Map<String, List<String>>) found,
    ) async {
      final made = await desk.ask(index, makePlaces, (
        recipe: recipe,
        similar: found.$1,
        rankings: found.$2,
        without: out,
        kept: kept,
        seed: draw,
      ));
      return (
        tracks: [for (final id in made.ids) ?index.byId[id]],
        reasons: made.reasons,
        local: found.$2.isEmpty,
        period: null,
        mood: null,
      );
    }

    final atHand = await known(true);
    final first = await work(atHand);
    if (better != null &&
        !offline() &&
        artists.isNotEmpty &&
        recipe.by != PickBy.mine) {
      () async {
        try {
          final more = await known(false);
          if (cancelled?.call() ?? false) return;
          if (listEquals(more.$1, atHand.$1) &&
              mapEquals(
                more.$2.map((k, v) => MapEntry(k, v.join('\n'))),
                atHand.$2.map((k, v) => MapEntry(k, v.join('\n'))),
              )) {
            return;
          }
          final next = await work(more);
          if (!(cancelled?.call() ?? false)) better(next);
        } catch (_) {
          // The first list stays.
        }
      }();
    }
    return first;
  }

  /// The ones heard the most of a genre or of a decade.
  static List<String> _artistsOf(CatalogIndex index, PlaylistRecipe recipe) {
    if (recipe.by == PickBy.mine ||
        recipe.from != MadeFrom.genre && recipe.from != MadeFrom.decade) {
      return const [];
    }
    final genres = recipe.from == MadeFrom.genre
        ? recipe.values.map(artistNameKey).toSet()
        : const <String>{};
    final decades = recipe.values.map(int.tryParse).nonNulls.toSet();
    final plays = <String, int>{};
    for (final track in index.tracks) {
      if (recipe.from == MadeFrom.genre
          ? !track.genreNames.any((g) => genres.contains(artistNameKey(g)))
          : !decades.contains((track.year ?? 0) ~/ 10 * 10)) {
        continue;
      }
      final name = track.mainArtists.firstOrNull;
      if (name == null) continue;
      plays[name] = (plays[name] ?? 0) + index.plays(track) + 1;
    }
    return ((plays.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value))))
        .take(40)
        .map((e) => e.key)
        .toList();
  }
}

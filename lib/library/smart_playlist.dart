import 'dart:convert';
import 'dart:math';

import '../domain/track.dart';
import 'catalog.dart';

enum SmartKind { text, number, flag, days }

enum SmartField {
  title(SmartKind.text),
  artist(SmartKind.text),
  album(SmartKind.text),
  genre(SmartKind.text),
  format(SmartKind.text),
  year(SmartKind.number),
  minutes(SmartKind.number),
  plays(SmartKind.number),
  favorite(SmartKind.flag),
  added(SmartKind.days),
  played(SmartKind.days);

  const SmartField(this.kind);
  final SmartKind kind;
  List<SmartOp> get operators =>
      SmartOp.values.where((op) => op.kinds.contains(kind)).toList();
}

enum SmartOp {
  contains({SmartKind.text}),
  notContains({SmartKind.text}),
  equals({SmartKind.text, SmartKind.number}),
  notEquals({SmartKind.text}),
  greater({SmartKind.number}),
  less({SmartKind.number}),
  yes({SmartKind.flag}),
  no({SmartKind.flag}),
  within({SmartKind.days}),
  notWithin({SmartKind.days});

  const SmartOp(this.kinds);
  final Set<SmartKind> kinds;
}

enum SmartSort { artist, title, recent, mostPlayed, random }

class SmartRule {
  const SmartRule(this.field, this.op, [this.value = '']);
  final SmartField field;
  final SmartOp op;
  final String value;

  double? get number => double.tryParse(value.trim().replaceAll(',', '.'));

  bool get complete =>
      op.kinds.contains(field.kind) &&
      switch (field.kind) {
        SmartKind.text => value.trim().isNotEmpty,
        SmartKind.number || SmartKind.days => number != null && number! >= 0,
        SmartKind.flag => true,
      };

  Map<String, Object> toJson() => {
    'field': field.name,
    'op': op.name,
    'value': value,
  };

  static SmartRule fromJson(Map<String, dynamic> json) => SmartRule(
    SmartField.values.byName(json['field'] as String),
    SmartOp.values.byName(json['op'] as String),
    json['value'] as String? ?? '',
  );
}

/// A saved selection that is recalculated from the library each time.
class SmartPlaylist {
  const SmartPlaylist({
    required this.id,
    required this.name,
    required this.rules,
    this.matchAll = true,
    this.sort = SmartSort.artist,
    this.limit = 0,
  });
  final String id, name;
  final List<SmartRule> rules;

  /// All rules (AND) or any of them (OR).
  final bool matchAll;
  final SmartSort sort;

  /// Zero keeps every match.
  final int limit;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'matchAll': matchAll,
    'sort': sort.name,
    'limit': limit,
    'rules': [for (final rule in rules) rule.toJson()],
  };

  static SmartPlaylist fromJson(Map<String, dynamic> json) => SmartPlaylist(
    id: json['id'] as String,
    name: json['name'] as String,
    matchAll: json['matchAll'] as bool? ?? true,
    sort: SmartSort.values.byName(json['sort'] as String? ?? 'artist'),
    limit: json['limit'] as int? ?? 0,
    rules: [
      for (final rule in json['rules'] as List)
        SmartRule.fromJson(Map<String, dynamic>.from(rule as Map)),
    ],
  );

  /// Reads what can be understood; a damaged entry does not hide the others.
  static List<SmartPlaylist> decode(String? text) {
    if (text == null) return [];
    try {
      final result = <SmartPlaylist>[];
      for (final entry in jsonDecode(text) as List) {
        try {
          result.add(
            SmartPlaylist.fromJson(Map<String, dynamic>.from(entry as Map)),
          );
        } catch (_) {}
      }
      return result;
    } catch (_) {
      return [];
    }
  }

  static String encode(List<SmartPlaylist> playlists) =>
      jsonEncode([for (final p in playlists) p.toJson()]);

  List<Track> evaluate({
    required List<Track> tracks,
    required Set<String> favorites,
    required Map<String, Map<String, Object?>> stats,
    required DateTime now,
    Random? random,
  }) {
    final active = rules.where((rule) => rule.complete).toList();
    // Without a usable rule nothing is selected, not the whole library.
    if (active.isEmpty) return [];
    final keys = {
      for (final rule in active) rule: searchKey(rule.value.trim()),
    };
    int plays(Track t) => stats[t.id]?['play_count'] as int? ?? 0;
    bool matches(Track t, SmartRule rule) {
      switch (rule.field.kind) {
        case SmartKind.text:
          final values = switch (rule.field) {
            SmartField.title => [t.title],
            SmartField.artist => [...t.artistNames, ...t.albumArtistNames],
            SmartField.album => [t.album],
            SmartField.genre => t.genreNames,
            _ => [t.format],
          }.map(searchKey);
          final needle = keys[rule]!;
          return switch (rule.op) {
            SmartOp.contains => values.any((v) => v.contains(needle)),
            SmartOp.notContains => !values.any((v) => v.contains(needle)),
            SmartOp.notEquals => !values.any((v) => v == needle),
            _ => values.any((v) => v == needle),
          };
        case SmartKind.number:
          final value = switch (rule.field) {
            SmartField.year => t.year?.toDouble(),
            SmartField.minutes =>
              t.duration > Duration.zero ? t.duration.inSeconds / 60 : null,
            _ => plays(t).toDouble(),
          };
          if (value == null) return false;
          return switch (rule.op) {
            SmartOp.greater => value > rule.number!,
            SmartOp.less => value < rule.number!,
            _ => value.floor() == rule.number!.floor(),
          };
        case SmartKind.flag:
          return favorites.contains(t.id) == (rule.op == SmartOp.yes);
        case SmartKind.days:
          final date = rule.field == SmartField.added
              ? t.addedAt
              : DateTime.tryParse(
                  stats[t.id]?['last_played'] as String? ?? '',
                );
          final within =
              date != null &&
              now.difference(date) <=
                  Duration(hours: (rule.number! * 24).round());
          return within == (rule.op == SmartOp.within);
      }
    }

    final result = tracks
        .where(
          (t) =>
              !t.libraryHidden &&
              (matchAll
                  ? active.every((rule) => matches(t, rule))
                  : active.any((rule) => matches(t, rule))),
        )
        .toList();
    int text(String a, String b) => searchKey(a).compareTo(searchKey(b));
    switch (sort) {
      case SmartSort.title:
        result.sort((a, b) => text(a.title, b.title));
      case SmartSort.artist:
        result.sort((a, b) {
          var order = text(a.artist, b.artist);
          if (order == 0) order = text(a.album, b.album);
          if (order == 0) {
            order = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
          }
          if (order == 0) {
            order = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
          }
          return order;
        });
      case SmartSort.recent:
        final never = DateTime(0);
        result.sort(
          (a, b) => (b.addedAt ?? never).compareTo(a.addedAt ?? never),
        );
      case SmartSort.mostPlayed:
        result.sort((a, b) => plays(b).compareTo(plays(a)));
      case SmartSort.random:
        result.shuffle(random);
    }
    return limit > 0 && result.length > limit
        ? result.sublist(0, limit)
        : result;
  }
}

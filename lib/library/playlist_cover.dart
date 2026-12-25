import 'dart:convert';
import 'dart:math';

/// How the app draws a cover.
enum CoverModel {
  disc,
  albums,
  name,
  artist,
  mosaic,
  // 5.2.0
  bars,
  tape,
  poster,
  letter,
  duotone,
  horizon,
}

/// What was chosen for the cover of a playlist. It goes with the playlist,
/// so that the cover can be drawn again when the name or the songs change.
class CoverStyle {
  const CoverStyle({
    this.model,
    this.color = 0,
    this.name = true,
    this.count = false,
    this.drawn = '',
  });

  /// Null until the first drawing, which knows what the playlist has.
  final CoverModel? model;

  /// One of the sixteen. The eight of 5.1.0 come first and keep their place.
  final int color;
  final bool name, count;

  /// Name and songs of the last drawing.
  final String drawn;

  static const colors = 16;

  CoverStyle copy({
    CoverModel? model,
    int? color,
    bool? name,
    bool? count,
    String? drawn,
  }) => CoverStyle(
    model: model ?? this.model,
    color: color ?? this.color,
    name: name ?? this.name,
    count: count ?? this.count,
    drawn: drawn ?? this.drawn,
  );

  /// Another one: the model and the color are never both the same.
  /// Only among the models that the playlist has something for.
  CoverStyle another(
    Random random, {
    required bool photo,
    bool albums = true,
    bool artists = true,
  }) {
    final models = [
      for (final each in CoverModel.values)
        if (each != model &&
            (photo || each != CoverModel.artist) &&
            (albums || each != CoverModel.duotone) &&
            (artists || each != CoverModel.poster))
          each,
    ];
    return copy(
      model: models[random.nextInt(models.length)],
      color: (color + 1 + random.nextInt(colors - 1)) % colors,
    );
  }

  String encode() => jsonEncode({
    'model': model?.name,
    'color': color,
    'name': name,
    'count': count,
    'drawn': drawn,
  });

  static CoverStyle? decode(String? text) {
    if (text == null) return null;
    try {
      final value = jsonDecode(text) as Map;
      return CoverStyle(
        model: CoverModel.values
            .where((m) => m.name == value['model'])
            .firstOrNull,
        color: (value['color'] as int).clamp(0, colors - 1),
        name: value['name'] != false,
        count: value['count'] == true,
        drawn: value['drawn'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

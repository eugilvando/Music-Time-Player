import 'dart:convert';

import 'parametric_eq.dart';

const equalizerPresets = <String, List<double>>{
  'Neutro': [0, 0, 0, 0, 0],
  'Reforço de graves': [6, 4, 0, -1, -2],
  'Reforço de agudos': [-2, -1, 0, 4, 6],
  'Voz': [-3, -1, 4, 3, -2],
  'Rock': [4, 2, -2, 3, 4],
  'Pop': [-1, 2, 4, 2, -1],
  'Jazz': [3, 1, 0, 2, 3],
  'Clássica': [3, 1, -1, 1, 3],
  'Eletrônica': [5, 3, -1, 2, 4],
};

/// Centers of the five bands.
const equalizerBands = [60, 230, 910, 3600, 14000];

/// Width of each band: wide enough to meet the next one, so two boosted
/// neighbors do not leave a hole between them.
const equalizerBandQ = .8;

List<EqFilter> bandFilters(List<double> gains) => [
  for (var i = 0; i < gains.length; i++)
    EqFilter('PK', equalizerBands[i].toDouble(), gains[i], equalizerBandQ),
];

/// Curves for speakers, which need something else than headphones: small
/// drivers cannot play the lowest bass, and boosting it only takes volume
/// away and distorts. These cut what is not heard and lift what is.
final speakerProfiles = <String, ParametricEqProfile>{
  for (final profile in [
    ParametricEqProfile('Caixas do computador', 0, const [
      EqFilter('LSC', 70, -8, .7),
      EqFilter('PK', 160, 4, 1),
      EqFilter('PK', 400, -2.5, 1.2),
      EqFilter('PK', 3000, 2.5, .9),
      EqFilter('HSC', 9000, 3, .7),
    ]),
    ParametricEqProfile('Alto-falantes de notebook', 0, const [
      EqFilter('LSC', 130, -10, .7),
      EqFilter('PK', 240, 4.5, 1),
      EqFilter('PK', 650, -2.5, 1.2),
      EqFilter('PK', 2500, 2, 1),
      EqFilter('HSC', 8000, 3, .7),
    ]),
    ParametricEqProfile('Volume baixo', 0, const [
      EqFilter('LSC', 110, 6, .7),
      EqFilter('PK', 400, -1.5, .8),
      EqFilter('HSC', 9000, 4, .7),
    ]),
  ])
    profile.name: profile,
};

/// Parametric profile behind a preset id: an imported AutoEQ one or one of
/// the speaker curves. Null for the five-band presets.
ParametricEqProfile? parametricFor(
  String id,
  Map<String, ParametricEqProfile> imported,
) => id.startsWith('autoeq:')
    ? imported[id.substring(7)]
    : id.startsWith('speaker:')
    ? speakerProfiles[id.substring(8)]
    : null;

bool validEqualizerPresets(Object? value) =>
    value is Map &&
    value.length <= 50 &&
    value.entries.every(
      (entry) =>
          entry.key is String &&
          (entry.key as String).trim().isNotEmpty &&
          (entry.key as String).length <= 60 &&
          entry.value is List &&
          (entry.value as List).length == 5 &&
          (entry.value as List).every(
            (gain) => gain is num && gain.isFinite && gain >= -12 && gain <= 12,
          ),
    );

Map<String, List<double>> decodeEqualizerPresets(String raw) {
  try {
    final value = jsonDecode(raw);
    if (!validEqualizerPresets(value)) return {};
    return (value as Map).map(
      (key, gains) => MapEntry(
        key as String,
        (gains as List).map((v) => (v as num).toDouble()).toList(),
      ),
    );
  } catch (_) {
    return {};
  }
}

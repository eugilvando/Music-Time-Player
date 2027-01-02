import 'dart:math' show Random;

import 'vivid_dialog.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/home_catalog.dart';
import '../library/moment_moods.dart' show moodMix;
import '../settings/app_settings.dart';
import 'mood_cards.dart';
import 'ui_language.dart';

const homeMixTypes = <String, String>{
  'artists': 'Artist mix',
  'artist_radio': 'Artist radio',
  'lastfm_overall': overallTopMix,
  'lastfm_month': monthTopMix,
  'favorites': 'Mix de favoritos',
  'discover': 'Descobertas da biblioteca',
  'rediscover': 'Redescobertas',
  'offline': 'Mix offline',
  'personal': 'Mix pessoal',
  'genres': 'Mixes por gênero',
  'decades': 'Mixes por década',
  'moods': 'Mixes por humor',
  ...homeRadioPrefixes,
};

bool isHomeRadio(String type) =>
    type == 'artist_radio' || homeRadioPrefixes.containsKey(type);

/// Icons of the filter of "Made for you", on Home and in Discover.
const mixGroupIcons = <String, IconData>{
  'all': Icons.grid_view,
  'mixes': Icons.queue_music,
  'moods': Icons.palette_outlined,
  'radios': Icons.graphic_eq,
  'smart': Icons.auto_awesome,
  'lastfm': Icons.bar_chart,
};

/// Whether a mix belongs to a group of the filter of "Made for you".
bool mixInGroup(String name, String group) {
  final type = homeMixType(name);
  return switch (group) {
    'radios' => isHomeRadio(type),
    'moods' => type == 'moods',
    'smart' => type == 'discover' || type == 'rediscover',
    'lastfm' => isTopMix(name),
    'mixes' =>
      !isHomeRadio(type) &&
          !isTopMix(name) &&
          type != 'moods' &&
          type != 'discover' &&
          type != 'rediscover',
    _ => true,
  };
}

String homeMixType(String name) {
  for (final entry in homeRadioPrefixes.entries) {
    if (name == entry.value || name.startsWith('${entry.value} · ')) {
      return entry.key;
    }
  }
  if (name.startsWith(moodMix)) return 'moods';
  if (name.startsWith('Artist mix · ')) return 'artists';
  if (name.startsWith('Artist radio · ')) return 'artist_radio';
  if (name == 'Mixes por artista') return 'artists';
  for (final entry in homeMixTypes.entries) {
    if (name == entry.value) return entry.key;
  }
  if (name.startsWith('Mix · ')) return 'genres';
  if (name.startsWith('Década · ')) return 'decades';
  if (name.startsWith('Artista · ')) return 'artists';
  return '';
}

/// The order of "Made for you": drawn each time the app opens and when the
/// mixes are made again. In between, a card stays where it is.
class MixOrder {
  MixOrder._();
  static int _seed = Random().nextInt(1 << 30);
  static void renew() => _seed = Random().nextInt(1 << 30);

  /// Tests look for a card where it was made.
  @visibleForTesting
  static bool fixed = false;

  static List<String> draw(Iterable<String> names, [String page = 'home']) {
    if (fixed) return names.toList();
    final places = {
      for (final name in names)
        name: Random(Object.hash(_seed, page, name)).nextDouble(),
    };
    return places.keys.toList()
      ..sort((a, b) => places[a]!.compareTo(places[b]!));
  }
}

/// The mixes the person left on, in the order drawn for [page].
Map<String, List<Track>> orderedHomeMixes(
  Map<String, List<Track>> mixes,
  AppSettings settings, {
  String page = 'home',
}) {
  final types = {
    ...settings.visualList('home_mix_types', homeMixTypes.keys.toList()),
    // Radios arrived in 4.0: lists saved before them still show them once.
    if (settings.preferences.getBool('visual.home_mix_types_40') != true)
      ...homeRadioPrefixes.keys,
    // And the moods in 5.2.5.
    if (settings.preferences.getBool('visual.home_mix_types_525') != true)
      'moods',
  };
  return {
    for (final name in MixOrder.draw(
      mixes.keys.where((name) => types.contains(homeMixType(name))),
      page,
    ))
      name: mixes[name]!,
  };
}

/// The mood of a mix, when it is of one.
String? mixMood(String name) =>
    name.startsWith(moodMix) ? name.substring(moodMix.length) : null;

String homeMixLabel(BuildContext context, String name) =>
    mixMood(name) != null
    ? moodQueue(context, mixMood(name)!)
    : homeRadioPrefixes.containsKey(homeMixType(name))
    ? ui(context, homeRadioPrefixes[homeMixType(name)]!)
    : name.startsWith('Artist mix ')
    ? ui(context, 'Artist mix')
    : name.startsWith('Artist radio ')
    ? ui(context, 'Artist radio')
    : ui(context, name);
String homeMixReference(String name) =>
    homeRadioPrefixes.containsKey(homeMixType(name))
    ? (name.contains(' · ') ? name.substring(name.indexOf(' · ') + 3) : '')
    : name.startsWith('Artist mix ')
    ? name.substring(13)
    : name.startsWith('Artist radio ')
    ? name.substring(15)
    : '';

Future<void> customizeHomeMixes(
  BuildContext context,
  AppSettings settings,
) async {
  final selected = settings
      .visualList('home_mix_types', homeMixTypes.keys.toList())
      .where(homeMixTypes.containsKey)
      .toSet();
  if (settings.preferences.getBool('visual.home_mix_types_525') != true) {
    selected.add('moods');
  }
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => MtDialog(
        title: const UiText('Modelos do Feito para você'),
        content: SizedBox(
          width: 440,
          height: (MediaQuery.sizeOf(context).height * .5).clamp(160.0, 440.0),
          child: SingleChildScrollView(
            child: Column(children: [
              for (final MapEntry(key: id, value: name) in homeMixTypes.entries)
                CheckboxListTile(
                  key: ValueKey('mix-type.$id'),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: UiText(name),
                  value: selected.contains(id),
                  onChanged: (value) => update(
                    () => value == true ? selected.add(id) : selected.remove(id),
                  ),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Salvar'),
          ),
        ],
      ),
    ),
  );
  if (accepted == true) {
    await settings.updateVisual(
      'home_mix_types',
      homeMixTypes.keys.where(selected.contains).toList(),
    );
    await settings.updateVisual('home_mix_types_40', true);
    await settings.updateVisual('home_mix_types_525', true);
  }
}


/// Full title of a mix, with its reference (artist, genre, decade…).
String homeMixTitle(BuildContext context, String name) {
  final reference = homeMixReference(name);
  return homeRadioPrefixes.containsKey(homeMixType(name)) && reference.isNotEmpty
      ? '${homeMixLabel(context, name)} · $reference'
      : homeRadioPrefixes.containsKey(homeMixType(name))
      ? homeMixLabel(context, name)
      : mixMood(name) != null
      ? homeMixLabel(context, name)
      : ui(context, name);
}

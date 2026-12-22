import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/home_catalog.dart';
import '../settings/app_settings.dart';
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
  ...homeRadioPrefixes,
};

bool isHomeRadio(String type) =>
    type == 'artist_radio' || homeRadioPrefixes.containsKey(type);

/// Icons of the filter of "Made for you", on Home and in Discover.
const mixGroupIcons = <String, IconData>{
  'all': Icons.grid_view,
  'mixes': Icons.queue_music,
  'radios': Icons.graphic_eq,
  'smart': Icons.auto_awesome,
  'lastfm': Icons.bar_chart,
};

/// Whether a mix belongs to a group of the filter of "Made for you".
bool mixInGroup(String name, String group) {
  final type = homeMixType(name);
  return switch (group) {
    'radios' => isHomeRadio(type),
    'smart' => type == 'discover' || type == 'rediscover',
    'lastfm' => isTopMix(name),
    'mixes' =>
      !isHomeRadio(type) &&
          !isTopMix(name) &&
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

Map<String, List<Track>> orderedHomeMixes(
  Map<String, List<Track>> mixes,
  AppSettings settings,
) => {
  for (final type in {
    ...settings.visualList('home_mix_types', homeMixTypes.keys.toList()),
    // Radios arrived in 4.0: lists saved before them still show them once.
    if (settings.preferences.getBool('visual.home_mix_types_40') != true)
      ...homeRadioPrefixes.keys,
  })
    for (final entry in mixes.entries)
      if (homeMixType(entry.key) == type) entry.key: entry.value,
};

String homeMixLabel(BuildContext context, String name) =>
    homeRadioPrefixes.containsKey(homeMixType(name))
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
  final order = [
    ...selected,
    ...homeMixTypes.keys.where((id) => !selected.contains(id)),
  ];
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Modelos do Feito para você'),
        content: SizedBox(
          width: 440,
          height: (MediaQuery.sizeOf(context).height * .5).clamp(160.0, 440.0),
          child: Column(
            children: [
              const UiText(
                'Marque os modelos desejados e arraste para mudar a ordem.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: order.length,
                  onReorderItem: (oldIndex, newIndex) => update(
                    () => order.insert(newIndex, order.removeAt(oldIndex)),
                  ),
                  itemBuilder: (context, index) {
                    final id = order[index];
                    return CheckboxListTile(
                      key: ValueKey('mix-type.$id'),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: UiText(homeMixTypes[id]!),
                      value: selected.contains(id),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      }),
                    );
                  },
                ),
              ),
            ],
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
      order.where(selected.contains).toList(),
    );
    await settings.updateVisual('home_mix_types_40', true);
  }
}


/// Full title of a mix, with its reference (artist, genre, decade…).
String homeMixTitle(BuildContext context, String name) {
  final reference = homeMixReference(name);
  return homeRadioPrefixes.containsKey(homeMixType(name)) && reference.isNotEmpty
      ? '${homeMixLabel(context, name)} · $reference'
      : homeRadioPrefixes.containsKey(homeMixType(name))
      ? homeMixLabel(context, name)
      : ui(context, name);
}

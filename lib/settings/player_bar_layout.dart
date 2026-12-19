import 'app_settings.dart';

/// Stable IDs used by the bar, organizer and portable preferences.
const playerBarItems = <String, String>{
  'cover': 'Capa',
  'info': 'Título e informações da faixa',
  'previous': 'Anterior',
  'play': 'Reproduzir / pausar',
  'next': 'Próxima',
  'shuffle': 'Aleatório',
  'repeat': 'Repetição',
  'favorite': 'Favorito',
  'actions': 'Ações da faixa',
  'lastfm': 'Status Last.fm',
  'elapsed': 'Tempo decorrido',
  'progress': 'Barra de progresso',
  'duration': 'Duração da faixa',
  'volume': 'Volume',
  'offline': 'Disponibilidade da faixa',
  'continuous': 'Play contínuo',
  'lyrics': 'Letras',
  'queue': 'Fila',
  'sleep': 'Timer de sono',
  'mini': 'Mini player',
  'expand': 'Tocando agora / tela cheia',
  'separator1': 'Separador 1',
  'separator2': 'Separador 2',
  'separator3': 'Separador 3',
};

List<String> playerBarOrder(AppSettings settings) => {
  ...settings
      .visualList('bar_item_order', playerBarItems.keys.toList())
      .where(playerBarItems.containsKey),
  ...playerBarItems.keys,
}.toList();

Set<String> playerBarVisible(AppSettings settings) => settings
    .visualList(
      'bar_items',
      playerBarItems.keys
          .where(
            (id) => switch (id) {
              'separator1' || 'separator2' || 'separator3' => false,
              'shuffle' ||
              'repeat' => settings.visualBool('secondary_controls'),
              'progress' => settings.visualBool('show_progress'),
              'elapsed' || 'duration' =>
                settings.visualBool('show_progress') &&
                    settings.visualBool('show_times'),
              'volume' => settings.visualBool('show_volume'),
              _ => true,
            },
          )
          .toList(),
    )
    .where(playerBarItems.containsKey)
    .toSet()
  // Items added in 4.0 show up once for bars organized before them.
  ..addAll(
    const {'sleep', 'mini'}.where(
      (id) =>
          settings.preferences.getStringList('visual.bar_items') != null &&
          !settings.visualList('bar_item_order', const []).contains(id),
    ),
  );

/// Ready-made sets of visible items. The order chosen by the user is kept.
Map<String, Set<String>> get playerBarPresets => {
  'Completa': playerBarItems.keys
      .where((id) => !id.startsWith('separator'))
      .toSet(),
  'Essencial': const {
    'cover',
    'info',
    'previous',
    'play',
    'next',
    'elapsed',
    'progress',
    'duration',
    'volume',
    'continuous',
    'lyrics',
    'queue',
    'sleep',
    'mini',
    'expand',
  },
};

/// The preset that matches [visible], or null for a personal set.
String? matchingPlayerBarPreset(Set<String> visible) {
  for (final preset in playerBarPresets.entries) {
    if (preset.value.length == visible.length &&
        preset.value.containsAll(visible)) {
      return preset.key;
    }
  }
  return null;
}

/// Shows a preset. A personal set is saved first so it can be brought back.
Future<void> applyPlayerBarPreset(AppSettings settings, String name) async {
  final visible = playerBarVisible(settings);
  if (matchingPlayerBarPreset(visible) == null) {
    // Stored as text: earlier versions accept unknown text preferences when
    // restoring a backup, but reject unknown lists.
    await settings.updateVisual(
      'bar_saved',
      playerBarOrder(settings).where(visible.contains).join(','),
    );
  }
  final next = name == 'Minha'
      ? savedPlayerBarItems(settings)
      : playerBarPresets[name]!;
  if (next.isEmpty) return;
  await settings.updateVisual(
    'bar_items',
    playerBarOrder(settings).where(next.contains).toList(),
  );
}

Set<String> savedPlayerBarItems(AppSettings settings) => settings
    .visualChoice('bar_saved', '')
    .split(',')
    .where(playerBarItems.containsKey)
    .toSet();

bool validPlayerBarItems(Object? value) =>
    value is List &&
    value.every((id) => id is String && playerBarItems.containsKey(id)) &&
    value.toSet().length == value.length;

import 'app_settings.dart';

/// A part of the player bar that moves as a whole. Inside it the order is
/// always the same and things can only be taken out or put back.
enum BarBlock {
  music('Música'),
  controls('Controles'),
  progress('Progresso'),
  sound('Som'),
  panels('Painéis');

  const BarBlock(this.label);
  final String label;

  /// What can be in it, in order.
  Iterable<String> get items =>
      barItems.entries.where((e) => e.value.$1 == this).map((e) => e.key);
}

/// Everything the bar can have: the block and the name.
const barItems = <String, (BarBlock, String)>{
  'cover': (BarBlock.music, 'Capa'),
  'title': (BarBlock.music, 'Nome'),
  'artist': (BarBlock.music, 'Artista e álbum'),
  'favorite': (BarBlock.music, 'Favorita'),
  'offline': (BarBlock.music, 'Onde está o arquivo'),
  'actions': (BarBlock.music, 'Menu da faixa'),
  'scrobblers': (BarBlock.music, 'Status dos scrobblers'),
  'play': (BarBlock.controls, 'Tocar'),
  'skip': (BarBlock.controls, 'Anterior e próxima'),
  'shuffle': (BarBlock.controls, 'Aleatório'),
  'repeat': (BarBlock.controls, 'Repetir'),
  'continuous': (BarBlock.controls, 'Play contínuo'),
  'line': (BarBlock.progress, 'Linha'),
  'times': (BarBlock.progress, 'Tempos'),
  'volume': (BarBlock.sound, 'Volume'),
  'sleep': (BarBlock.sound, 'Timer para dormir'),
  'lyrics': (BarBlock.panels, 'Letra'),
  'queue': (BarBlock.panels, 'Fila'),
  'expand': (BarBlock.panels, 'Tocando agora'),
  'mini': (BarBlock.panels, 'Mini player'),
};

/// Out of the bar until the person asks for them; the actions among them are
/// in the button More.
const barExtras = {
  'offline',
  'actions',
  'scrobblers',
  'continuous',
  'sleep',
  'mini',
};

/// The bar always has it.
const barAlways = 'play';

Set<String> get defaultBarItems => {
  for (final id in barItems.keys)
    if (!barExtras.contains(id)) id,
};

/// The blocks from left to right.
List<BarBlock> barBlocks(AppSettings settings) {
  final saved = settings.visualChoice('bar_blocks', '');
  final names = saved.isNotEmpty ? saved.split(',') : _earlierOrder(settings);
  return {
    for (final name in names)
      for (final block in BarBlock.values)
        if (block.name == name) block,
    ...BarBlock.values,
  }.toList();
}

/// What the person wants in the bar. A narrow window may show less.
Set<String> barShown(AppSettings settings) {
  // Text and not a list: earlier versions accept unknown texts when they
  // restore a backup, and refuse unknown lists.
  final saved = settings.preferences.containsKey('visual.bar_shown')
      ? settings.visualChoice('bar_shown', '').split(',').toSet()
      : null;
  return {
    for (final id in barItems.keys)
      if (id == barAlways ||
          (saved ?? defaultBarItems.difference(_earlierHidden(settings)))
              .contains(id))
        id,
  };
}

/// The items of [block] that are in the bar, in order.
List<String> barItemsOf(BarBlock block, Set<String> shown) =>
    block.items.where(shown.contains).toList();

Future<void> moveBarBlock(AppSettings settings, BarBlock block, int to) {
  final next = barBlocks(settings)..remove(block);
  next.insert(to.clamp(0, next.length), block);
  return settings.updateVisual(
    'bar_blocks',
    next.map((block) => block.name).join(','),
  );
}

Future<void> showBarItem(AppSettings settings, String id, bool on) {
  final next = barShown(settings);
  on ? next.add(id) : next.remove(id);
  return settings.updateVisual(
    'bar_shown',
    barItems.keys.where(next.contains).join(','),
  );
}

Future<void> restoreBar(AppSettings settings) async {
  await settings.updateVisual(
    'bar_blocks',
    BarBlock.values.map((block) => block.name).join(','),
  );
  await settings.updateVisual('bar_shown', defaultBarItems.join(','));
  await settings.updateVisual('bar_size', 'medium');
}

// Until 5.0.1 every button was moved and hidden by itself. Those choices stay
// saved, so going back to an earlier version finds them, and the blocks start
// from them.

const _earlier = <String, BarBlock?>{
  'cover': BarBlock.music,
  'info': BarBlock.music,
  'previous': BarBlock.controls,
  'play': BarBlock.controls,
  'next': BarBlock.controls,
  'shuffle': BarBlock.controls,
  'repeat': BarBlock.controls,
  'favorite': BarBlock.music,
  'actions': BarBlock.music,
  'lastfm': BarBlock.music,
  'elapsed': BarBlock.progress,
  'progress': BarBlock.progress,
  'duration': BarBlock.progress,
  'volume': BarBlock.sound,
  'offline': BarBlock.music,
  'lyrics': BarBlock.panels,
  'queue': BarBlock.panels,
  'continuous': BarBlock.controls,
  'sleep': BarBlock.sound,
  'mini': BarBlock.panels,
  'expand': BarBlock.panels,
  'separator1': null,
  'separator2': null,
  'separator3': null,
};

/// What stands for each block in an order made button by button.
const _anchors = {
  BarBlock.music: 'info',
  BarBlock.controls: 'play',
  BarBlock.progress: 'progress',
  BarBlock.sound: 'volume',
  BarBlock.panels: 'queue',
};

List<String> _earlierOrder(AppSettings settings) {
  final order = settings.visualList('bar_item_order', const []);
  if (order.isEmpty) return const [];
  int place(BarBlock block) {
    final at = order.indexOf(_anchors[block]!);
    return at < 0 ? order.length : at;
  }

  final blocks = BarBlock.values.toList()
    ..sort((a, b) {
      final by = place(a).compareTo(place(b));
      return by != 0 ? by : a.index.compareTo(b.index);
    });
  return [for (final block in blocks) block.name];
}

Set<String> _earlierHidden(AppSettings settings) {
  final prefs = settings.preferences;
  final saved = prefs.getStringList('visual.bar_items');
  bool hidden(String id) => saved != null
      ? !saved.contains(id)
      : switch (id) {
          'shuffle' || 'repeat' => !settings.visualBool('secondary_controls'),
          'progress' => !settings.visualBool('show_progress'),
          'elapsed' || 'duration' =>
            !settings.visualBool('show_progress') ||
                !settings.visualBool('show_times'),
          'volume' => !settings.visualBool('show_volume'),
          _ => false,
        };
  final fields = prefs.getStringList('visual.bar_fields');
  return {
    for (final id in const [
      'cover',
      'favorite',
      'shuffle',
      'repeat',
      'volume',
      'lyrics',
      'queue',
      'expand',
    ])
      if (hidden(id)) id,
    if (hidden('info')) ...['title', 'artist'],
    if (fields != null &&
        !fields.contains('artist') &&
        !fields.contains('album'))
      'artist',
    if (hidden('previous') && hidden('next')) 'skip',
    if (hidden('progress')) 'line',
    if (hidden('elapsed') && hidden('duration')) 'times',
  };
}

/// Lists saved by earlier versions, as they come in a backup.
bool validPlayerBarItems(Object? value) =>
    value is List &&
    value.every((id) => id is String && _earlier.containsKey(id)) &&
    value.toSet().length == value.length;

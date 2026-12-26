/// What helps to understand a report: the app, the system and the size of the
/// library. Never names of songs, folders, addresses, accounts or keys, so it
/// only receives numbers and kinds.
String reportInfo({
  required bool english,
  required String version,
  required String system,
  required (int width, int height, double scale) window,
  required int songs,
  required int playlists,
  required int plays,
  required List<ReportSource> sources,
  required bool offline,
  required String theme,
  required String layout,
  String stops = '',
}) {
  String t(String pt, String en) => english ? en : pt;
  final kinds = <String, (int, int)>{};
  for (final source in sources) {
    final (all, down) = kinds[source.kind] ?? (0, 0);
    kinds[source.kind] = (all + 1, down + (source.available ? 0 : 1));
  }
  final list = [
    for (final MapEntry(key: kind, value: (all, down)) in kinds.entries)
      '${reportSourceName(kind, english)}${all > 1 ? ' × $all' : ''}'
          '${down > 0 ? t(' ($down indisponível)', ' ($down unavailable)') : ''}',
  ];
  final (width, height, scale) = window;
  return [
    'Music Time $version',
    '${t('Sistema', 'System')}: ${system.replaceAll(RegExp(r'\s+'), ' ').trim()}',
    '${t('Janela', 'Window')}: $width × $height, ${(scale * 100).round()}%',
    '${t('Biblioteca', 'Library')}: $songs ${t('músicas', 'songs')}, '
        '$playlists playlists, $plays ${t('reproduções', 'plays')}',
    '${t('Fontes', 'Sources')}: ${list.isEmpty ? t('nenhuma', 'none') : list.join(', ')}',
    '${t('Modo offline', 'Offline mode')}: ${offline ? t('ligado', 'on') : t('desligado', 'off')}',
    '${t('Idioma', 'Language')}: ${t('português', 'English')}, '
        '${t('tema', 'theme')} $theme, $layout',
    if (stops.isNotEmpty) '${t('Tela parada', 'Screen stopped')}: $stops',
  ].join('\n');
}

typedef ReportSource = ({String kind, bool available});

/// Unknown kinds stay generic: a kind never carries a name given by a person.
String reportSourceName(String kind, bool english) => switch (kind) {
  'local' => english ? 'Computer folder' : 'Pasta do computador',
  'smb' || 'network' => english ? 'Network folder' : 'Pasta de rede',
  'onedrive' => 'OneDrive',
  'google' => 'Google Drive',
  'webdav' => 'WebDAV',
  'jellyfin' => 'Jellyfin',
  'emby' => 'Emby',
  _ => english ? 'Other' : 'Outra',
};

import 'package:flutter/material.dart';

enum AppSection {
  home('Início', Icons.home),
  nowPlaying('Tocando agora', Icons.play_circle),
  discover('Descobrir', Icons.explore),
  library('Biblioteca', Icons.library_music),
  songs('Músicas', Icons.music_note),
  years('Anos', Icons.calendar_month),
  genres('Gêneros', Icons.category),
  artists('Artistas', Icons.people),
  albums('Álbuns', Icons.album),
  folders('Pastas', Icons.folder),
  favorites('Favoritos', Icons.favorite),
  playlists('Playlists', Icons.playlist_play),
  downloads('Downloads', Icons.download),
  history('Histórico', Icons.history),
  insights('Estatísticas', Icons.bar_chart),
  settings('Configurações', Icons.settings);

  const AppSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

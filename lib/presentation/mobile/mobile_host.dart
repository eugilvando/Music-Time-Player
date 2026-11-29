import 'package:flutter/material.dart';

import '../../application/player_controller.dart';
import '../../domain/track.dart';
import '../../lyrics/lyrics.dart';
import '../../offline/download_manager.dart';
import '../../persistence/library_store.dart';
import '../../settings/app_settings.dart';
import '../../sources/provider_connections.dart';
import '../cover_scope.dart';
import '../navigation.dart';
import '../settings_dialog.dart' show SettingsCategory;

/// What the phone screens need from the library screen, which keeps owning
/// playback, sources and downloads.
abstract class MobileHost {
  PlayerController get player;
  AppSettings get settings;
  LibraryStore get store;
  DownloadManager get downloads;
  ProviderConnections get providers;
  CatalogCoverCache get covers;
  List<Track> get tracks;
  Set<String> get favorites;
  int get revision;
  bool get loading;
  List<String> get errors;

  /// The existing page for the current application section.
  Widget sectionPage();
  void showSection(AppSection section, {SettingsCategory? category});

  /// Opens a catalogue page at its first level.
  void openCatalog(AppSection section);
  void openFilters();
  Future<void> play(List<Track> values, int index, {String? title});
  Future<void> selectionAction(String action, List<Track> values);
  Future<void> trackAction(Track track, String action);
  Future<void> toggleFavorite(Track track);
  Future<void> saveQueue();
  Future<void> saveQueueAsPlaylist();
  Future<LyricsDocument?> lyrics(Track track, bool refresh);
  Future<void> rememberEqualizer();
  Future<Set<String>> offlineIds();
  Future<Map<String, int>> storageUse();
  Future<void> restoreBackupFile();
  Future<void> addMusicFolder();
}

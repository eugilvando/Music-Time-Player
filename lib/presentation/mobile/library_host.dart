part of '../library_screen.dart';

/// Connects the phone screens to the library screen that owns playback,
/// sources and downloads.
class _PhoneHost implements MobileHost {
  _PhoneHost(this.state);
  final _LibraryScreenState state;

  @override
  PlayerController get player => state.controller;
  @override
  AppSettings get settings => state.widget.settings;
  @override
  LibraryStore get store => state.widget.store;
  @override
  DownloadManager get downloads => state.downloads;
  @override
  ProviderConnections get providers => state.providers;
  @override
  CatalogCoverCache get covers => state.coverCache;
  @override
  List<Track> get tracks => state.tracks;
  @override
  Set<String> get favorites => state.favorites;
  @override
  int get revision => state.catalogRevision;
  @override
  bool get loading => state.loading;
  @override
  List<String> get errors => [?state.storageError, ?state.controller.error];

  @override
  Widget sectionPage() => state.currentPage();
  @override
  void showSection(AppSection section, {SettingsCategory? category}) =>
      state.showPhoneSection(section, category);
  @override
  void openCatalog(AppSection section) => state.openPhoneCatalog(section);
  @override
  void openFilters() => state.catalogKey.currentState?.editFilters();
  @override
  Future<void> play(List<Track> values, int index, {String? title}) =>
      state.play(values, index, title: title);
  @override
  Future<void> selectionAction(String action, List<Track> values) =>
      state.catalogAction(action, values);
  @override
  Future<void> trackAction(Track track, String action) =>
      state.performTrackAction(track, action);
  @override
  Future<void> toggleFavorite(Track track) => state.favorite(track);
  @override
  Future<void> saveQueue() => state.save();
  @override
  Future<void> saveQueueAsPlaylist() async {
    final saved = await state.saveSelection(List<Track>.of(player.queue));
    if (saved && state.mounted) await state.reloadCatalog();
  }

  @override
  Future<LyricsDocument?> lyrics(Track track, bool refresh) =>
      state.libraryLyrics.load(track, refresh);
  @override
  Future<void> rememberEqualizer() async {
    await state.outputEqualizer?.rememberCurrent();
  }
  @override
  Future<Set<String>> offlineIds() => state.availableOffline();
  @override
  Future<Map<String, int>> storageUse() async {
    var permanent = 0, cache = 0;
    for (final row in await store.downloadTasks(includeCovers: false)) {
      if (row['status'] == 'complete') {
        permanent += row['received'] as int? ?? 0;
      }
    }
    for (final row in await state.mediaCache.rows(validOnly: true)) {
      cache += row['bytes'] as int? ?? 0;
    }
    return {'permanent': permanent, 'cache': cache};
  }

  @override
  Future<void> restoreBackupFile() => state.restoreBackup();
  @override
  Future<void> addMusicFolder() => state.addFolder();
}

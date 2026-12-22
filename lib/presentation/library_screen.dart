import 'artist_portrait.dart';
import 'artwork_image.dart';
import 'library_hub.dart';
import 'queue_panel.dart';
import 'fullscreen_now_playing.dart';
import 'playback_shortcuts.dart';
import '../library/artist_ranking.dart';
import '../library/insight_artist_templates.dart';
import '../platform/output_equalizer.dart';
import 'insights_sources_page.dart';
import '../library/listening_insights.dart';
import 'resizable_side_panel.dart';
import 'design_icon.dart';
import 'backup_options.dart';
import '../persistence/backup_archive.dart';
import '../persistence/backup_file.dart';
import 'backup_progress.dart';
import 'design_tokens.dart';
import 'page_background.dart';
import 'top_nav.dart' show TopBarGlass;
import '../lyrics/lyrics_view.dart';
import 'exit_confirmation.dart';
import '../library/catalog.dart' show CatalogGroup, CatalogIndex;
import '../library/home_catalog.dart' show HomeWork, prepareSelectedHome;
import 'home_mix_picker.dart' show orderedHomeMixes;
import 'global_library_search.dart';
import 'media_indicators.dart';
import 'track_availability_button.dart';


import 'metadata_editor.dart';
import '../offline/media_cache.dart';
import '../platform/background_mode.dart';
import '../platform/native_memory.dart';
import '../lyrics/library_lyrics.dart';
import '../library/intelligent_queue.dart';
import '../library/catalog.dart' show artistNameKey;
import '../library/artist_similarity.dart';
import '../library/artist_selection.dart';
import 'artist_selection_dialog.dart';
import 'stage.dart';
import 'ui_language.dart';

import 'dart:math';

import 'catalog_browser.dart';
import 'catalog_search_field.dart';
import 'home_page.dart';
import 'window_controls.dart';
import 'cover_scope.dart';
import 'cover_accent.dart';
import '../persistence/app_data.dart';
import '../sources/microsoft_auth.dart';

import 'package:path/path.dart' as path;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../library/local_metadata.dart';
import '../library/local_source_sync.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../application/auto_sync.dart';
import '../application/player_controller.dart';
import '../application/playback_save_coordinator.dart';
import '../domain/track.dart';
import '../domain/queue_navigation.dart';
import '../domain/scrobble_policy.dart';
import '../domain/history_policy.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'settings_dialog.dart';
import 'local_sources_panel.dart';
import 'playlists_dialog.dart';
import 'navigation.dart';
import 'player_bar.dart';
import 'collection_browser.dart';
import 'now_playing_page.dart';

import 'package:window_manager/window_manager.dart';

import '../sources/provider_connections.dart';
import '../offline/download_manager.dart';
import 'discover_page.dart';
import '../persistence/auto_backup.dart';
import 'backup_panel.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'playlist_folder_panel.dart';
import '../library/playlist_folder.dart';
import 'downloads_page.dart';
import 'search_launcher.dart';
import 'history_page.dart';
import '../platform/global_hotkeys.dart';
import '../platform/windows_integration.dart';
import '../offline/prefetch_scheduler.dart';
import '../application/playback_diagnostics.dart';
import '../platform/mini_window.dart';
import 'mini_player.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    this.section = AppSection.home,
    this.onMenu,
    this.menuTooltip = 'Menu',
    required this.onNavigate,
    required this.settings,
    required this.store,
    this.nativeIntegration = false,
    this.validation = false,
    this.designPreview = false,
    this.sidebar,
    this.topNav,
    this.subNav,
    this.topTrailing,
    this.smokeAudio,
    this.navigationReset = 0,
  });
  final AppSettings settings;
  final LibraryStore store;
  final bool nativeIntegration, validation;
  final bool designPreview;
  final Widget? sidebar;
  final Widget? topNav;
  final Widget? subNav;
  final Widget? topTrailing;
  final int navigationReset;
  final String? smokeAudio;
  final AppSection section;
  final VoidCallback? onMenu;
  final String menuTooltip;
  final ValueChanged<AppSection> onNavigate;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final PlayerController controller;
  late final LocalSourceSync localSync;
  late final CatalogCoverCache coverCache;
  late final CoverAccent coverAccent;
  late final ProviderConnections providers;
  late final DownloadManager downloads;
  WindowsIntegration? windows;
  GlobalHotkeys? hotkeys;
  final historyClaims = <String>{};
  final tracks = <Track>[];
  String query = '';
  SettingsCategory? settingsDestination;
  int catalogRevision = 0;

  /// Plays recorded; each one also bumps [catalogRevision] for the views that
  /// show listening (Home, statistics). The library itself only changes with
  /// [libraryRevision], so covers and the catalog index are kept after a play.
  int historyRevision = 0;
  int get libraryRevision => catalogRevision - historyRevision;
  int indicatorRevision = -1;
  Set<String> indicatorFavorites = {}, indicatorAlbumCollections = {};
  Set<String> get indicatorCollections {
    final current = widget.settings.collectionFavorites;
    if (indicatorRevision != catalogRevision ||
        !setEquals(current, indicatorFavorites)) {
      indicatorRevision = catalogRevision;
      indicatorFavorites = current;
      indicatorAlbumCollections = {
        ...current,
        ...canonicalAlbumFavorites(tracks, current),
      };
    }
    return indicatorAlbumCollections;
  }

  int? selectedPlaylist;
  bool? lyricsOpen;
  bool get lyricsActive =>
      lyricsOpen ?? widget.settings.nowPlayingStyle == 'lyrics';

  /// In *Now playing* the lyrics are part of the page, beside the cover, and
  /// the panel is left for the queue.
  bool get lyricsInPage =>
      topBar &&
      widget.section == AppSection.nowPlaying &&
      MediaQuery.sizeOf(context).width >= 900;
  bool get lyricsPanel => lyricsActive && !lyricsInPage;
  bool get pageLyrics {
    final content = widget.settings.visualChoice('now_playing_content', '');
    return content.isEmpty
        ? widget.settings.nowPlayingStyle == 'lyrics_only'
        : content != 'cover';
  }

  /// The colors of *Now playing* over the whole window.
  StageColors? get stage =>
      topBar &&
          widget.section == AppSection.nowPlaying &&
          !(globalSearch && (searchOpen || query.trim().isNotEmpty)) &&
          controller.current != null
      ? stageColors(context, widget.settings)
      : null;
  Set<String> favorites = {};
  bool favoritesOnly = false;
  String? storageError;
  bool loading = true, saving = false;
  String lastSaved = '';
  late final MediaCache mediaCache;
  late final libraryLyrics = LibraryLyrics(
    downloads,
    durationFor: (track) => controller.current?.id == track.id
        ? controller.duration
        : Duration.zero,
  );
  Timer? cacheTimer, autoSyncTimer;
  late final PlaylistFolder playlistFolder;
  late final AutoBackup autoBackup;
  Timer? backupTimer;
  Future<String?> appVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return null;
    }
  }
  PlaylistFolderChoice get folderChoice =>
      PlaylistFolderChoice(widget.settings.preferences);
  late final AutoSync autoSync = AutoSync(
    preferences: widget.settings.preferences,
    interval: () {
      final hours =
          int.tryParse(
            widget.settings.visualChoice('auto_sync_hours', '0'),
          ) ??
          0;
      return hours > 0 ? Duration(hours: hours) : null;
    },
    canRun: () =>
        mounted &&
        !shutdownRequested &&
        !loading &&
        !localSync.running &&
        !providers.anyMicrosoftBusy &&
        !providers.anyMicrosoftLoginPending &&
        providers.additional.busy.isEmpty &&
        !downloads.running &&
        !controller.playing &&
        !controller.opening &&
        !(widget.settings.preferences.getBool('visual.offline_only') ??
            false) &&
        !(widget.settings.preferences.getBool('integrations.local_only') ??
            false),
    tasks: autoSyncTasks,
  );

  Future<List<Future<void> Function()>> autoSyncTasks() async {
    final folders = await widget.store.localSources();
    await providers.refreshStatus();
    return [
      for (final row in folders)
        if (row['id'] != 'legacy' &&
            !(row['id'] as String).startsWith('files:'))
          () => localSync.sync(row['id'] as String),
      for (final source in providers.microsoftSources)
        if (source.microsoftConnected && source.microsoftFolderSelected)
          source.importMicrosoft,
      for (final source in providers.additional.connections)
        if (source.connected) () => providers.additional.sync(source),
    ];
  }

  Future<void> runAutoSync() async {
    try {
      final before = await widget.store.catalogVersion();
      if (await autoSync.tick() == 0 || !mounted) return;
      // Most checks find nothing new: the screens stay as they are.
      if (await widget.store.catalogVersion() != before) await reloadCatalog();
    } catch (_) {
      // The next check tries again; manual synchronization reports errors.
    }
  }
  late final PrefetchScheduler prefetch;
  List<int>? savedLayout;
  String playbackConfiguration = '';
  String flowConfiguration = '';
  bool shutdownRequested = false;
  bool importingBackup = false;
  late final playbackSaves = PlaybackSaveCoordinator(_writePlayback);
  Timer? saveTimer;
  final catalogKey = GlobalKey<CatalogBrowserState>();
  final catalogMemory = CatalogMemory();
  late final listeningInsights = ListeningInsightsRepository(
    widget.store,
    providers.lastfm,
  );
  late final insightSources = InsightsSourceRepositories(
    widget.store,
    providers,
    catalog: () => tracks,
  );
  Widget? cachedLibraryPage;
  String cachedLibraryPageKey = '';
  final queueScaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    BackgroundMode.instance.addTrim(trimMemory);
    localSync = LocalSourceSync(widget.store);
    coverCache = CatalogCoverCache(widget.store);
    coverAccent = CoverAccent(widget.settings, coverCache.load);
    providers = ProviderConnections(
      widget.settings.preferences,
      widget.store,
      vault: widget.designPreview
          ? const SystemVault(prefix: 'music_time.design_review.')
          : widget.validation
          ? const SystemVault(prefix: 'music_time.validation.')
          : const SystemVault(),
    );
    mediaCache = MediaCache(
      widget.store,
      providers,
      directory: (widget.validation || widget.designPreview)
          ? () => Future.value(
              Directory(
                path.join(
                  path.dirname(widget.store.database.path),
                  'media-cache',
                ),
              ),
            )
          : null,
    );
    prefetch = PrefetchScheduler(mediaCache);
    downloads = DownloadManager(
      widget.store,
      providers,
      cache: mediaCache,
      directory: widget.designPreview
          ? () async => Directory(
              path.join(path.dirname(widget.store.database.path), 'offline'),
            )
          : null,
    );
    widget.store.beforeSourceRemoval = (ids) async {
      if (ids.any((id) => controller.queue.any((t) => t.id == id))) {
        if (controller.opening || controller.playing) {
          throw StateError('Pause playback before removing this source.');
        }
        await controller.removeSourceTracks(ids.toSet());
        await playbackSaves.flush();
      }
      await downloads.removeSourceTracks(ids);
    };
    downloads.addListener(scheduleAvailability);
    mediaCache.addListener(cacheChanged);
    widget.settings.addListener(configurePlayback);
    playlistFolder = PlaylistFolder(
      store: widget.store,
      folder: () => folderChoice.folder,
      sendNew: () => folderChoice.sendNew,
      shrinkCover: playlistCoverFrom,
      // The songs must be in the library before their playlists are read.
      canRun: () =>
          mounted &&
          !loading &&
          !importingBackup &&
          !shutdownRequested &&
          tracks.isNotEmpty,
      onChanged: () {
        if (mounted) setState(markCatalogDirty);
      },
    );
    autoBackup = AutoBackup(
      store: widget.store,
      preferences: widget.settings.preferences,
      vault: providers.vault,
      app: appVersion,
      canRun: () =>
          mounted &&
          !dataBusy &&
          !importingBackup &&
          !shutdownRequested &&
          !controller.playing &&
          tracks.isNotEmpty,
    );
    if (!widget.validation && !widget.designPreview) {
      playlistFolder.start();
      autoSyncTimer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => unawaited(runAutoSync()),
      );
      // The first one some minutes after opening, when the app is at rest.
      backupTimer = Timer.periodic(
        const Duration(minutes: 4),
        (_) => unawaited(autoBackup.tick()),
      );
    }
    cacheTimer = Timer.periodic(const Duration(hours: 6), (_) {
      if (!shutdownRequested) {
        unawaited(mediaCache.cleanup().catchError((Object _) {}));
      }
    });
    controller = PlayerController(
      onListening: remember,
      resolver: downloads,
      coverLoader: coverCache.load,
    );
    controller.addListener(cachePlayback);
    configurePlayback();
    unawaited(mediaCache.cleanup().catchError((Object _) {}));
    if (widget.nativeIntegration) {
      if (Platform.isWindows) {
        hotkeys = GlobalHotkeys(
          controller,
          widget.settings,
          onShow: () async => windows?.show(),
        )..start();
      }
      windows = WindowsIntegration(
        controller,
        widget.settings,
        save: playbackSaves.flush,
        confirmExit: confirmExit,
        prepareExit: prepareExit,
        resumeAfterExit: resumeAfterExit,
        validation: widget.validation,
        onError: (message) {
          if (mounted) setState(() => storageError = message);
        },
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(windows!.initialize());
      });
    }
    unawaited(load());
    unawaited(widget.store.recoverScrobbles());
    unawaited(widget.store.recoverDownloads());
    var saveTicks = 0;
    saveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      // In the background the position is written every 20 seconds.
      if (BackgroundMode.instance.active && ++saveTicks % 4 != 0) return;
      if (!shutdownRequested) unawaited(save());
    });
  }

  int cacheFiles = 0;

  /// The cache also reports plays and progress; only files matter here.
  void cacheChanged() {
    if (mediaCache.filesRevision == cacheFiles) return;
    cacheFiles = mediaCache.filesRevision;
    scheduleAvailability();
  }

  Timer? availabilityTimer;
  void scheduleAvailability() {
    availabilityTimer?.cancel();
    availabilityTimer = Timer(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      if (downloads.running || mediaCache.current != null) {
        scheduleAvailability();
        return;
      }
      // The open page updates itself; the next one checks when it opens.
      catalogMemory.availabilityDirty = true;
    });
  }

  /// With the window hidden, releases what only serves the screen. It is read
  /// again from the database when the window comes back.
  Future<void> trimMemory() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    coverCache.clear();
    ArtistPhotos.instance.clearMemory();
    widget.store.remembered.clear();
    if (shutdownRequested || importingBackup) return;
    await widget.store.database.rawQuery('PRAGMA shrink_memory');
    await releaseNativeMemory();
  }

  void markCatalogDirty() {
    catalogMemory.dirty = true;
    cachedLibraryPage = null;
  }

  OutputEqualizer? outputEqualizer;

  void configurePlayback() {
    if (shutdownRequested) return;
    unawaited(coverAccent.update(controller.current));
    final fadeSetting = widget.settings.crossfadeSetting;
    controller.configureFade(
      mode: fadeSetting == 'auto'
          ? 'auto'
          : widget.settings.visualChoice('crossfade_mode', 'fixed'),
      seconds: fadeSetting == 'off'
          ? 0
          : fadeSetting == 'auto'
          ? 6
          : widget.settings.crossfadeDuration,
    );
    cachedLibraryPage = null;
    final configuration = [
      widget.settings.visualBool('offline_only', fallback: false),
      widget.settings.visualBool('cache_enabled', fallback: true),
      widget.settings.visualNumber('cache_gb', 10),
      widget.settings.visualNumber('prefetch_count', 5),
      widget.settings.visualBool('smart_play', fallback: false),
      widget.settings.visualNumber('continuous_count', 5),
      widget.settings.intelligentQueueMode,
      widget.settings.smartFlowEnabled,
      widget.settings.smartFlowMode,
      widget.settings.visualBool('audio_stability', fallback: false),
    ].join('|');
    if (configuration == playbackConfiguration) return;
    playbackConfiguration = configuration;
    PlayerController.stabilityProfile = widget.settings.visualBool(
      'audio_stability',
      fallback: false,
    );
    final offline = widget.settings.visualBool('offline_only', fallback: false);
    downloads.offlineOnly = offline;
    mediaCache.configure(
      enabled:
          widget.settings.visualBool('cache_enabled', fallback: true) &&
          !widget.validation,
      offlineOnly: offline,
      maxBytes:
          (widget.settings.visualNumber('cache_gb', 10) * 1000 * 1000 * 1000)
              .round(),
      prefetchCount: widget.settings.visualNumber('prefetch_count', 5).round(),
    );
    controller.continuous = widget.settings.intelligentQueueEnabled
        ? (current, recent) async {
            final automatic = controller.automaticIndices;
            final mode = widget.settings.intelligentQueueMode;
            final available = await availableOffline(onlyUnavailable: !offline);
            final similar = mode == 'era'
                ? await queueSimilarArtists(
                    recent,
                    offline,
                    automatic: automatic,
                  )
                : <String, Set<String>>{};
            return compute(
              prepareIntelligentQueue,
              IntelligentQueueWork(
                List.of(tracks),
                recent,
                automatic: automatic,
                similar: similar.values.expand((v) => v).toSet(),
                mode: mode,
                offlineOnly: offline,
                offline: available,
                count: widget.settings
                    .visualNumber('continuous_count', 5)
                    .round()
                    .clamp(1, 100),
              ),
            );
          }
        : null;
    final flowSignature =
        '$offline:${widget.settings.smartFlowEnabled}:${widget.settings.smartFlowMode}';
    if (flowSignature != flowConfiguration) {
      flowConfiguration = flowSignature;
      controller.configureSmartFlow(
        widget.settings.smartFlowEnabled
            ? (queue, anchors) async {
                final mode = widget.settings.smartFlowMode;
                PlaybackDiagnostics.shared.record('smart_flow_prepare');
                final available = await availableOffline(
                  onlyUnavailable: !offline,
                );
                final similar = {'artist', 'era'}.contains(mode)
                    ? await queueSimilarArtists([
                        for (final i in anchors) queue[i],
                      ], offline)
                    : <String, Set<String>>{};
                return compute(
                  prepareSmartFlow,
                  SmartFlowWork(
                    List.of(tracks),
                    queue,
                    anchors,
                    mode: mode,
                    similar: similar,
                    offline: available,
                    offlineOnly: offline,
                  ),
                );
              }
            : null,
      );
    }
    prefetch.reset();
    cachePlayback();
  }

  Future<Map<String, Set<String>>> queueSimilarArtists(
    List<Track> queue,
    bool offline, {
    Set<int> automatic = const {},
  }) async {
    final context = QueueContext(queue, automatic: automatic)..analyze();
    final artists = context.artists.keys.toList()
      ..sort((a, b) => context.artists[b]!.compareTo(context.artists[a]!));
    final names = {
      for (final t in queue)
        for (final a in t.artistNames) artistNameKey(a): a,
    };
    final result = <String, Set<String>>{};
    // Bound optional network work and use cached data if it is too slow.
    await Future.wait(
      artists.take(4).map((key) async {
        try {
          result[key] =
              (await artistSimilarity
                      .names(names[key]!, offline: offline)
                      .timeout(const Duration(seconds: 3)))
                  .toSet();
        } catch (_) {
          try {
            result[key] = (await artistSimilarity.names(
              names[key]!,
              offline: true,
            )).toSet();
          } catch (_) {
            result[key] = {};
          }
        }
      }),
    );
    return result;
  }

  /// [onlyUnavailable] skips the disk check of local files already known to be
  /// present, which matters only for offline-only playback.
  Future<Set<String>> availableOffline({bool onlyUnavailable = false}) async {
    final candidates = <Map<String, Object?>>[
      for (final t in tracks)
        if (t.localPath != null && (!onlyUnavailable || !t.available))
          {'id': t.id, 'path': t.localPath},
    ];
    for (final row in await widget.store.downloadTasks(includeCovers: false)) {
      if (row['status'] == 'complete' && row['download_path'] is String) {
        candidates.add({
          'id': row['id'],
          'path': row['download_path'],
          'bytes': row['received'],
        });
      }
    }
    for (final row in await mediaCache.rows(validOnly: true)) {
      candidates.add({
        'id': row['track_id'],
        'path': row['path'],
        'bytes': row['bytes'],
      });
    }
    return compute(validOfflineFiles, candidates);
  }

  void cachePlayback() {
    final track = controller.current;
    unawaited(coverAccent.update(track));
    libraryLyrics.prefetch([
      if (track != null) track,
      if (track != null) ...controller.upcoming(2),
    ]);
    prefetch.update(
      current: track,
      upcoming: track == null
          ? const []
          : controller.upcoming(mediaCache.prefetchCount),
      playing: controller.playing,
      buffering: controller.buffering,
      opening: controller.opening,
      streaming: controller.streaming,
    );
  }

  void openCollection(
    Track track,
    bool album, {
    bool preferAlbumArtist = false,
  }) {
    final name = album
        ? track.album
        : preferAlbumArtist
        ? navigationArtistName(track)
        : track.artistNames.first;
    if (name.isEmpty) return;
    widget.onNavigate(album ? AppSection.albums : AppSection.artists);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = catalogKey.currentState;
      state?.openTrackCollection(
        track,
        album,
        preferAlbumArtist: preferAlbumArtist,
      );
    });
  }

  Future<void> load({bool registerSources = true}) async {
    try {
      coverCache.clear();
      catalogRevision++;
      if (registerSources) {
        for (final source in providers.microsoftSources) {
          await source.registerMicrosoftFolder();
        }
      }
      final values = await widget.store.loadTracks(includeCovers: false);
      final favoriteIds = await widget.store.favoriteIds();
      final playback = await widget.store.loadPlayback(includeCovers: false);
      // The stored queue may have changed: write it in full on the next save.
      savedLayout = null;
      if (!mounted) return;
      setState(() {
        favorites = favoriteIds;
        tracks
          ..clear()
          ..addAll(values);
      });
      controller.shuffle = playback.shuffle;
      controller.repeat = PlaybackRepeat.values.firstWhere(
        (mode) => mode.name == playback.repeat,
        orElse: () => PlaybackRepeat.off,
      );
      await controller.setVolume(playback.volume);
      try {
        await applyConfiguredEqualizer(controller, widget.settings);
      } catch (_) {
        if (mounted) {
          setState(
            () => storageError = 'Não foi possível restaurar o equalizador.',
          );
        }
      }
      if (widget.nativeIntegration && outputEqualizer == null) {
        outputEqualizer = OutputEqualizer(controller, widget.settings)..start();
      }
      await controller.restore(
        playback.queue,
        playback.index,
        playback.position,
        title: playback.title,
      );
      try {
        final saved = widget.settings.preferences.getString(
          'playback.shuffle_restore',
        );
        if (saved != null) {
          controller.restoreShuffleSnapshot(
            jsonDecode(saved) as Map<String, dynamic>,
          );
        }
        final automation = widget.settings.preferences.getString(
          'playback.automation',
        );
        if (automation != null) {
          controller.restoreAutomationSnapshot(
            jsonDecode(automation) as Map<String, dynamic>,
          );
        }
      } catch (_) {
        // Older or mismatched snapshots leave the restored visible order intact.
      }
      if (widget.smokeAudio != null) {
        final fixture = await compute(readLocalTracks, [widget.smokeAudio!]);
        await widget.store.addTracks(fixture);
        if (values.isEmpty) tracks.addAll(fixture);
        await controller.playQueue(fixture, 0);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => storageError = 'Não foi possível restaurar a biblioteca.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
      if (mounted) providers.profileIndex.schedule();
    }
  }

  Future<void> save() async {
    if (shutdownRequested || importingBackup) return;
    try {
      await playbackSaves.save();
    } catch (_) {
      // The error is shown by _writePlayback. Exit uses flush to observe failure.
    }
  }

  Future<void> _writePlayback() async {
    if (importingBackup) return;
    if (loading || controller.opening) {
      if (shutdownRequested) throw StateError('Playback is still opening');
      return;
    }
    final shuffle = controller.shuffle;
    final index = controller.queueIndex;
    final position = controller.position;
    // The periodic save writes the whole queue only when its layout changed.
    final layout = controller.queueLayout;
    final layoutChanged =
        shutdownRequested || !listEquals(layout, savedLayout);
    final signature =
        '$index:${position.inMilliseconds}:$shuffle:${controller.repeat.name}:${controller.volume}:${controller.queueTitle}';
    if (!layoutChanged && signature == lastSaved) return;
    saving = true;
    try {
      if (!layoutChanged) {
        await widget.store.savePlaybackPosition(
          index,
          position,
          shuffle: shuffle,
          repeat: controller.repeat.name,
          volume: controller.volume,
          title: controller.queueTitle,
        );
        lastSaved = signature;
        return;
      }
      final clock = Stopwatch()..start();
      final queue = List<Track>.of(controller.queue);
      final originalOrder = controller.originalQueueOrder;
      final automation = jsonEncode(controller.automationSnapshot);
      await widget.store.savePlayback(
        queue,
        index,
        position,
        shuffle: shuffle,
        repeat: controller.repeat.name,
        volume: controller.volume,
        title: controller.queueTitle,
      );
      if (shuffle) {
        final snapshot = jsonEncode({
          'queue': queue.map((t) => t.id).toList(),
          'order': originalOrder,
        });
        if (widget.settings.preferences.getString('playback.shuffle_restore') !=
            snapshot) {
          await widget.settings.preferences.setString(
            'playback.shuffle_restore',
            snapshot,
          );
        }
      } else if (widget.settings.preferences.containsKey(
        'playback.shuffle_restore',
      )) {
        await widget.settings.preferences.remove('playback.shuffle_restore');
      }
      if (widget.settings.preferences.getString('playback.automation') !=
          automation) {
        await widget.settings.preferences.setString(
          'playback.automation',
          automation,
        );
      }
      lastSaved = signature;
      savedLayout = layout;
      PlaybackDiagnostics.shared.record('queue_save', elapsed: clock.elapsed);
    } catch (_) {
      savedLayout = null;
      if (mounted) {
        setState(() => storageError = 'Não foi possível salvar a fila.');
      }
      rethrow;
    } finally {
      saving = false;
    }
  }

  List<String> get backgroundTasks => [
    if (loading) 'Carregando biblioteca',
    if (localSync.running) 'Sincronização local',
    if (providers.anyMicrosoftBusy ||
        providers.anyMicrosoftLoginPending ||
        providers.additional.busy.isNotEmpty)
      'Sincronização ou conexão de fontes',
    if (downloads.running || downloads.maintaining) 'Downloads',
    if (mediaCache.pending.isNotEmpty) 'Pré-carregamento de áudio',
    if (providers.profileIndex.running || providers.flushingScrobbles)
      'Last.fm',
    if (widget.store.artwork.running) 'Otimização de capas',
    if (widget.settings.saving) 'Salvando configurações',
  ];

  Future<bool> confirmExit(bool unsaved) async {
    final tasks = backgroundTasks;
    if (!unsaved && tasks.isEmpty) return true;
    await windows?.show().timeout(const Duration(seconds: 3));
    await leaveMiniPlayer?.call();
    if (!mounted) return false;
    return showExitConfirmation(context, tasks: tasks, unsaved: unsaved);
  }

  Future<void> prepareExit() async {
    shutdownRequested = true;
    outputEqualizer?.suspended = true;
    localSync.cancel();
    downloads.suspended = true;
    if (downloads.current != null) downloads.cancelled.add(downloads.current!);
    mediaCache.suspendForExit();
    providers.suspended = true;
    providers.profileIndex.suspended = true;
    for (final source in providers.microsoftSources) {
      source.cancelMicrosoftSync();
      source.cancelMicrosoftLogin();
    }
    for (final id in providers.additional.busy.toList()) {
      providers.additional.cancel(id);
    }
    widget.store.artwork.cancel();
  }

  void resumeAfterExit() {
    shutdownRequested = false;
    outputEqualizer?.suspended = false;
    outputEqualizer?.refresh();
    downloads.suspended = false;
    providers.suspended = false;
    providers.profileIndex.suspended = false;
    providers.profileIndex.schedule();
    playbackConfiguration = '';
    configurePlayback();
  }

  /// Something is reading or writing the library: a backup waits.
  bool get dataBusy =>
      loading ||
      controller.opening ||
      providers.busy ||
      downloads.running ||
      playlistFolder.running ||
      widget.store.artwork.running ||
      widget.settings.saving;

  Future<void> exportBackup() async {
    if (dataBusy) throw StateError('Operação em andamento');
    await save();
    if (!mounted) return;
    final options = await showBackupOptions(context);
    if (options == null) return;
    final location = await getSaveLocation(
      suggestedName:
          'Music Time ${DateTime.now().toIso8601String().substring(0, 10)}.mtbackup',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'Backup Music Time', extensions: ['mtbackup']),
      ],
    );
    if (location == null || !mounted) return;
    final version = await appVersion();
    final images = options.sections.contains('artwork')
        ? await artistImagesFor(await ArtistPhotos.instance.directory())
        : const <String, String>{};
    if (!mounted) return;
    await runBackupProgress(
      context,
      (progress) => BackupFile.write(
        File(location.path),
        widget.store,
        widget.settings.preferences,
        providers.vault,
        options.sections,
        password: options.password,
        onProgress: progress,
        app: version,
        artistImages: images,
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: UiText(
            'Backup exportado. Guarde o arquivo e a senha em um local seguro.',
          ),
        ),
      );
    }
  }

  Future<void> restoreBackup() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Backup Music Time',
          extensions: ['json', 'mtbackup'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    await restoreFrom(File(file.path));
  }

  Future<void> restoreFrom(File input) async {
    String? password;
    if (await BackupFile.encrypted(input)) {
      if (!mounted) return;
      final options = await showBackupOptions(context, passwordOnly: true);
      if (options == null) return;
      password = options.password;
    }
    if (!mounted) return;
    final archive = await runBackupProgress(
      context,
      (progress) =>
          BackupFile.read(input, password: password, onProgress: progress),
    );
    if (!mounted) return;
    final options = await showBackupOptions(
      context,
      available: (archive['sections'] as List).cast<String>().toSet(),
      summary: BackupSummary.of(archive),
    );
    if (options == null) return;
    if (dataBusy || autoBackup.running) {
      throw StateError('Aguarde as operações em andamento.');
    }
    await save();
    final report = RestoreReport();
    var saved = false;
    importingBackup = true;
    try {
      if (options.sections.contains('queue')) {
        await controller.player.pause();
      }
      if (!mounted) return;
      await runBackupProgress(context, (progress) async {
        // How everything is now, to go back if this was not the right one.
        progress('Guardando como está agora…');
        saved = await autoBackup.make(safety: true) != null;
        if (!saved) {
          throw const FormatException(
            'Não foi possível guardar uma cópia de como está agora, então nada foi restaurado. Confira o espaço no disco.',
          );
        }
        progress('Restaurando catálogo e capas…');
        await BackupArchive.restore(
          widget.store,
          widget.settings.preferences,
          providers.vault,
          archive,
          options.sections,
          report: report,
          onArtistImage: (name, bytes) async {
            final root = await ArtistPhotos.instance.directory();
            final target = File('${root.path}/artist-custom/$name');
            await target.parent.create(recursive: true);
            await target.writeAsBytes(bytes, flush: true);
          },
        );
      });
      ArtistPhotos.instance.clearMemory();
      widget.settings.refreshFromPreferences();
      favorites = await widget.store.favoriteIds();
      await reloadCatalog();
      if (options.sections.contains('queue')) {
        await load(registerSources: false);
      }
    } finally {
      importingBackup = false;
    }
    await save();
    if (mounted) {
      await showRestoreReport(
        context,
        report,
        saved: saved,
        restart: options.sections.contains('providers'),
      );
    }
  }

  Future<void> restartForMaintenance({String? backup}) async {
    if (windows == null ||
        loading ||
        controller.opening ||
        providers.busy ||
        downloads.running ||
        widget.store.artwork.running ||
        widget.settings.saving) {
      throw StateError('Aguarde as operações em andamento.');
    }
    final root = Directory(path.dirname(widget.store.database.path));
    // The copies stay in the folder of the app after everything is erased.
    if (await autoBackup.make(safety: true) == null) {
      throw FormatException(
        autoBackup.error ?? 'Aguarde as operações em andamento.',
      );
    }
    await AppData.stage(root, backup: backup);
    try {
      await Process.start(Platform.resolvedExecutable, [
        '--restart-after=$pid',
        if (widget.validation) '--validation-profile',
      ], mode: ProcessStartMode.detached);
    } catch (_) {
      await AppData.requestFile(root).delete();
      rethrow;
    }
    await windows!.exit();
  }

  Future<void> addFiles() async {
    try {
      final files = await openFiles(
        acceptedTypeGroups: [
          XTypeGroup(
            label: ui(context, 'Áudio'),
            extensions: ['mp3', 'flac', 'm4a', 'ogg', 'wav', 'opus'],
          ),
        ],
      );
      if (!mounted || files.isEmpty) return;
      final additions = await compute(
        readLocalTracks,
        files.map((file) => file.path).toList(),
      );
      await widget.store.addTracks(additions);
      await widget.store.registerLocalSource(
        "files:${DateTime.now().microsecondsSinceEpoch}",
        "Arquivos selecionados",
        additions.map((t) => t.id).toList(),
      );
      coverCache.clear();
      catalogRevision++;
      final values = await widget.store.loadTracks(includeCovers: false);
      final favoriteIds = await widget.store.favoriteIds();
      if (!mounted) return;
      setState(() {
        favorites = favoriteIds;
        tracks
          ..clear()
          ..addAll(values);
        storageError = null;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: UiText('Não foi possível adicionar arquivos.'),
          ),
        );
      }
    }
  }

  Future<void> addFolder() async {
    final folder = await getDirectoryPath();
    if (folder == null || !mounted) return;
    await syncLocalSource(folder);
  }

  Future<void> syncLocalSource(String folder) async {
    if (loading || localSync.running || providers.busy || downloads.running) {
      return;
    }
    setState(() => loading = true);
    // Choosing the folder again brings back a source removed earlier.
    widget.store.removedLocalSources.remove(folder);
    try {
      await localSync.sync(folder);
      coverCache.clear();
      catalogRevision++;
      final values = await widget.store.loadTracks(includeCovers: false);
      if (mounted) {
        setState(() {
          tracks
            ..clear()
            ..addAll(values);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => storageError = localSync.error);
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void remember(ListeningSession session) {
    providers.observe(session);
    if (!countsForHistory(session)) return;
    final id = '${session.track.id}|${session.startedAt.toIso8601String()}';
    if (!historyClaims.add(id)) return;
    unawaited(
      widget.store
          .recordHistory(session.track.id, session.startedAt, session.listened)
          .then((_) {
            if (mounted) {
              setState(() {
                catalogRevision++;
                historyRevision++;
              });
            }
          })
          .catchError((Object error) {
            historyClaims.remove(id);
            if (mounted) {
              setState(
                () => storageError = 'Não foi possível registrar histórico.',
              );
            }
          }),
    );
  }

  Widget trackActions(Track track, {int? queueIndex}) {
    final queueKey = queueIndex == null
        ? null
        : controller.queueKeys[queueIndex];
    return PopupMenuButton<String>(
      tooltip: ui(context, 'Ações da faixa'),
      onSelected: (action) {
        final index = queueKey == null
            ? -1
            : controller.queueKeys.indexOf(queueKey);
        if (queueKey != null && index < 0) return;
        performTrackAction(track, action, queueIndex: index < 0 ? null : index);
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'artist', child: UiText('Ir para artista')),
        if (track.album.isNotEmpty)
          const PopupMenuItem(value: 'album', child: UiText('Ir para álbum')),
        const PopupMenuItem(value: 'play', child: UiText('Reproduzir agora')),
        const PopupMenuItem(
          value: 'mix',
          child: UiText('Iniciar mix a partir deste item'),
        ),
        const PopupMenuItem(
          value: 'radio',
          child: UiText('Iniciar rádio a partir deste item'),
        ),
        const PopupMenuItem(value: 'next', child: UiText('Tocar a seguir')),
        const PopupMenuItem(value: 'queue', child: UiText('Adicionar à fila')),
        PopupMenuItem(
          value: 'favorite',
          child: Text(
            favorites.contains(track.id) ? 'Remover favorito' : 'Favoritar',
          ),
        ),
        const PopupMenuItem(
          value: 'playlist',
          child: UiText('Adicionar à playlist'),
        ),
        const PopupMenuItem(
          value: 'offline',
          child: UiText('Disponibilizar offline'),
        ),
        const PopupMenuItem(
          value: 'details',
          child: UiText('Detalhes da faixa'),
        ),
        if (queueIndex != null)
          const PopupMenuItem(
            value: 'remove',
            child: UiText('Remover da fila'),
          ),
        PopupMenuItem(
          value: track.libraryHidden ? 'unhide' : 'hide',
          child: UiText(
            track.libraryHidden
                ? 'Reexibir na biblioteca'
                : 'Ocultar da biblioteca',
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'edit',
          child: UiText('Editar informações'),
        ),
      ],
    );
  }

  Future<void> performTrackAction(
    Track track,
    String action, {
    int? queueIndex,
  }) async {
    try {
      switch (action) {
        case 'mix':
          await startItemMix([track]);
        case 'radio':
          await startItemMix([track], radio: true);
        case 'hide':
        case 'unhide':
          await widget.store.setLibraryHidden([track.id], action == 'hide');
          await reloadCatalog();
        case 'edit':
          if (await editCatalogMetadata(context, widget.store, track)) {
            await reloadCatalog();
          }
        case 'artist':
          openCollection(track, false);
        case 'album':
          openCollection(track, true);
        case 'play':
          if (queueIndex != null) {
            await play(
              List.of(controller.queue),
              queueIndex,
              title: controller.queueTitle,
            );
          } else {
            await play([track], 0);
          }
        case 'next':
          await controller.enqueue(track, asNext: true);
          await save();
        case 'queue':
          await controller.enqueue(track);
          await save();
        case 'favorite':
          await favorite(track);
        case 'offline':
          await downloads.select('track:${track.id}', [track]);
        case 'details':
          showTrackDetails(track);
        case 'remove':
          if (queueIndex != null && !controller.opening) {
            await controller.removeQueueEntry(queueIndex);
            await save();
          }
        case 'playlist':
          final lists = await widget.store.playlists();
          if (!mounted) return;
          final id = await showDialog<int>(
            context: context,
            builder: (context) => SimpleDialog(
              insetPadding: const EdgeInsets.all(24),
              titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              title: const UiText('Adicionar à playlist'),
              children: [
                if (lists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: UiText('Crie uma playlist na página Playlists.'),
                  ),
                for (final list in lists)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, list['id'] as int),
                    child: Text(list['name'] as String),
                  ),
              ],
            ),
          );
          if (id != null) await widget.store.appendToPlaylist(id, track.id);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: UiText('Não foi possível concluir a ação.')),
        );
      }
    }
  }

  void showCurrentActions() {
    final track = controller.current;
    if (track == null) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in {
                'play': 'Reproduzir agora',
                'mix': 'Iniciar mix a partir deste item',
                'radio': 'Iniciar rádio a partir deste item',
                'next': 'Tocar a seguir',
                'queue': 'Adicionar à fila',
                'favorite': favorites.contains(track.id)
                    ? 'Remover favorito'
                    : 'Favoritar',
                'playlist': 'Adicionar à playlist',
                'offline': 'Disponibilizar offline',
                'details': 'Detalhes da faixa',
                (track.libraryHidden ? 'unhide' : 'hide'): track.libraryHidden
                    ? 'Reexibir na biblioteca'
                    : 'Ocultar da biblioteca',
                'edit': 'Editar informações',
              }.entries)
                ListTile(
                  title: UiText(entry.value),
                  onTap: () {
                    Navigator.pop(context);
                    performTrackAction(track, entry.key);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> showTrackDetails(Track track) async {
    if (track.cover == null && track.hasArtwork) {
      track = track.withCover(await coverCache.load(track.id));
    }
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: Text(track.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (track.cover != null)
                Image(
                  image: ArtworkImage(track.cover!, edge: 512),
                  height: 160,
                  errorBuilder: (_, __, ___) =>
                      const MtIcon(Icons.album, size: 80),
                ),
              Text('${ui(context, 'Artista')}: ${track.artist}'),
              Text(
                '${ui(context, 'Álbum')}: ${track.album.isEmpty ? ui(context, 'Sem álbum') : track.album}',
              ),
              Text(
                '${ui(context, 'Ano')}: ${track.year ?? ui(context, 'Não informado')} • ${ui(context, 'Gênero')}: ${track.genre.isEmpty ? ui(context, 'Não informado') : track.genre}',
              ),
              Text(
                '${ui(context, 'Origem')}: ${track.localPath == null ? track.provider : ui(context, 'Arquivo local')}',
              ),
              Text('${ui(context, 'Duração')}: ${time(track.duration)}'),
              const SizedBox(height: 12),
              UiText('Caminho do arquivo na fonte'),
              SelectableText(
                track.sourceFilePath.isEmpty
                    ? ui(context, 'Não informado')
                    : track.sourceFilePath,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              controller.enqueue(track, asNext: true).then((_) => save());
            },
            child: const UiText('Tocar a seguir'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              controller.enqueue(track).then((_) => save());
            },
            child: const UiText('Adicionar à fila'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              downloads.select('track:${track.id}', [track]);
            },
            child: const UiText('Disponibilizar offline'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Fechar'),
          ),
        ],
      ),
    );
  }

  void showGroup(
    String title,
    List<Track> values, {
    required String selection,
  }) {
    final ordered = List<Track>.of(values)..sort(compareAlbumTracks);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 360,
          child: ListView.builder(
            itemCount: ordered.length,
            itemBuilder: (context, index) => ListTile(
              title: Text(ordered[index].title),
              subtitle: Text(ordered[index].artist),
              trailing: trackActions(ordered[index]),
              onTap: () {
                Navigator.pop(context);
                play(ordered, index);
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              downloads.select(selection, ordered);
            },
            child: const UiText('Disponibilizar offline'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> favorite(Track track) async {
    try {
      final adding = !favorites.contains(track.id);
      await widget.store.setFavorite(track.id, adding);
      if (adding) unawaited(providers.exportFavorites([track]));
      final ids = await widget.store.favoriteIds();
      if (mounted) setState(() => favorites = ids);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: UiText('Não foi possível salvar favorito.')),
        );
      }
    }
  }

  Future<void> playNamed(List<Track> values, int index, String title) =>
      play(values, index, title: title);

  Future<void> play(List<Track> values, int index, {String? title}) async {
    final queue = List<Track>.of(values);
    if (index >= 0 &&
        index < queue.length &&
        queue[index].cover == null &&
        queue[index].hasArtwork) {
      queue[index] = queue[index].withCover(
        await coverCache.load(queue[index].id),
      );
    }
    await controller.playQueue(queue, index, title: title);
    await save();
  }

  void openLyrics() {
    setState(() => lyricsOpen = true);
    widget.settings.updateVisual('show_queue', false);
    final box =
        queueScaffoldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.size.width < 900) {
      queueScaffoldKey.currentState?.openEndDrawer();
    }
  }

  void showQueue() {
    setState(() => lyricsOpen = false);
    final box =
        queueScaffoldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.size.width >= 900) {
      widget.settings.updateVisual(
        'show_queue',
        !widget.settings.visualBool('show_queue'),
      );
    } else {
      queueScaffoldKey.currentState?.openEndDrawer();
    }
  }

  Widget sidePanel({bool drawer = false}) => lyricsPanel
      ? Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            12,
            8 +
                (widget.settings.visualBool(
                      'classic_navigation',
                      fallback: false,
                    )
                    ? 0
                    : dockClearance),
          ),
          child: Material(
          key: const ValueKey('lyrics.side-panel'),
          color: Theme.of(context).cardColor,
          elevation: 8,
          shadowColor: const Color(0x2916140f),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        controller.current?.title ?? ui(context, 'Letras'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: ui(context, 'Fechar'),
                      icon: const MtIcon(Icons.close),
                      onPressed: () {
                        setState(() => lyricsOpen = false);
                        if (drawer) {
                          queueScaffoldKey.currentState?.closeEndDrawer();
                        }
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LyricsView(
                  controller: controller,
                  settings: widget.settings,
                  loader: libraryLyrics.load,
                ),
              ),
            ],
          ),
        ),
        )
      : queueSidebar(drawer: drawer);

  Widget queueSidebar({bool drawer = false, VoidCallback? close}) => QueuePanel(
    controller: controller,
    onClose:
        close ??
        () {
          if (drawer) {
            queueScaffoldKey.currentState?.closeEndDrawer();
          } else {
            widget.settings.updateVisual('show_queue', false);
          }
        },
    onSave: save,
    onSavePlaylist: () async {
      final saved = await saveSelection(List<Track>.of(controller.queue));
      if (saved && mounted) await reloadCatalog();
    },
    onPlay: (index) =>
        play(List.of(controller.queue), index, title: controller.queueTitle),
    trackActions: (track, index) => trackActions(track, queueIndex: index),
  );

  /// Restores the window and closes the mini player, when it is open.
  Future<void> Function()? leaveMiniPlayer;

  Future<void> openMiniPlayer() async {
    if (leaveMiniPlayer != null) return;
    final navigator = Navigator.of(context);
    Future<void> Function()? restore;
    Future<void> restoreWindow() async {
      final action = restore;
      restore = null;
      try {
        await action?.call();
      } catch (_) {
        // The window can still be resized by hand.
      }
    }

    late final PageRoute<void> route;
    Future<void> leave() async {
      await restoreWindow();
      if (route.isActive) {
        navigator.popUntil((other) => other == route);
        navigator.pop();
      }
    }

    // Opaque from the first frame, so the screen below is never laid out at
    // the small size.
    route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => PlaybackShortcuts(
        controller: controller,
        child: MiniPlayer(
          controller: controller,
          onExit: leave,
          onDrag: windowManager.startDragging,
        ),
      ),
    );
    leaveMiniPlayer = leave;
    try {
      final closed = navigator.push(route);
      await WidgetsBinding.instance.endOfFrame;
      try {
        restore = await enterMiniWindow();
      } catch (_) {
        await leave();
      }
      await closed;
    } finally {
      await restoreWindow();
      leaveMiniPlayer = null;
    }
  }

  Future<void> openFullscreen() async {
    final wasFullscreen =
        widget.nativeIntegration && await windowManager.isFullScreen();
    if (!mounted) return;
    try {
      if (widget.nativeIntegration && !wasFullscreen) {
        await windowManager.setFullScreen(true);
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        useSafeArea: false,
        barrierDismissible: false,
        builder: (routeContext) => PlaybackShortcuts(
          controller: controller,
          child: FullscreenNowPlaying(
            controller: controller,
            settings: widget.settings,
            controls: (refresh) => reviewPlayerBar(onFavoriteChanged: refresh),
            loadLyrics: libraryLyrics.load,
            onExit: () => Navigator.pop(routeContext),
            onQueue: () => showDialog<void>(
              context: routeContext,
              builder: (queueContext) => Dialog(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: 380,
                  child: queueSidebar(close: () => Navigator.pop(queueContext)),
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      if (widget.nativeIntegration && !wasFullscreen) {
        await windowManager.setFullScreen(false);
      }
    }
  }

  @override
  void dispose() {
    BackgroundMode.instance.removeTrim(trimMemory);
    playlistFolder.dispose();
    backupTimer?.cancel();
    autoBackup.dispose();
    widget.store.beforeSourceRemoval = null;
    availabilityTimer?.cancel();
    saveTimer?.cancel();
    if (!shutdownRequested) unawaited(save());
    cacheTimer?.cancel();
    autoSyncTimer?.cancel();
    widget.settings.removeListener(configurePlayback);
    controller.removeListener(cachePlayback);
    libraryLyrics.dispose();
    downloads.removeListener(scheduleAvailability);
    mediaCache.removeListener(cacheChanged);
    prefetch.dispose();
    mediaCache.dispose();
    hotkeys?.dispose();
    windows?.dispose();
    outputEqualizer?.dispose();
    controller.dispose();
    downloads.dispose();
    providers.dispose();
    localSync.dispose();
    super.dispose();
  }

  String time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  Future<void> reloadCatalog() async {
    coverCache.clear();
    catalogRevision++;
    final values = await widget.store.loadTracks(includeCovers: false);
    if (mounted) {
      setState(() {
        tracks
          ..clear()
          ..addAll(values);
      });
      await controller.refreshMetadata(values);
    }
  }

  /// Runs a change of track identities with playback paused and saves held,
  /// then reloads the catalog, favorites and the stored queue.
  Future<void> relinkConverted(Future<void> Function() change) async {
    if (controller.playing ||
        controller.opening ||
        providers.busy ||
        downloads.running ||
        importingBackup) {
      throw StateError('Aguarde as operações em andamento.');
    }
    await playbackSaves.flush();
    importingBackup = true;
    try {
      await change();
      favorites = await widget.store.favoriteIds();
      await reloadCatalog();
      await load(registerSources: false);
      // The files point to the converted songs too.
      playlistFolder.schedule();
    } finally {
      importingBackup = false;
    }
  }

  List<Track> get visibleTracks => tracks
      .where(
        (track) =>
            !track.libraryHidden &&
            (!(favoritesOnly || widget.section == AppSection.favorites) ||
                favorites.contains(track.id)) &&
            '${track.title} ${track.artist} ${track.album}'
                .toLowerCase()
                .contains(query.toLowerCase()),
      )
      .toList();

  bool get globalSearch => {
    AppSection.library,
    AppSection.home,
    AppSection.nowPlaying,
    AppSection.history,
    AppSection.insights,
  }.contains(widget.section);
  bool searchOpen = false;
  Widget searchField() => CatalogSearchField(
    value: query,
    onChanged: (value) => setState(() => query = value),
    onFocus: () {
      if (globalSearch && !searchOpen) setState(() => searchOpen = true);
    },
  );

  final sectionQueries = <AppSection, String>{};

  List<Track> searchTracks() => downloads.offlineOnly
      ? tracks
            .where(
              (t) => !t.libraryHidden && catalogMemory.offline.contains(t.id),
            )
            .toList()
      : tracks.where((t) => !t.libraryHidden).toList();

  /// The top bar moves the window when dragged on its empty parts. A plain
  /// pan detector (no double tap) so the buttons in it answer at once.
  Widget dragWindow(Widget child) =>
      widget.nativeIntegration || widget.designPreview
      ? GestureDetector(
          key: const ValueKey('window.drag'),
          behavior: HitTestBehavior.translucent,
          onPanStart: (_) => windowManager.startDragging(),
          child: child,
        )
      : child;

  /// Filter button icon with the number of filters in use on this page.
  Widget filterIcon() {
    final count = catalogKey.currentState?.filters.activeCount ?? 0;
    final colors = Theme.of(context).colorScheme;
    return Badge(
      key: const ValueKey('navigation.filters.count'),
      isLabelVisible: count > 0,
      backgroundColor: colors.primary,
      textColor: colors.onPrimary,
      label: Text('$count'),
      child: MtIcon(
        Icons.filter_alt,
        color: count > 0 ? colors.primary : null,
      ),
    );
  }

  Future<void> openSearchDialog() => showDialog<void>(
    context: context,
    barrierColor: const Color(0x4016140f),
    builder: (dialog) => SearchDialog(
      recent: widget.settings.visualList('recent_searches', const []),
      onNavigate: widget.onNavigate,
      onSubmitted: rememberSearch,
      results: (text) => GlobalLibrarySearch(
        tracks: searchTracks(),
        query: text,
        store: widget.store,
        revision: catalogRevision,
        onOpen: (type, group) {
          rememberSearch(text);
          Navigator.pop(dialog);
          openSearchResult(type, group);
        },
        onPlaylist: (id) {
          rememberSearch(text);
          Navigator.pop(dialog);
          setState(() => selectedPlaylist = id);
          widget.onNavigate(AppSection.playlists);
        },
      ),
    ),
  );

  void rememberSearch([String? value]) {
    final text = (value ?? query).trim();
    if (text.isEmpty) return;
    final recent = widget.settings.visualList('recent_searches', const []);
    widget.settings.updateVisual('recent_searches', [
      text,
      ...recent.where((r) => r.toLowerCase() != text.toLowerCase()),
    ].take(5).toList());
  }

  void openSearchResult(String type, CatalogGroup group) {
    rememberSearch();
    setState(() => query = '');
    widget.onNavigate(
      type == 'albums'
          ? AppSection.albums
          : {'artists', 'albumArtists'}.contains(type)
          ? AppSection.artists
          : AppSection.songs,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) catalogKey.currentState?.openGroup(group, type: type);
    });
  }

  @override
  void didUpdateWidget(covariant LibraryScreen old) {
    super.didUpdateWidget(old);
    if (widget.section != AppSection.settings) settingsDestination = null;
    if (old.navigationReset != widget.navigationReset) {
      searchOpen = false;
      settingsDestination = null;
      sectionQueries[old.section] = query;
      query = old.section == widget.section
          ? ''
          : sectionQueries[widget.section] ?? '';
      selectedPlaylist = null;
      cachedLibraryPage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        catalogKey.currentState?.resetRoot(
          widget.section == AppSection.artists
              ? 'albumArtists'
              : widget.section == AppSection.albums
              ? 'albums'
              : widget.section == AppSection.years
              ? 'years'
              : widget.section == AppSection.genres
              ? 'genres'
              : widget.section == AppSection.favorites
              ? 'favorites'
              : 'songs',
        );
      });
    }
  }

  Widget libraryPage({String? category}) {
    final upNext = controller.current == null
        ? const <Track>[]
        : controller.upcoming(8);
    final key =
        '$category|${widget.section}|$catalogRevision|$loading|$query|${identityHashCode(favorites)}|${controller.current?.id}|${controller.current?.title}|${controller.playing}|${upNext.map((t) => t.id).join(',')}';
    if (cachedLibraryPage != null && cachedLibraryPageKey == key) {
      return cachedLibraryPage!;
    }
    cachedLibraryPageKey = key;
    return cachedLibraryPage = CatalogBrowser(
      key: catalogKey,
      memory: catalogMemory,
      tracks: tracks,
      favorites: favorites,
      store: widget.store,
      settings: widget.settings,
      downloads: downloads,
      query: query,
      initialCategory:
          category ??
          (widget.section == AppSection.favorites ? 'favorites' : 'songs'),
      pageTitle: widget.section.label,
      home: widget.section == AppSection.home,
      loading: loading,
      revision: libraryRevision,
      statsRevision: historyRevision,
      onPlay: play,
      onPlayNamed: playNamed,
      onArtistSelection: openArtistSelection,
      onAction: catalogAction,
      trackActions: trackActions,
      onAddSource: () => widget.onNavigate(AppSection.settings),
      onResume: controller.current == null ? null : () => controller.toggle(),
      resumeTitle: controller.current?.title,
      resumeTrack: controller.current,
      resumePlaying: controller.playing,
      upNext: upNext,
      onLyrics: controller.current == null ? null : openLyrics,
      onNowPlaying: () => widget.onNavigate(AppSection.nowPlaying),
      onStats: () => widget.onNavigate(AppSection.insights),
      onPlaylist: (id) {
        selectedPlaylist = id;
        widget.onNavigate(AppSection.playlists);
      },
    );
  }

  bool startingItemMix = false;
  late final artistRankings = InsightArtistTemplates(
    widget.store,
    providers.lastfm,
    community: providers.community,
  );
  Future<ArtistRankedTracks> rankedArtist(
    String artist,
    List<Track> eligible,
    int count,
    bool refresh,
  ) => artistRankings.rankedArtist(
    artist,
    eligible,
    count,
    offline: widget.settings.visualBool('offline_only', fallback: false),
    refresh: refresh,
  );
  late final artistSimilarity = ArtistSimilarity(
    widget.store,
    providers.lastfm,
    community: providers.community,
  );
  /// Favorite artists by [artistNameKey].
  Set<String> get favoriteArtistKeys => {
    for (final id in widget.settings.collectionFavorites)
      if (id.startsWith('artist:')) artistNameKey(id.substring(7)),
  };

  Future<List<String>> similarForDiscover(String artist) =>
      artistSimilarity.names(
        artist,
        offline: widget.settings.visualBool('offline_only', fallback: false),
      );

  /// "Made for you" for Discover: the mixes Home shows today or, when it was
  /// not opened yet, new ones that Home will then show too.
  Future<Map<String, List<Track>>> madeForDiscover({bool fresh = false}) async {
    final now = DateTime.now(), kept = catalogMemory.homeMixes;
    final day = '${now.year}-${now.month}-${now.day}';
    if (fresh) {
      kept.clear();
      catalogMemory.home.clear();
    }
    var mixes = kept.entries
        .where((e) => e.key.contains(day) && e.value.mixes.isNotEmpty)
        .firstOrNull
        ?.value
        .mixes;
    if (mixes == null) {
      final settings = widget.settings;
      final offline = await availableOffline();
      final only = settings.visualBool('offline_only', fallback: false);
      final values = [
        for (final track in tracks)
          if (!track.libraryHidden && (!only || offline.contains(track.id)))
            track,
      ];
      final HomeWork work = (
        index: CatalogIndex(
          tracks: values,
          favorites: favorites,
          offline: offline,
          stats: await widget.store.listeningStats(),
          sources: const {},
          mergeArtists: settings.visualBool('merge_artists', fallback: true),
          mergeAlbums: settings.visualBool('merge_albums', fallback: true),
        ),
        tracks: values,
        quick: 'all',
        limit: settings.visualNumber('home_mix_size', 20).round(),
        lastfm: topMixes != null,
      );
      final data = await compute(prepareSelectedHome, (work, {'mixes'}));
      final own = {for (final track in values) track.id: track};
      // The app's own tracks: the copies of the other isolate are let go.
      mixes = {
        for (final entry in data.mixes.entries)
          entry.key: [for (final track in entry.value) ?own[track.id]],
      };
      kept[discoverMixesKey(now)] = (
        lists: const {},
        mixes: mixes,
        explore: const [],
        albums: const [],
        collections: const {},
      );
    }
    return orderedHomeMixes(mixes, widget.settings);
  }

  Future<List<Track>> Function(String)? get topMixes =>
      ownTopMixes(downloads.remote, widget.store, tracks);

  Future<void> openArtistSelection(
    String artist,
    bool radio,
    List<Track> candidates,
    String action,
  ) async {
    final offline = await availableOffline();
    final only = widget.settings.visualBool('offline_only', fallback: false);
    final eligible = eligibleArtistTracks(
      List<Track>.of(tracks),
      offline,
      offlineOnly: only,
    );
    if (!mounted) return;
    await showArtistSelection(
      context,
      artist: artist,
      radio: radio,
      action: action,
      eligible: eligible,
      settings: widget.settings,
      similarity: artistSimilarity,
      ranking: rankedArtist,
      onPlay: (values, index, title) async {
        if (!radio && controller.shuffle) controller.toggleShuffle();
        await playNamed(values, index, title);
      },
      onSave: saveSelection,
    );
  }

  Future<void> startItemMix(List<Track> seeds, {bool radio = false}) async {
    if (startingItemMix || seeds.isEmpty) return;
    startingItemMix = true;
    try {
      final available = await availableOffline();
      if (!mounted) return;
      final eligible = eligibleArtistTracks(
        List<Track>.of(tracks),
        available,
        offlineOnly: widget.settings.visualBool(
          'offline_only',
          fallback: false,
        ),
      );
      var artist = radio
          ? (seeds.length == 1
                ? seeds.first.artistNames.firstOrNull ?? ''
                : navigationArtistName(seeds.first))
          : mixSeedArtist(seeds);
      if (!radio && artist.isEmpty) {
        final names = seeds.expand((t) => t.artistNames).toSet().toList()
          ..sort();
        if (!mounted || names.isEmpty) return;
        final chosen = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const UiText('Escolha o artista do mix'),
            children: [
              for (final name in names)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, name),
                  child: Text(name),
                ),
            ],
          ),
        );
        if (!mounted || chosen == null) return;
        artist = chosen;
      }
      final album = seeds.first.album;
      final label = seeds.length == 1
          ? seeds.first.title
          : album.isNotEmpty &&
                seeds.every((t) => albumKey(t) == albumKey(seeds.first))
          ? album
          : artist;
      await showArtistSelection(
        context,
        artist: artist,
        radio: radio,
        action: 'play',
        seeds: List<Track>.of(seeds),
        seedLabel: label,
        eligible: eligible,
        settings: widget.settings,
        similarity: artistSimilarity,
        ranking: rankedArtist,
        onPlay: (values, index, title) async {
          if (!radio && controller.shuffle) controller.toggleShuffle();
          await playNamed(values, index, title);
        },
        onSave: saveSelection,
      );
    } finally {
      startingItemMix = false;
    }
  }

  Future<void> catalogAction(String action, List<Track> values) async {
    if (action == 'refresh') {
      await reloadCatalog();
      return;
    }
    if (values.isEmpty) return;
    try {
      switch (action) {
        case 'hide':
        case 'unhide':
          await widget.store.setLibraryHidden(
            values.map((t) => t.id),
            action == 'hide',
          );
          await reloadCatalog();
        case 'mix':
          await startItemMix(values);
        case 'radio':
          await startItemMix(values, radio: true);
        case 'ranked_play':
          if (controller.shuffle) controller.toggleShuffle();
          await play(values, 0);
        case 'play':
          await play(values, 0);
        case 'shuffle':
          if (!controller.shuffle) controller.toggleShuffle();
          await play(values, Random().nextInt(values.length));
        case 'next':
          for (final track in values.reversed) {
            await controller.enqueue(track, asNext: true);
          }
          await save();
        case 'queue':
          for (final track in values) {
            await controller.enqueue(track);
          }
          await save();
        case 'favorite':
        case 'unfavorite':
          await widget.store.setFavorites(
            values.map((t) => t.id).toList(),
            action == 'favorite',
          );
          if (action == 'favorite') {
            unawaited(providers.exportFavorites(values));
          }
          final ids = await widget.store.favoriteIds();
          if (mounted) setState(() => favorites = ids);
        case 'offline':
          await downloads.select(
            'selection:${values.map((t) => t.id).join('|')}',
            values,
          );
        case 'details':
          showTrackDetails(values.first);
        case 'save':
          await saveSelection(values);
        case 'playlist':
          final lists = await widget.store.playlists();
          if (!mounted) return;
          final id = await showDialog<int>(
            context: context,
            builder: (context) => SimpleDialog(
              insetPadding: const EdgeInsets.all(24),
              titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              title: const UiText('Adicionar seleção à playlist'),
              children: [
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, -1),
                  child: const UiText('Criar playlist com a seleção'),
                ),
                for (final list in lists)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, list['id'] as int),
                    child: Text(list['name'] as String),
                  ),
              ],
            ),
          );
          if (id == -1) {
            await saveSelection(values);
          } else if (id != null) {
            await widget.store.appendTracksToPlaylist(
              id,
              values.map((t) => t.id).toList(),
            );
          }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: UiText('Não foi possível concluir a ação da seleção.'),
          ),
        );
      }
    }
  }

  Future<bool> saveSelection(List<Track> values) async {
    final input = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Salvar seleção como playlist manual'),
        content: TextField(
          controller: input,
          autofocus: true,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: ui(context, 'Nome da playlist'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (input.text.trim().isNotEmpty) {
                Navigator.pop(context, input.text.trim());
              }
            },
            child: const UiText('Criar'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), input.dispose);
    if (name != null) {
      await widget.store.importPlaylist(name, values.map((t) => t.id).toList());
      return true;
    }
    return false;
  }

  Widget cover(Track track, {bool artist = false}) => track.cover == null
      ? MtIcon(artist ? Icons.person : Icons.album, size: 40)
      : ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image(
            image: ArtworkImage(track.cover!, edge: 128),
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const MtIcon(Icons.album, size: 40),
          ),
        );

  Widget groupsPage(bool albums) => CollectionBrowser(
    albums: albums,
    tracks: tracks.where((t) => !t.libraryHidden).toList(),
    query: query,
    settings: widget.settings,
    downloads: downloads,
    onPlay: play,
    onQueue: (values) async {
      for (final track in values) {
        await controller.enqueue(track);
      }
      await save();
    },
    onOffline: (selection, values) => downloads.select(selection, values),
    onTrackDetails: showTrackDetails,
    trackActions: trackActions,
  );

  PlayerBar reviewPlayerBar({VoidCallback? onFavoriteChanged}) => PlayerBar(
    onQueueEdited: save,
    availability: TrackAvailabilityButton(
      track: controller.current,
      downloads: downloads,
    ),
    lyricsActive: lyricsInPage ? pageLyrics : lyricsActive,
    queueActive:
        widget.settings.visualBool('show_queue', fallback: false) &&
        !lyricsPanel,
    lastfmActive:
        providers.lastfmConnected &&
        ((widget.settings.preferences.getBool('lastfm.scrobbling') ?? false) ||
            (widget.settings.preferences.getBool('lastfm.now_playing') ??
                false)) &&
        !downloads.offlineOnly,
    lastfmStatus: providers.lastfmStatusLoading
        ? 'Restaurando conexão Last.fm…'
        : providers.lastfmStatusError
        ? 'Não foi possível ler a sessão Last.fm no cofre'
        : !providers.lastfmConnected
        ? 'Last.fm não conectado'
        : downloads.offlineOnly
        ? 'Last.fm conectado • modo offline'
        : ((widget.settings.preferences.getBool('lastfm.scrobbling') ??
                  false) ||
              (widget.settings.preferences.getBool('lastfm.now_playing') ??
                  false))
        ? 'Last.fm conectado • envios ativados'
        : 'Last.fm conectado • envios desativados',
    onArtist: () => controller.current == null
        ? null
        : openCollection(controller.current!, false, preferAlbumArtist: true),
    onAlbum: () => controller.current == null
        ? null
        : openCollection(controller.current!, true),
    controller: controller,
    settings: widget.settings,
    favorite: favorites.contains(controller.current?.id),
    onFavorite: () async {
      if (controller.current != null) {
        await favorite(controller.current!);
        onFavoriteChanged?.call();
      }
    },
    onDetails: () {
      if (controller.current != null) {
        showCurrentActions();
      }
    },
    onLyrics: () {
      if (lyricsInPage) {
        widget.settings.updateVisual(
          'now_playing_content',
          pageLyrics ? 'cover' : 'side',
        );
      } else if (lyricsActive) {
        setState(() => lyricsOpen = false);
      } else {
        openLyrics();
      }
    },
    onQueue: showQueue,
    onExpand: () => widget.onNavigate(AppSection.nowPlaying),
    nowPlayingOpen: widget.section == AppSection.nowPlaying,
    onFullscreen: openFullscreen,
    onMiniPlayer:
        widget.nativeIntegration && (Platform.isWindows || Platform.isLinux)
        ? openMiniPlayer
        : null,
    onSave: save,
  );

  bool get sharedBackdrop => true;

  /// The top bar of the 4.x layout, over the page.
  bool get topBar => widget.topNav != null;
  double get topBarHeight => 72 + (widget.subNav == null ? 0 : 45);
  Widget playbackSurface(Widget child) {
    if (!sharedBackdrop) return child;
    return Stack(
      key: const ValueKey('app.global-background'),
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(
              child: switch (stage) {
                final stage? => StageBackground(stage: stage),
                _ => PageBackground(
                  settings: widget.settings,
                  cover: controller.current?.cover,
                ),
              },
            ),
          ),
        ),
        child,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([controller, widget.settings, providers]),
    builder: (context, _) => MediaIndicatorScope(
      favorites: favorites,
      collections: indicatorCollections,
      currentId: controller.current?.id,
      currentTrack: controller.current,
      playing: controller.playing,
      child: CatalogCoverScope(
        cache: coverCache,
        revision: libraryRevision,
        child: PlaybackShortcuts(controller: controller, onSettings: () => widget.onNavigate(AppSection.settings), child: playbackSurface(
          dockLayout(
            Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.sidebar != null) widget.sidebar!,
                    Expanded(
                      child: Scaffold(
                        backgroundColor: Colors.transparent,
                        key: queueScaffoldKey,
                        extendBodyBehindAppBar: topBar,
                        endDrawer: Drawer(
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 84, 16, 16),
                            child: Card(
                              elevation: 12,
                              clipBehavior: Clip.antiAlias,
                              child: sidePanel(drawer: true),
                            ),
                          ),
                        ),
                        appBar: AppBar(
                          // The bar of the 4.x layout draws its own glass.
                          scrolledUnderElevation: topBar ? 0 : null,
                          backgroundColor: topBar || sharedBackdrop
                              ? Colors.transparent
                              : null,
                          surfaceTintColor: sharedBackdrop
                              ? Colors.transparent
                              : null,
                          flexibleSpace:
                              (widget.nativeIntegration || widget.designPreview)
                              ? TopBarGlass(
                                  enabled: topBar && stage == null,
                                  blur: widget.settings.visualBool('top_blur'),
                                  child: const DragToMoveArea(
                                    child: SizedBox.expand(),
                                  ),
                                )
                              : TopBarGlass(
                                  enabled: topBar && stage == null,
                                  blur: widget.settings.visualBool('top_blur'),
                                  child: const SizedBox.expand(),
                                ),
                          actions: [
                            if (widget.designPreview)
                              Tooltip(
                                message: ui(
                                  context,
                                  'Perfil temporário com coleção de demonstração',
                                ),
                                child: Chip(
                                  label: UiText(
                                    'Prévia de design',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              ),
                            if (widget.topNav == null &&
                                (widget.nativeIntegration ||
                                    widget.designPreview))
                              const WindowControls(),
                            // Without actions the app bar would add a button
                            // for the queue drawer next to the window controls.
                            const SizedBox.shrink(),
                          ],
                          bottom: widget.subNav == null
                              ? null
                              : PreferredSize(
                                  preferredSize: const Size.fromHeight(45),
                                  child: widget.subNav!,
                                ),
                          toolbarHeight: widget.topNav != null ? 72 : MtDesign.topbar,
                          centerTitle: widget.topNav == null,
                          titleSpacing: widget.topNav == null ? null : 0,
                          title: widget.topNav != null
                              ? dragWindow(LayoutBuilder(
                                  key: const ValueKey('search.global.container'),
                                  builder: (context, box) {
                                    final w = box.maxWidth;
                                    final search = w >= 1100 ? 300.0 : 220.0;
                                    final navWidth = (w - 2 * (search + 40))
                                        .clamp(320.0, 900.0);
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                // The logo leads home.
                                                child: InkWell(
                                                key: const ValueKey(
                                                  'navigation.logo',
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                onTap: () => widget.onNavigate(
                                                  AppSection.home,
                                                ),
                                                child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  SvgPicture.asset(
                                                    'assets/branding/icon.svg',
                                                    height: 34,
                                                    width: 34,
                                                    excludeFromSemantics: true,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    'Music Time',
                                                    style: TextStyle(
                                                      color: stage?.ink,
                                                      fontFamily:
                                                          MtDesign.brandFont,
                                                      fontSize: 22,
                                                      letterSpacing: -.9,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              ),
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: navWidth,
                                            child: Center(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                // Search sits right beside
                                                // the navigation pill.
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    widget.topNav!,
                                                    const SizedBox(width: 8),
                                                    SearchButton(
                                                      onOpen: openSearchDialog,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Align(
                                              alignment:
                                                  Alignment.centerRight,
                                              child: OnStage(stage: stage, child: Row(
                                                mainAxisSize:
                                                    MainAxisSize.min,
                                                children: [
                                                  if ({
                                                    AppSection.home,
                                                    AppSection.songs,
                                                    AppSection.years,
                                                    AppSection.genres,
                                                    AppSection.artists,
                                                    AppSection.albums,
                                                    AppSection.favorites,
                                                  }.contains(widget.section))
                                                    IconButton(
                                                      key: const ValueKey(
                                                        'navigation.filters',
                                                      ),
                                                      tooltip: ui(
                                                        context,
                                                        'Filtros da página',
                                                      ),
                                                      icon: filterIcon(),
                                                      onPressed: () =>
                                                          catalogKey
                                                              .currentState
                                                              ?.editFilters(),
                                                    ),
                                                  if (widget.topTrailing !=
                                                      null)
                                                    widget.topTrailing!,
                                                  if (widget
                                                          .nativeIntegration ||
                                                      widget.designPreview) ...[
                                                    const SizedBox(width: 16),
                                                    const WindowControls(),
                                                  ],
                                                ],
                                              )),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ))
                              : ConstrainedBox(
                            key: const ValueKey('search.global.container'),
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: searchField()),
                                  if ({
                                    AppSection.home,
                                    AppSection.songs,
                                    AppSection.years,
                                    AppSection.genres,
                                    AppSection.artists,
                                    AppSection.albums,
                                    AppSection.favorites,
                                  }.contains(widget.section))
                                    IconButton(
                                      tooltip: ui(context, 'Filtros da página'),
                                      icon: filterIcon(),
                                      onPressed: () => catalogKey.currentState
                                          ?.editFilters(),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          leading: widget.onMenu == null
                              ? null
                              : IconButton(
                                  tooltip: ui(context, widget.menuTooltip),
                                  icon: const MtIcon(Icons.menu),
                                  onPressed: widget.onMenu,
                                ),
                        ),
                        body: pageFrame(SafeArea(
                          top: !topBar,
                          child: Padding(
                            padding: EdgeInsets.zero,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) => Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (!{
                                                AppSection.library,
                                                AppSection.home,
                                                AppSection.songs,
                                                AppSection.years,
                                                AppSection.genres,
                                                AppSection.favorites,
                                                AppSection.artists,
                                                AppSection.albums,
                                                AppSection.settings,
                                                AppSection.nowPlaying,
                                                AppSection.playlists,
                                                AppSection.insights,
                                                AppSection.discover,
                                                AppSection.downloads,
                                              }.contains(widget.section))
                                                Padding(
                                                  key: const ValueKey(
                                                    'page.heading',
                                                  ),
                                                  padding: topPadding(
                                                    context,
                                                    const EdgeInsets.fromLTRB(
                                                      24,
                                                      12,
                                                      24,
                                                      24,
                                                    ),
                                                  ),
                                                  child: UiText(
                                                    widget.section.label,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .headlineSmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontSize:
                                                              widget.section ==
                                                                  AppSection
                                                                      .settings
                                                              ? 36
                                                              : 40,
                                                          height: 1.3,
                                                        ),
                                                  ),
                                                ),
                                              Expanded(
                                                child: underTopBar(
                                                    globalSearch &&
                                                        searchOpen &&
                                                        query.trim().isEmpty
                                                    ? SearchLauncher(
                                                        recent: widget.settings
                                                            .visualList(
                                                              'recent_searches',
                                                              const [],
                                                            ),
                                                        onRecent: (text) =>
                                                            setState(
                                                              () =>
                                                                  query = text,
                                                            ),
                                                        onClose: () => setState(
                                                          () =>
                                                              searchOpen = false,
                                                        ),
                                                        onNavigate:
                                                            widget.onNavigate,
                                                      )
                                                    : globalSearch &&
                                                        query.trim().isNotEmpty
                                                    ? GlobalLibrarySearch(
                                                        tracks:
                                                            downloads
                                                                .offlineOnly
                                                            ? tracks
                                                                  .where(
                                                                    (t) =>
                                                                        !t.libraryHidden &&
                                                                        catalogMemory
                                                                            .offline
                                                                            .contains(
                                                                              t.id,
                                                                            ),
                                                                  )
                                                                  .toList()
                                                            : tracks
                                                                  .where(
                                                                    (t) => !t
                                                                        .libraryHidden,
                                                                  )
                                                                  .toList(),
                                                        query: query,
                                                        store: widget.store,
                                                        revision:
                                                            catalogRevision,
                                                        onOpen:
                                                            openSearchResult,
                                                        onPlaylist: (id) {
                                                          setState(() {
                                                            query = '';
                                                            selectedPlaylist =
                                                                id;
                                                          });
                                                          widget.onNavigate(
                                                            AppSection
                                                                .playlists,
                                                          );
                                                        },
                                                      )
                                                    : switch (widget.section) {
                                                        AppSection.home ||
                                                        AppSection.songs ||
                                                        AppSection.favorites =>
                                                          libraryPage(),
                                                        AppSection.library =>
                                                          LibraryHub(
                                                            recent: () async => [
                                                              for (final row
                                                                  in await widget
                                                                      .store
                                                                      .history())
                                                                widget.store
                                                                    .trackFromRow(
                                                                      row,
                                                                    ),
                                                            ],
                                                            onPlay: play,
                                                            store: widget.store,
                                                            onPlaylist: (id) {
                                                              setState(
                                                                () =>
                                                                    selectedPlaylist =
                                                                        id,
                                                              );
                                                              widget.onNavigate(
                                                                AppSection
                                                                    .playlists,
                                                              );
                                                            },
                                                            settings:
                                                                widget.settings,
                                                            tracks: tracks,
                                                            favorites:
                                                                favorites,
                                                            onNavigate: widget
                                                                .onNavigate,
                                                          ),
                                                        AppSection.years =>
                                                          libraryPage(
                                                            category: 'years',
                                                          ),
                                                        AppSection.genres =>
                                                          libraryPage(
                                                            category: 'genres',
                                                          ),
                                                        AppSection.artists =>
                                                          libraryPage(
                                                            category:
                                                                'albumArtists',
                                                          ),
                                                        AppSection.albums =>
                                                          libraryPage(
                                                            category: 'albums',
                                                          ),
                                                        AppSection.nowPlaying =>
                                                          NowPlayingPage(
                                                            stage: stage,
                                                            loadLyrics:
                                                                libraryLyrics
                                                                    .load,
                                                            showLyrics: false,
                                                            onArtist: () =>
                                                                controller
                                                                        .current ==
                                                                    null
                                                                ? null
                                                                : openCollection(
                                                                    controller
                                                                        .current!,
                                                                    false,
                                                                  ),
                                                            onAlbum: () =>
                                                                controller
                                                                        .current ==
                                                                    null
                                                                ? null
                                                                : openCollection(
                                                                    controller
                                                                        .current!,
                                                                    true,
                                                                  ),
                                                            controller:
                                                                controller,
                                                            settings:
                                                                widget.settings,
                                                            favorite: favorites
                                                                .contains(
                                                                  controller
                                                                      .current
                                                                      ?.id,
                                                                ),
                                                            onFavorite: () {
                                                              if (controller
                                                                      .current !=
                                                                  null) {
                                                                favorite(
                                                                  controller
                                                                      .current!,
                                                                );
                                                              }
                                                            },
                                                            onDetails: () {
                                                              if (controller
                                                                      .current !=
                                                                  null) {
                                                                showCurrentActions();
                                                              }
                                                            },
                                                            onFullscreen:
                                                                openFullscreen,
                                                            onMiniPlayer:
                                                                widget.nativeIntegration &&
                                                                    (Platform
                                                                            .isWindows ||
                                                                        Platform
                                                                            .isLinux)
                                                                ? openMiniPlayer
                                                                : null,
                                                          ),
                                                        AppSection.playlists =>
                                                          PlaylistsPage(
                                                            folder:
                                                                playlistFolder,
                                                            key: ValueKey(
                                                              'playlists.root.${widget.navigationReset}',
                                                            ),
                                                            onChanged:
                                                                markCatalogDirty,
                                                            initialPlaylist:
                                                                selectedPlaylist,
                                                            query: query,
                                                            store: widget.store,
                                                            settings:
                                                                widget.settings,
                                                            trackActions:
                                                                trackActions,
                                                            tracks: List.of(
                                                              tracks,
                                                            ),
                                                            onPlay: play,
                                                            onPlayNamed:
                                                                playNamed,
                                                            onOffline:
                                                                (
                                                                  selection,
                                                                  values,
                                                                ) => downloads
                                                                    .select(
                                                                      selection,
                                                                      values,
                                                                    ),
                                                            onAction: catalogAction,
                                                            onShuffle: (values) =>
                                                                catalogAction(
                                                                  'shuffle',
                                                                  values,
                                                                ),
                                                            onQueue: (values) =>
                                                                catalogAction(
                                                                  'queue',
                                                                  values,
                                                                ),
                                                          ),
                                                        AppSection.insights =>
                                                          InsightsSourcesPage(
                                                            sources:
                                                                insightSources,
                                                            providers:
                                                                providers,
                                                            repository:
                                                                listeningInsights,
                                                            settings:
                                                                widget.settings,
                                                            store: widget.store,
                                                            catalog: tracks,
                                                            // Plays do not
                                                            // change what is in
                                                            // the library.
                                                            catalogRevision:
                                                                libraryRevision,
                                                            availableOffline:
                                                                availableOffline,
                                                            onPlay: playNamed,
                                                            onSaved: () {
                                                              catalogMemory
                                                                      .dirty =
                                                                  true;
                                                            },
                                                            onConfigure: () {
                                                              settingsDestination =
                                                                  SettingsCategory
                                                                      .integrations;
                                                              widget.onNavigate(
                                                                AppSection
                                                                    .settings,
                                                              );
                                                            },
                                                            onOpen:
                                                                openSearchResult,
                                                          ),
                                                        AppSection.discover =>
                                                          DiscoverPage(
                                                            store: widget.store,
                                                            tracks: tracks,
                                                            revision:
                                                                libraryRevision,
                                                            loading: loading,
                                                            photos: widget
                                                                .settings
                                                                .visualBool(
                                                                  'artist_photos',
                                                                ),
                                                            favoriteArtists:
                                                                favoriteArtistKeys,
                                                            similar:
                                                                similarForDiscover,
                                                            onPlay: playNamed,
                                                            onAlbum: (track) =>
                                                                openCollection(
                                                                  track,
                                                                  true,
                                                                ),
                                                            onArtist: (track) =>
                                                                openCollection(
                                                                  track,
                                                                  false,
                                                                  preferAlbumArtist:
                                                                      true,
                                                                ),
                                                            onPlaylist: (id) {
                                                              setState(
                                                                () =>
                                                                    selectedPlaylist =
                                                                        id,
                                                              );
                                                              widget.onNavigate(
                                                                AppSection
                                                                    .playlists,
                                                              );
                                                            },
                                                            settings:
                                                                widget.settings,
                                                            mixes:
                                                                madeForDiscover,
                                                            topMix: topMixes,
                                                            onArtistRadio:
                                                                (artist) =>
                                                                    openArtistSelection(
                                                                      artist,
                                                                      true,
                                                                      tracks,
                                                                      'play',
                                                                    ),
                                                          ),
                                                        AppSection.history =>
                                                          HistoryPage(
                                                            store: widget.store,
                                                            settings:
                                                                widget.settings,
                                                            onArtist: (track) =>
                                                                openCollection(
                                                                  track,
                                                                  false,
                                                                ),
                                                            onPlay: play,
                                                            trackActions:
                                                                trackActions,
                                                          ),
                                                        AppSection.downloads =>
                                                          DownloadsPage(
                                                            manager: downloads,
                                                            settings:
                                                                widget.settings,
                                                            tracks: tracks,
                                                            onPlay: play,
                                                            onPlaylist: (id) {
                                                              setState(
                                                                () =>
                                                                    selectedPlaylist =
                                                                        id,
                                                              );
                                                              widget.onNavigate(
                                                                AppSection
                                                                    .playlists,
                                                              );
                                                            },
                                                            trackActions:
                                                                trackActions,
                                                          ),
                                                        AppSection.settings => SettingsPage(
                                                          playlistFolder:
                                                              playlistFolder,
                                                          outputEqualizer:
                                                              outputEqualizer,
                                                          initialCategory:
                                                              settingsDestination ??
                                                              SettingsCategory
                                                                  .appearance,
                                                          key: ValueKey(
                                                            'settings.root.${widget.navigationReset}',
                                                          ),
                                                          settings:
                                                              widget.settings,
                                                          canOptimizeArtwork: () =>
                                                              !loading &&
                                                              !shutdownRequested &&
                                                              !localSync
                                                                  .running,
                                                          onCustomizeHome: () {
                                                            widget.onNavigate(
                                                              AppSection.home,
                                                            );
                                                            WidgetsBinding
                                                                .instance
                                                                .addPostFrameCallback((
                                                                  _,
                                                                ) {
                                                                  if (mounted) {
                                                                    customizeHome(
                                                                      context,
                                                                      widget
                                                                          .settings,
                                                                    );
                                                                  }
                                                                });
                                                          },
                                                          localSources:
                                                              LocalSourcesPanel(
                                                                sync: localSync,
                                                                store: widget
                                                                    .store,
                                                                onAddFiles:
                                                                    addFiles,
                                                                onAddFolder:
                                                                    addFolder,
                                                                onSync:
                                                                    syncLocalSource,
                                                                onChanged:
                                                                    reloadCatalog,
                                                              ),
                                                          trackCount:
                                                              tracks.length,
                                                          onAddFiles: addFiles,
                                                          onAddFolder:
                                                              addFolder,
                                                          providers: providers,
                                                          onImported:
                                                              reloadCatalog,
                                                          onRelink:
                                                              relinkConverted,
                                                          previewTrack:
                                                              controller
                                                                  .current,
                                                          downloads: downloads,
                                                          onOpenDownloads: () =>
                                                              widget.onNavigate(
                                                                AppSection
                                                                    .downloads,
                                                              ),
                                                          controller:
                                                              controller,
                                                          onBackup:
                                                              exportBackup,
                                                          onRestore:
                                                              restoreBackup,
                                                          autoBackup:
                                                              autoBackup,
                                                          onRestoreKept:
                                                              restoreFrom,
                                                          onReset: () =>
                                                              restartForMaintenance(),
                                                        ),
                                                      }),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (constraints.maxWidth >= 900 &&
                                            (widget.settings.visualBool(
                                                  'show_queue',
                                                ) ||
                                                lyricsPanel)) ...[
                                          ResizableSidePanel(
                                            key: ValueKey(
                                              lyricsPanel
                                                  ? 'lyrics.panel'
                                                  : 'queue.panel',
                                            ),
                                            settings: widget.settings,
                                            preference: lyricsPanel
                                                ? 'lyrics_panel_width'
                                                : 'queue_panel_width',
                                            defaultWidth: lyricsPanel
                                                ? MtDesign.lyrics
                                                : MtDesign.queue,
                                            maxWidth: constraints.maxWidth * .6,
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                top: topBar ? topBarHeight : 0,
                                              ),
                                              child: Card(
                                                color: Colors.transparent,
                                                key: const ValueKey(
                                                  "queue.floating",
                                                ),
                                                margin: EdgeInsets.zero,
                                                elevation: 0,
                                                clipBehavior: Clip.antiAlias,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      const BorderRadius.only(
                                                        topLeft:
                                                            Radius.circular(24),
                                                      ),
                                                ),
                                                child: sidePanel(),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                if (storageError != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: UiText(
                                      storageError!,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                      ),
                                    ),
                                  ),
                                if (controller.error != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: UiText(
                                      controller.error!,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )),
                      ),
                    ),
                  ],
                ),
              ),
            reviewPlayerBar(),
          ),
        )),
      ),
    ),
  );

  /// Sections that scroll under the top bar: they leave its room themselves.
  /// The others are placed below it.
  Widget underTopBar(Widget page) {
    if (!topBar) return page;
    // Its heading, above the page, already leaves the room of the bar.
    if (widget.section == AppSection.history) {
      return TopInset(value: 0, child: page);
    }
    final searching = globalSearch && (searchOpen || query.trim().isNotEmpty);
    final scrolls =
        !searching &&
        const {
          AppSection.home,
          AppSection.discover,
          AppSection.library,
          AppSection.songs,
          AppSection.favorites,
          AppSection.years,
          AppSection.genres,
          AppSection.artists,
          AppSection.albums,
          AppSection.downloads,
        }.contains(widget.section);
    return scrolls ? page : BelowTopBar(child: page);
  }

  /// Side margins of the page and the room of the top bar over it.
  Widget pageFrame(Widget content) {
    if (!topBar) return content;
    // The page keeps 48 px from the window's sides (24 of its own + 24 here),
    // inside the page's own background so no band shows at the edges.
    // With the queue or lyrics open, that panel sits at the window's right
    // edge like a sidebar; the page keeps its margin on the left.
    final sideOpen =
        MediaQuery.sizeOf(context).width >= 900 &&
        (widget.settings.visualBool('show_queue') || lyricsPanel);
    return Builder(
      // The Scaffold reports the bar as padding of the body; the pages read
      // it from TopInset, so nested lists do not add it again.
      builder: (context) => MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: TopInset(
          // Now playing fits what it shows in the height it gets.
          value:
              topBarHeight +
              (widget.section == AppSection.nowPlaying ? 0 : pageTopSpace),
          child: Padding(
            padding: EdgeInsets.only(left: 24, right: sideOpen ? 0 : 24),
            child: content,
          ),
        ),
      ),
    );
  }

  /// In the 4.0 design the player floats over the page, which scrolls under
  /// it; the classic layout keeps it below the content.
  Widget dockLayout(Expanded content, Widget bar) {
    if (widget.settings.visualBool('classic_navigation', fallback: false)) {
      return Column(children: [content, bar]);
    }
    // The page runs to the bottom of the window and scrolls under the bar;
    // scrolling pages leave its room as padding at their end.
    return Stack(
      children: [
        Positioned.fill(
          child: DockInset(
            value: dockClearance,
            child: Column(children: [content]),
          ),
        ),
        Positioned(left: 0, right: 0, bottom: 0, child: bar),
      ],
    );
  }
}

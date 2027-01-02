import 'vivid.dart';
import 'vivid_dialog.dart';
import 'artist_portrait.dart';
import 'artwork_image.dart';
import 'library_hub.dart';
import 'listening_insights_page.dart' show ListeningInsightsPage;
import 'queue_panel.dart';
import 'fullscreen_now_playing.dart';
import 'playback_shortcuts.dart';
import '../library/track_changes.dart';
import '../library/playlist_open.dart';
import '../library/playlist_batch_import.dart';
import '../library/community_data.dart';
import '../library/year_reviews.dart';
import '../library/play_history.dart';
import '../library/artist_ranking.dart';
import '../library/insight_artist_templates.dart';
import '../platform/reveal_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart' show launchUrl;
import '../platform/output_equalizer.dart';
import 'home_month.dart';
import 'insights_sources_page.dart';
import '../library/listening_insights.dart';
import '../library/library_totals.dart';
import '../library/ranked_radio.dart';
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
import '../application/playlist_workshop.dart';
import '../library/mix_exclusions.dart';
import '../library/offline_shelf.dart';
import 'playlist_generate.dart' show savePlaylist, showGeneratePlaylist;
import 'playlist_covers.dart';
import 'playlist_cover_dialog.dart';
import 'playlist_recover.dart';
import 'mix_exclusions_panel.dart';
import '../library/home_catalog.dart' show HomeWork, homeInBackground;
import 'home_mix_picker.dart' show MixOrder, orderedHomeMixes;
import 'global_library_search.dart';
import 'media_indicators.dart';
import 'track_availability_button.dart';


import 'metadata_editor.dart';
import 'playlist_picker.dart';
import 'track_details.dart';
import '../offline/media_cache.dart';
import '../application/auto_offline.dart';
import '../application/report_info.dart';
import '../sources/source_health.dart';
import 'source_health_panel.dart';
import '../application/update_check.dart';
import '../platform/background_mode.dart';
import '../platform/ui_watch.dart';
import 'whats_new.dart';
import '../platform/native_memory.dart';
import '../lyrics/library_lyrics.dart';
import '../library/intelligent_queue.dart';
import '../library/library_desk.dart';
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
import '../application/sync_all.dart';
import '../application/past_queues.dart';
import '../application/player_controller.dart';
import '../application/playback_save_coordinator.dart';
import '../domain/audio_files.dart' show audioExtensions;
import '../domain/track.dart';
import '../domain/queue_navigation.dart';
import '../domain/scrobble_policy.dart';
import '../domain/history_policy.dart';
import '../persistence/library_store.dart';
import '../persistence/ready_lists.dart';
import '../settings/app_settings.dart';
import 'settings_dialog.dart';
import 'local_sources_panel.dart';
import 'sync_all_panel.dart';
import 'playlists_dialog.dart';
import 'navigation.dart';
import 'player_bar.dart';
import 'collection_browser.dart';
import 'now_playing_page.dart';

import 'package:window_manager/window_manager.dart';

import '../sources/additional_sources.dart';
import '../sources/provider_connections.dart';
import '../offline/download_manager.dart';
import 'discover_page.dart';
import '../persistence/auto_backup.dart';
import 'backup_panel.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'playlist_folder_panel.dart';
import '../library/playlist_folder.dart';
import 'brainz_settings.dart' show askFavoritesLeaving;
import 'downloads_page.dart';
import 'folders_page.dart';
import '../library/folder_tree.dart';
import 'now_playing_artwork.dart';
import 'search_launcher.dart';
import 'history_page.dart';
import '../platform/global_hotkeys.dart';
import '../platform/taskbar_buttons.dart';
import '../platform/windows_integration.dart';
import '../offline/prefetch_scheduler.dart';
import '../application/playback_diagnostics.dart';
import '../platform/mini_window.dart';
import 'mini_player.dart';
import 'page_history.dart';
import '../application/scrobblers.dart';
import 'scrobbler_dialog.dart';
import 'past_queues_view.dart';
import 'undo.dart';
import 'drop_overlay.dart';
import '../library/discover.dart';
import '../library/moment_moods.dart';
import '../platform/incoming_files.dart';
import '../application/loudness.dart';
import 'keyboard_navigation.dart';
import 'page_wait.dart';
import 'update_notice.dart';
import '../application/app_update.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    this.section = AppSection.home,
    this.onMenu,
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
    this.history,
    this.onBack,
  });

  /// The pages before this one.
  final PageHistory? history;
  final bool Function()? onBack;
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
  final ValueChanged<AppSection> onNavigate;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final PlayerController controller;
  late final PastQueues pastQueues;
  late final LocalSourceSync localSync;
  late final CatalogCoverCache coverCache;
  late final CoverAccent coverAccent;
  late final ProviderConnections providers;
  late final DownloadManager downloads;
  WindowsIntegration? windows;
  GlobalHotkeys? hotkeys;
  TaskbarButtons? taskbar;
  final historyClaims = <String>{};
  List<Track> tracks = [];
  String query = '';
  SettingsCategory? settingsDestination;
  String settingsSection = '';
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
    // A play changes neither the albums nor what is loved.
    if (indicatorRevision != libraryRevision ||
        !setEquals(current, indicatorFavorites)) {
      indicatorRevision = libraryRevision;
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
          !searchPage &&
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
  late final leveling = VolumeLeveling(widget.store);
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
        !syncAll.running &&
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

  Future<List<Future<void> Function()>> autoSyncTasks() async => [
    for (final task in await syncTasks()) task.run,
  ];

  /// Every connected source, for the automatic synchronization and for the
  /// button of Settings.
  Future<List<SyncTask>> syncTasks() async {
    final folders = await widget.store.localSources();
    await providers.refreshStatus();
    final more = providers.additional;
    return [
      for (final row in folders)
        if (row['id'] case final String id
            when id != 'legacy' && !id.startsWith('files:'))
          (
            name:
                '${row['label']}'
                    .split(RegExp(r'[\\/]'))
                    .where((part) => part.isNotEmpty)
                    .lastOrNull ??
                '${row['label']}',
            run: () => localSync.sync(id),
            cancel: localSync.cancel,
            error: () => localSync.error,
            done: () => localSync.processed,
            follow: localSync,
          ),
      for (final source in providers.microsoftSources)
        if (source.microsoftConnected && source.microsoftFolderSelected)
          (
            name: source.microsoftSourceLabel,
            run: source.importMicrosoft,
            cancel: source.cancelMicrosoftSync,
            error: () => source.error,
            done: () => source.imported,
            follow: source,
          ),
      for (final source in more.connections)
        if (source.connected) _syncServer(more, source),
    ];
  }

  SyncTask _syncServer(AdditionalSources more, SourceConnection source) {
    String? problem;
    return (
      name: source.label,
      run: () async {
        problem = null;
        try {
          await more.sync(source);
        } catch (_) {
          // The source says it in its own words.
          problem = more.messages[source.id];
          rethrow;
        }
      },
      cancel: () => more.cancel(source.id),
      error: () => problem,
      done: () => 0,
      follow: providers,
    );
  }

  late final SyncAll syncAll = SyncAll(
    tasks: syncTasks,
    version: widget.store.catalogVersion,
    songs: () => tracks.length,
    reload: reloadCatalog,
    // The automatic one counts from here too.
    onFinished: () => widget.settings.preferences.setString(
      AutoSync.lastKey,
      DateTime.now().toIso8601String(),
    ),
  );

  /// Once a day, the favorites of the app and of ListenBrainz.
  Future<void> syncFavorites() async {
    final twins = providers.favoriteTwins;
    await twins.tick(
      rest: () =>
          mounted &&
          !shutdownRequested &&
          !loading &&
          !dataBusy &&
          !controller.playing &&
          !controller.opening,
    );
    if (twins.waiting == null || !mounted || leaveMiniPlayer != null) return;
    if (ModalRoute.of(context)?.isCurrent == false || askingFavorites) return;
    askingFavorites = true;
    try {
      await askFavoritesLeaving(context, twins);
    } finally {
      askingFavorites = false;
    }
  }

  bool askingFavorites = false;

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
  /// Which sources answer (5.1). One state for playing, downloading, keeping
  /// the next songs and synchronizing.
  late final SourceHealth health = SourceHealth((key) => providers.reach(key));
  late final autoOffline = AutoOffline(
    health,
    widget.settings.preferences,
    sources: () => providers.networkSources(localFolders),
    internet: hasInternet,
    enabled: () => widget.settings.visualBool('offline_auto'),
    offline: () => widget.settings.visualBool('offline_only', fallback: false),
    setOffline: (value) => widget.settings.updateVisual('offline_only', value),
    onChanged: tellOffline,
  );
  List<String> localFolders = const [];
  Timer? healthTimer;

  void startHealth() {
    if (widget.validation || widget.designPreview) return;
    SourceHealth.shared = health;
    providers.health = health;
    downloads.health = health;
    mediaCache.health = health;
    controller
      ..sourceLost = downloads.lost
      ..playable = downloads.playable;
    health
      ..onDown = sourceDown
      ..onUp = sourceUp
      ..onAnswer = healthAnswered;
  }

  /// The first question to each source, some seconds after opening. It also
  /// ends an automatic offline mode left from before.
  void askSources() {
    if (!realApp || healthTimer != null) return;
    healthTimer = Timer(const Duration(seconds: 5), () async {
      try {
        localFolders = [
          for (final row in await widget.store.localSources())
            row['id'] as String,
        ];
        if (!mounted || downloads.offlineOnly && !autoOffline.active) return;
        if (autoOffline.active) health.longest = const Duration(minutes: 1);
        await Future.wait([
          for (final key in providers.networkSources(localFolders))
            health.confirm(key),
        ]);
        if (mounted) await autoOffline.update();
      } catch (_) {
        // A failure of use asks again.
      }
    });
  }

  void healthAnswered() {
    if (mounted && !shutdownRequested) unawaited(autoOffline.update());
  }

  Future<void> sourceDown(String key) async {
    // The copies say which songs still play.
    health.keepCopies(await availableOffline(onlyUnavailable: true));
    // Without any connection there is one notice, the one of the offline mode.
    await autoOffline.update();
    if (!mounted ||
        shutdownRequested ||
        autoOffline.active ||
        !health.down(key) ||
        !health.steady(key) ||
        BackgroundMode.instance.active ||
        !widget.settings.visualBool('source_notices')) {
      return;
    }
    final (name, _) = providers.sourceName(key);
    final count = missingWithout(key, tracks, health.copies);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      Notice(
        key: ValueKey('health.down.$key'),
        tone: amberTone,
        icon: Icons.cloud_off,
        duration: const Duration(seconds: 8),
        content: Text(
          uiFormat(
            context,
            '$name fora do ar\n$count ${count == 1 ? 'música indisponível' : 'músicas indisponíveis'} até voltar.',
            '$name is not available\n$count ${count == 1 ? 'song' : 'songs'} unavailable until it returns.',
          ),
        ),
        action: 'Ver fontes',
        onAction: () {
          messenger.hideCurrentSnackBar();
          openSettings(SettingsCategory.library, 'Disponibilidade das fontes');
        },
      ),
    );
  }

  void sourceUp(String key) {
    if (!mounted || shutdownRequested) return;
    // What waited goes on by itself.
    unawaited(downloads.process().catchError((Object _) {}));
    prefetch.reset();
    cachePlayback();
    if (autoOffline.active ||
        !health.steady(key) ||
        BackgroundMode.instance.active ||
        !widget.settings.visualBool('source_notices')) {
      return;
    }
    final (name, _) = providers.sourceName(key);
    if (name.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      Notice(
        key: ValueKey('health.up.$key'),
        icon: Icons.cloud,
        content: Text(
          uiFormat(context, '$name voltou', '$name is available again'),
        ),
      ),
    );
  }

  void tellOffline(bool on) {
    health.longest = on ? const Duration(minutes: 1) : null;
    if (!mounted || shutdownRequested) return;
    if (!on) unawaited(downloads.process().catchError((Object _) {}));
    if (BackgroundMode.instance.active) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      Notice(
        key: ValueKey('health.offline.$on'),
        tone: on ? amberTone : tealTone,
        icon: on ? Icons.cloud_off : Icons.cloud,
        duration: Duration(seconds: on ? 10 : 4),
        content: Text(
          on
              ? uiFormat(
                  context,
                  'Sem conexão. Modo offline ligado\nDesliga sozinho quando a conexão voltar.',
                  'No connection. Offline mode is on\nIt turns off by itself when the connection returns.',
                )
              : uiFormat(
                  context,
                  'Conexão de volta. Modo offline desligado',
                  'Back online. Offline mode is off',
                ),
        ),
        action: on ? 'Desligar' : null,
        onAction: () {
          messenger.hideCurrentSnackBar();
          unawaited(widget.settings.updateVisual('offline_only', false));
        },
      ),
    );
  }

  /// Any of these answering is enough.
  static Future<bool> hasInternet() async {
    for (final host in ['github.com', 'www.google.com', '1.1.1.1']) {
      try {
        final socket = await Socket.connect(
          host,
          443,
          timeout: const Duration(seconds: 4),
        );
        socket.destroy();
        return true;
      } catch (_) {
        // The next one.
      }
    }
    return false;
  }

  /// Says that the offline mode is on; a press turns it off.
  Widget offlineMark(bool roomy) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Tooltip(
      message: uiFormat(
        context,
        'Desligar o modo offline',
        'Turn off the offline mode',
      ),
      child: FilledButton(
        key: const ValueKey('health.offline.mark'),
        style: FilledButton.styleFrom(
          backgroundColor: amberTone.paper,
          foregroundColor: amberTone.ink,
          minimumSize: const Size(38, 38),
          padding: EdgeInsets.symmetric(horizontal: roomy ? 14 : 9),
          shape: const StadiumBorder(),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () => widget.settings.updateVisual('offline_only', false),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            MtIcon(Icons.cloud_off, size: 18, color: amberTone.ink),
            if (roomy) const UiText('Modo offline'),
          ],
        ),
      ),
    ),
  );

  /// The library without what cannot play now, for what the app chooses.
  /// With [artist], for a mix of that artist.
  List<Track> mixTracksOf([String? artist]) {
    final out = artist == null
        ? mixExclusions.ids
        : mixExclusions.besides(tracks, artist);
    return health.outages.isEmpty && out.isEmpty
        ? List.of(tracks)
        : [
            for (final track in tracks)
              if (!out.contains(track.id) && !health.unavailable(track)) track,
          ];
  }

  List<Track> get mixTracks => mixTracksOf();

  /// What the person does not want in mixes, radios and suggestions.
  late final mixExclusions = MixExclusions(widget.store, () => tracks);

  void exclusionsChanged() {
    if (!mounted) return;
    catalogMemory.homeMixes.clear();
    catalogMemory.home.clear();
    setState(() => catalogRevision++);
  }

  /// Out of the mixes, or back to them.
  Future<void> toggleExclusion(List<MixException> items) async {
    if (items.isEmpty) return;
    if (items.every(mixExclusions.has)) {
      await mixExclusions.remove(items);
      return;
    }
    await mixExclusions.add(items);
    if (!mounted) return;
    final one = items.length == 1 ? items.single.name : '';
    Undo.offer(
      ScaffoldMessenger.maybeOf(context),
      one.isNotEmpty
          ? uiFormat(
              context,
              '$one fica fora dos mixes e rádios.',
              '$one stays out of mixes and radios.',
            )
          : uiFormat(
              context,
              '${items.length} músicas ficam fora dos mixes e rádios.',
              '${items.length} songs stay out of mixes and radios.',
            ),
      () => mixExclusions.remove(items),
    );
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

  late final playlistCovers = PlaylistCovers(
    store: widget.store,
    library: () => tracks,
    face: (artist) => ArtistPhotos.instance.photo(
      artist,
      cachedOnly: !widget.settings.visualBool('artist_photos'),
    ),
    songs: (count) => widget.settings.language == 'en'
        ? '$count ${count == 1 ? 'song' : 'songs'}'
        : '$count ${count == 1 ? 'música' : 'músicas'}',
    folder: () => folderChoice.folder == null ? null : playlistFolder,
    ready: () =>
        mounted && !loading && !importingBackup && tracks.isNotEmpty,
  );

  /// What the offline mode leaves in the pages and in the suggestions.
  late final shelf = OfflineShelf(availableOffline)
    ..addListener(() {
      if (mounted) setState(() {});
    });
  List<Track> get shownTracks => shelf.over(tracks);

  /// The month that ended, on Home for some days.
  late final homeMonth = HomeMonth(
    preferences: widget.settings.preferences,
    library: () => tracks,
    revision: () => libraryRevision,
    reviews: () {
      final choice = insightsChoice(providers);
      return (
        YearReviews(insightSources.of(choice.source, listeningInsights)),
        choice.user,
      );
    },
    onOpen: (period) {
      if (period.month case final month?) {
        insightSources.year.value = null;
        insightSources.month.value =
            '${period.year}-${'$month'.padLeft(2, '0')}';
      } else {
        insightSources.year.value = period.year;
      }
      widget.onNavigate(AppSection.insights);
    },
  );

  /// What played here with what other players registered.
  late final playHistory = PlayHistory(
    widget.store,
    library: () => [
      for (final track in tracks)
        if (!track.libraryHidden) track,
    ],
    enabled: () => providers.unifiedHistory,
    ready: () => mounted && !dataBusy && !importingBackup && !shutdownRequested,
    readers: () {
      if (!providers.integrationReadsAllowed) return const [];
      final brainz = providers.listenBrainz.user, lastfm = lastfmUser;
      return [
        if (brainz.isNotEmpty)
          OutsideReader(
            source: 'listenbrainz',
            user: brainz,
            first: (request) =>
                insightSources.brainz.firstPlay(brainz, request),
            count: (request) =>
                insightSources.brainz.countPlays(brainz, request),
            read: (from, until, request) => insightSources.brainz.readPeriod(
              brainz,
              from,
              until,
              request,
              null,
            ),
          ),
        if (lastfm.isNotEmpty &&
            providers.lastfmConnected &&
            providers.lastfmPro &&
            (providers.preferences.getBool('lastfm.recommendations') ?? true) &&
            (brainz.isEmpty || providers.dataPriority == DataSource.lastfm))
          OutsideReader(
            source: 'lastfm',
            user: lastfm,
            first: (_) async => DateTime(2005),
            read: (from, until, request) => YearReviews(
              listeningInsights,
            ).fill(lastfm, from, until, request),
          ),
      ];
    },
    accounts: () => {
      if (providers.listenBrainz.user.isNotEmpty)
        'listenbrainz': providers.listenBrainz.user,
      if (lastfmUser.isNotEmpty) 'lastfm': lastfmUser,
    },
    changed: () {
      if (!mounted) return;
      catalogMemory.played = null;
      setState(() {
        catalogRevision++;
        historyRevision++;
      });
      homeMonth.check(soon: true);
    },
  );
  String get lastfmUser =>
      (providers.preferences.getString('lastfm.profile_user') ?? '').trim();
  late final updates = UpdateWatch(
    widget.settings.preferences,
    platform: Platform.operatingSystem,
    version: () async => (await PackageInfo.fromPlatform()).version,
  );
  /// Downloads and installs it when asked (5.2.1).
  late final update = AppUpdate(
    updates,
    folder: () async => Directory(
      path.join((await getApplicationSupportDirectory()).path, 'updates'),
    ),
  );
  Timer? updateTimer;

  Future<void> installUpdate() async {
    if (!update.installsAlone) {
      final file = await update.prepared();
      final opened =
          file != null &&
          (Platform.isMacOS
              ? await revealFile(file.path)
              : await launchUrl(Uri.file(file.path)));
      if (opened) {
        update.hide();
      } else if (mounted) {
        update.fail();
      }
      return;
    }
    if (windows == null || !await update.begin(reopen: true)) return;
    await windows!.exit();
    // Closing was given up. When it was not, the installer is waiting.
    if (!shutdownRequested) await update.stay();
  }
  bool get realApp =>
      (widget.nativeIntegration || Platform.isMacOS) &&
      !widget.validation &&
      !widget.designPreview;

  void followUpdates() {
    if (!realApp || updateTimer != null || installedByStore) return;
    unawaited(updates.restore());
    unawaited(update.restore());
    // Later when it is at every opening, so that opening stays as quick.
    final wait = Duration(seconds: updates.period == 'open' ? 60 : 25);
    updateTimer = Timer(wait, () {
      unawaited(checkUpdates());
      updateTimer = Timer.periodic(
        const Duration(minutes: 30),
        (_) => unawaited(checkUpdates()),
      );
    });
  }

  Future<void> checkUpdates() async {
    // Nobody would see the notice of a hidden window.
    if (!mounted || shutdownRequested || BackgroundMode.instance.active) return;
    final release = await updates.automatic(offline: downloads.offlineOnly);
    if (release == null || !mounted || BackgroundMode.instance.active) return;
    await updates.told(release);
    if (!mounted) return;
    await update.offer(release);
  }

  Future<void> openAddress(Uri page) async {
    try {
      if (await openSystemBrowser(page)) return;
    } catch (_) {
      // Said below.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      Notice.error(
        content: const UiText('Não foi possível abrir o navegador.'),
      ),
    );
  }

  /// The news of the version, once, when the window is in front of someone
  /// who did not open the app only to play a file.
  Future<void> tellNews({required bool firstUse}) async {
    if (!realApp) return;
    final preferences = widget.settings.preferences;
    if (!await newsPending(preferences, firstUse: firstUse)) return;
    void show() {
      if (!mounted || shutdownRequested || BackgroundMode.instance.active) {
        return;
      }
      BackgroundMode.instance.removeListener(show);
      _newsListener = null;
      unawaited(
        showNews(
          context,
          preferences: preferences,
          onNotes: () => openAddress(Uri.parse(allNotes)),
        ),
      );
    }

    if (!mounted || startedWithFiles) return;
    if (startedHidden || BackgroundMode.instance.active) {
      _newsListener = show;
      BackgroundMode.instance.addListener(show);
    } else {
      show();
    }
  }

  VoidCallback? _newsListener;
  final startedHidden = WindowsIntegration.startHidden;
  final startedWithFiles = IncomingFiles.instance.waiting;

  String get uiLayoutName {
    final side = widget.settings.visualBool(
      'classic_navigation',
      fallback: false,
    );
    return widget.settings.language == 'en'
        ? (side ? 'side menu' : 'top menu')
        : (side ? 'menu lateral' : 'menu no topo');
  }

  Future<String> reportText(String version) async {
    final language = widget.settings.language;
    final view = View.of(context);
    final theme = Theme.of(context).brightness.name;
    final size = MediaQuery.sizeOf(context);
    Future<int> count(String from) async =>
        (await widget.store.database.rawQuery(
              'SELECT COUNT(*) AS n FROM $from',
            )).single['n']
            as int;
    return reportInfo(
      english: language == 'en',
      version: version,
      system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      window: (size.width.round(), size.height.round(), view.devicePixelRatio),
      songs: tracks.length,
      playlists: await count('playlists'),
      plays: await count('all_plays'),
      sources: [
        for (
          var i = await count(
            "local_sources WHERE active=1 AND id<>'legacy'",
          );
          i > 0;
          i--
        )
          (kind: 'local', available: true),
        for (final source in providers.microsoftSources)
          if (source.microsoftConnected)
            (kind: 'onedrive', available: !health.down('onedrive')),
        for (final source in providers.additional.connections)
          (
            kind: source.type,
            available:
                source.connected && !health.down('source:${source.id}'),
          ),
      ],
      offline: downloads.offlineOnly,
      theme: theme,
      layout: uiLayoutName,
      stops: UiWatch.instance.summary(english: language == 'en'),
    );
  }

  Timer? historyTimer;
  bool historyFollowed = false;

  /// The history of the services is read once, after the library is on the
  /// screen, and when the statistics are opened. What plays here is counted by
  /// itself.
  void followHistory() {
    if (widget.validation || widget.designPreview) return;
    if (historyFollowed) {
      // The library changed: plays may belong to other songs now.
      historyTimer?.cancel();
      // After the lists are drawn, and once for several changes in a row.
      historyTimer = Timer(
        const Duration(seconds: 10),
        () {
          unawaited(prepareTotals());
          unawaited(
            UiWatch.instance.during(
              'history',
              playHistory.asked == null
                  ? playHistory.update
                  : playHistory.libraryChanged,
            ),
          );
        },
      );
      return;
    }
    historyFollowed = true;
    providers.playHistory = playHistory;
    providers.favoriteTwins
      ..library = (() => tracks)
      ..onChanged = () async {
        final ids = await widget.store.favoriteIds();
        if (mounted) setState(() => favorites = ids);
      };
    BackgroundMode.instance.addListener(historyWakes);
    historyTimer = Timer(const Duration(seconds: 6), () async {
      await prepareTotals();
      if (!mounted || shutdownRequested) return;
      await preparePlaylists();
      if (!mounted || shutdownRequested) return;
      await UiWatch.instance.during('history', playHistory.update);
      if (!mounted || shutdownRequested) return;
      // After Home and Discover, with nothing else going on.
      historyTimer = Timer(const Duration(seconds: 14), () {
        if (!mounted || shutdownRequested || BackgroundMode.instance.active) {
          return;
        }
        unawaited(UiWatch.instance.during('statistics', warmStatistics));
      });
    });
  }

  /// The numbers of the Library page, ready before it opens.
  Future<void> prepareTotals() async {
    try {
      await LibraryTotals.prepare(shownTracks, ReadyLists(widget.store));
    } catch (_) {
      // The page counts them when it opens.
    }
  }

  /// The list of playlists and their covers, ready before that page opens.
  Future<void> preparePlaylists() async {
    try {
      await widget.store.preparePlaylists(
        go: () =>
            mounted && !shutdownRequested && !BackgroundMode.instance.active,
      );
    } catch (_) {
      // The page reads them when it opens.
    }
  }

  /// The report shown first, already crossed with the library.
  Future<void> warmStatistics() async {
    final source = providers.unifiedHistory && playHistory.plays > 0
        ? insightSources.all
        : insightSources.local;
    try {
      final report = await source.warm();
      if (report == null || !mounted || shutdownRequested) return;
      await ListeningInsightsPage.prepare(
        report,
        store: widget.store,
        source: source.source,
        catalog: tracks,
        catalogRevision: libraryRevision,
      );
    } catch (_) {
      // The page does it when it opens.
    }
  }

  /// The window is back from the tray.
  void historyWakes() {
    if (!mounted || BackgroundMode.instance.active) return;
    unawaited(UiWatch.instance.during('history', playHistory.wake));
  }

  Widget? cachedLibraryPage;
  String cachedLibraryPageKey = '';
  final queueScaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    widget.history
      ?..capture = capturePlace
      ..restore = restorePlace
      ..inside = backInside;
    UiWatch.instance
      ..visit(widget.section.name)
      ..start();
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
    PlaylistCovers.shared = playlistCovers..start();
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
        (_) {
          unawaited(UiWatch.instance.during('sync', runAutoSync));
          unawaited(UiWatch.instance.during('favorites', syncFavorites));
        },
      );
      // The first one some minutes after opening, when the app is at rest.
      backupTimer = Timer.periodic(
        const Duration(minutes: 4),
        (_) => unawaited(
          UiWatch.instance.during('backup', autoBackup.tick),
        ),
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
    PlaylistWorkshop.shared = workshop..recover = recoverFromBackup;
    HomeMonth.shared = homeMonth;
    MixExclusions.shared = mixExclusions
      ..onToggle = toggleExclusion
      ..addListener(exclusionsChanged);
    pastQueues = PastQueues(widget.store.database, controller, () => tracks)
      ..onKept = offerPastQueue
      ..onSave = save
      ..onSavePlaylist = (values) async {
        if (await saveSelection(values) && mounted) await reloadCatalog();
      }
      ..onShowAll = () {
        pastQueues.shown = true;
        final box =
            queueScaffoldKey.currentContext?.findRenderObject() as RenderBox?;
        if (lyricsOpen == true ||
            box == null ||
            box.size.width < 900 ||
            !widget.settings.visualBool('show_queue')) {
          showQueue();
        }
      };
    controller
      ..loudness = leveling.gain
      ..onSource = leveling.playing
      ..onLevelTag = (track, gain, peak) =>
          unawaited(leveling.tagged(track, gain, peak));
    leveling.onMeasured = (id) => unawaited(controller.levelCurrent(id));
    startHealth();
    configurePlayback();
    if (widget.nativeIntegration || Platform.isMacOS) {
      IncomingFiles.instance.listen();
    }
    unawaited(mediaCache.cleanup().catchError((Object _) {}));
    if (widget.nativeIntegration) {
      if (Platform.isWindows) {
        hotkeys = GlobalHotkeys(
          controller,
          widget.settings,
          onShow: () async => windows?.show(),
        )..start();
        taskbar = TaskbarButtons(controller, widget.settings)..start();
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
      if (WindowsIntegration.startHidden) {
        // A hidden window may draw nothing to wait for.
        Timer.run(() {
          if (mounted) unawaited(windows!.initialize());
        });
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(windows!.initialize());
        });
      }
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
      unawaited(shelf.refresh());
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
    widget.store.playlistPictures.clear();
    widget.store.playlistCollages.clear();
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
    final level = widget.settings.visualChoice('volume_level', 'off');
    leveling.enabled = level != 'off';
    unawaited(controller.configureLeveling(level));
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
    shelf.turn(offline);
    // Turned off by hand, or no longer wanted.
    if (autoOffline.active) unawaited(autoOffline.update());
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
            return LibraryDesk.shared.askTracks(
              mixTracks,
              queueFromDesk,
              IntelligentQueueWork(
                const [],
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
                return LibraryDesk.shared.askTracks(
                  mixTracks,
                  flowFromDesk,
                  SmartFlowWork(
                    const [],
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
        : track.mainArtists.first;
    if (name.isEmpty) return;
    final target = album ? AppSection.albums : AppSection.artists;
    final arrived = widget.section != target;
    widget.onNavigate(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = catalogKey.currentState;
      state?.openTrackCollection(
        track,
        album,
        preferAlbumArtist: preferAlbumArtist,
        fromPage: arrived,
      );
      if (arrived) state?.arrived = true;
    });
  }

  // Back -------------------------------------------------------------------

  int? openedPlaylist;

  final folders = FolderMemory();

  Future<List<String>> folderRoots() async => [
    for (final row in await widget.store.localSources())
      if (row['id'] case final String id
          when id != 'legacy' && !id.startsWith('files:'))
        id,
  ];

  Future<void> playlistOfFolder(String name, List<Track> values) async {
    if (values.isEmpty) return;
    if (PlaylistCovers.shared case final covers?) {
      await showNewPlaylist(
        context,
        covers: covers,
        store: widget.store,
        tracks: values,
        name: name,
      );
    } else {
      await saveSelection(values);
    }
  }

  static const hiddenFoldersKey = 'library.hidden_folders';
  HiddenFolders get hiddenFolderRules => readHiddenFolders(
    widget.settings.preferences.getString(hiddenFoldersKey) ?? '{}',
  );

  Future<void> hideFolder(
    FolderSource source,
    FolderNode folder,
    List<Track> songs,
    bool hide,
  ) async {
    final prefs = widget.settings.preferences;
    final before = prefs.getString(hiddenFoldersKey) ?? '{}';
    final ids = [for (final track in songs) track.id];
    try {
      // Files added one by one have no folder of their own.
      if (source.provider != FolderSource.files) {
        await prefs.setString(
          hiddenFoldersKey,
          writeHiddenFolders(
            withFolder(
              hiddenFolderRules,
              folderId(source, folder),
              hide: hide,
              now: DateTime.now().toUtc(),
            ),
          ),
        );
      }
      await widget.store.setLibraryHidden(ids, hide);
      await reloadTracks(ids);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        Notice.error(
          content: const UiText('Não foi possível concluir a ação da seleção.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    final name = folder.name;
    Undo.offer(
      ScaffoldMessenger.maybeOf(context),
      hide
          ? uiFormat(
              context,
              name.isEmpty
                  ? 'Pasta oculta da biblioteca.'
                  : '"$name" oculta da biblioteca. Continua em Pastas.',
              name.isEmpty
                  ? 'Folder hidden from the library.'
                  : '"$name" hidden from the library. It stays in Folders.',
            )
          : uiFormat(
              context,
              name.isEmpty
                  ? 'Pasta de volta na biblioteca.'
                  : '"$name" de volta na biblioteca.',
              name.isEmpty
                  ? 'Folder back in the library.'
                  : '"$name" back in the library.',
            ),
      () async {
        await prefs.setString(hiddenFoldersKey, before);
        await widget.store.setLibraryHidden(ids, !hide);
        if (mounted) await reloadTracks(ids);
      },
    );
  }

  /// What a sync brought into a hidden folder is hidden as the rest of it.
  Future<void> hideArrived() async {
    final ids = arrivedHidden(tracks, hiddenFolderRules);
    if (ids.isEmpty) return;
    await widget.store.setLibraryHidden(ids, true);
    // One of these that the person shows again stays so.
    final now = DateTime.now().toUtc();
    await widget.settings.preferences.setString(
      hiddenFoldersKey,
      writeHiddenFolders({
        for (final MapEntry(:key, :value) in hiddenFolderRules.entries)
          key: (hide: value.hide, since: now),
      }),
    );
    if (mounted) await reloadTracks(ids);
  }

  Widget foldersPage() => FoldersPage(
    memory: folders,
    tracks: shownTracks,
    roots: folderRoots,
    onPlay: play,
    onAction: catalogAction,
    onCreatePlaylist: playlistOfFolder,
    onHide: hideFolder,
    trackActions: trackActions,
    current: controller.playing ? controller.current?.id : null,
    names: {
      for (final source in providers.additional.connections)
        source.id: (source.label, sourceKinds[source.type] ?? source.type),
    },
  );

  static const sourceKinds = {
    'webdav': 'WebDAV',
    'jellyfin': 'Jellyfin',
    'emby': 'Emby',
    'smb': 'SMB',
    'google': 'Google Drive',
  };

  Object? capturePlace() => (
    query: globalSearch ? query : '',
    playlist: widget.section == AppSection.playlists ? openedPlaylist : null,
    catalog: catalogKey.currentState?.place,
    year: widget.section == AppSection.insights
        ? insightSources.year.value
        : null,
    folder: widget.section == AppSection.folders ? folders.path : null,
  );

  void restorePlace(Object? place) {
    if (place
        is! ({
          String query,
          int? playlist,
          CatalogPlace? catalog,
          int? year,
          List<String>? folder,
        })) {
      return;
    }
    setState(() {
      searchOpen = false;
      selectedPlaylist = place.playlist;
      if (place.query.isNotEmpty) query = place.query;
      cachedLibraryPage = null;
      insightSources.year.value = place.year;
      if (place.folder case final folder?) folders.path = folder;
    });
    final catalog = place.catalog;
    if (catalog == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) catalogKey.currentState?.openPlace(catalog);
    });
  }

  bool backInside({required bool force}) {
    if (searchOpen || globalSearch && query.isNotEmpty) {
      setState(() {
        searchOpen = false;
        query = '';
      });
      return true;
    }
    if (widget.section == AppSection.insights &&
        insightSources.year.value != null) {
      insightSources.year.value = null;
      return true;
    }
    if (widget.section == AppSection.folders) return folders.up();
    if (widget.section == AppSection.playlists) {
      if (openedPlaylist == null) return false;
      // Opened from another page: that is where it goes back to.
      if (!force && openedPlaylist == selectedPlaylist) return false;
      setState(() {
        selectedPlaylist = null;
        playlistsClosed++;
      });
      return true;
    }
    return catalogKey.currentState?.goBack(force: force) ?? false;
  }

  /// Asks the page of playlists to show all of them.
  int playlistsClosed = 0;

  Future<void> load({bool registerSources = true}) async {
    try {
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
        coverCache.clear();
        catalogRevision++;
        tracks = keepUnchanged(tracks, values);
      });
      unawaited(pastQueues.load().catchError((Object _) {}));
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
      if (mounted) {
        IncomingFiles.instance.onOpen = (paths) {
          unawaited(windows?.show());
          unawaited(windows?.log('files_opened_${paths.length}'));
          openedFiles(paths);
        };
        unawaited(
          (mixExclusions.items.isEmpty
                  ? mixExclusions.load()
                  : mixExclusions.libraryChanged())
              .catchError((Object _) {}),
        );
        prepareDiscoverAhead();
        followHistory();
        followUpdates();
        askSources();
        unawaited(tellNews(firstUse: tracks.isEmpty));
      }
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
          volume: controller.volumeToKeep,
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
        volume: controller.volumeToKeep,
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
    leveling.enabled = false;
    outputEqualizer?.suspended = true;
    localSync.cancel();
    if (historyFollowed) playHistory.stop();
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
    if (update.step == UpdateStep.scheduled) {
      await update.begin(reopen: false);
    }
  }

  void resumeAfterExit() {
    unawaited(update.stay());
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
        Notice(
          content: const UiText(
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

  Future<bool> recoverFromBackup(
    BuildContext context, {
    File? file,
    String? name,
  }) async {
    var input = file;
    DateTime? at;
    final kept = await autoBackup.kept();
    input ??= kept.firstOrNull?.file;
    if (input == null) {
      final chosen = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Backup Music Time',
            extensions: ['json', 'mtbackup'],
          ),
        ],
      );
      if (chosen == null) return false;
      input = File(chosen.path);
    }
    for (final backup in kept) {
      if (backup.file.path == input.path) at = backup.at;
    }
    at ??= await input.lastModified();
    String? password;
    if (await BackupFile.encrypted(input)) {
      if (!context.mounted) return false;
      final options = await showBackupOptions(context, passwordOnly: true);
      if (options == null) return false;
      password = options.password;
    }
    if (!context.mounted) return false;
    final source = input;
    final lists = await runBackupProgress(context, (progress) async {
      final archive = await BackupFile.read(
        source,
        password: password,
        onProgress: progress,
      );
      progress('Comparando as playlists…');
      return BackupArchive.playlistsIn(widget.store, archive);
    });
    if (!context.mounted) return false;
    final changed = await showRecoverPlaylist(
      context,
      store: widget.store,
      lists: lists,
      at: at,
      name: name,
    );
    if (changed && mounted) setState(() => catalogRevision++);
    return changed;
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
      await MixExclusions.shared?.load();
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
            extensions: audioExtensions,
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
      final values = await widget.store.loadTracks(includeCovers: false);
      final favoriteIds = await widget.store.favoriteIds();
      if (!mounted) return;
      setState(() {
        favorites = favoriteIds;
        coverCache.clear();
        catalogRevision++;
        tracks = keepUnchanged(tracks, values);
        storageError = null;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível adicionar arquivos.'),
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
      final values = await widget.store.loadTracks(includeCovers: false);
      if (mounted) {
        setState(() {
          coverCache.clear();
          catalogRevision++;
          tracks = keepUnchanged(tracks, values);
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
    // Files such as AAC do not say how long they are: the player does.
    if (session.track.duration <= Duration.zero &&
        session.duration > Duration.zero) {
      unawaited(
        widget.store
            .learnDuration(session.track.id, session.duration)
            .then((learned) async {
              if (learned && mounted) await reloadTracks([session.track.id]);
            })
            .catchError((Object _) {}),
      );
    }
    unawaited(
      widget.store
          .recordHistory(session.track.id, session.startedAt, session.listened)
          .then((_) {
            catalogMemory.played?.add(session.track.id);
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
      itemBuilder: (_) {
        PopupMenuItem<String> item(String value, IconData icon, String label) =>
            PopupMenuItem(
              value: value,
              height: 44,
              child: Row(
                children: [
                  // The menu can open from a colored card: its own color, and
                  // not the one of the card.
                  MtIcon(
                    icon,
                    size: 19,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: UiText(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
        final loved = favorites.contains(track.id);
        return [
          PopupMenuItem(
            enabled: false,
            height: 68,
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 48,
                    // A menu opens outside the page and its covers.
                    child: CatalogCoverScope(
                      cache: coverCache,
                      revision: catalogRevision,
                      child: TrackCover(
                        track: track,
                        rounded: false,
                        indicators: false,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        track.mainArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          item('play', Icons.play_arrow, 'Reproduzir agora'),
          item('next', Icons.chevron_right, 'Tocar a seguir'),
          item('queue', Icons.queue_music, 'Adicionar à fila'),
          item('playlist', Icons.playlist_add, 'Adicionar à playlist'),
          const PopupMenuDivider(),
          item('radio', Icons.graphic_eq, 'Iniciar rádio a partir deste item'),
          item('mix', Icons.auto_awesome, 'Iniciar mix a partir deste item'),
          const PopupMenuDivider(),
          if (track.album.isNotEmpty) item('album', Icons.album, 'Ir para álbum'),
          item('artist', Icons.person, 'Ir para artista'),
          if (track.localPath != null)
            item('reveal', Icons.folder_open, 'Mostrar na pasta'),
          item(
            'favorite',
            loved ? Icons.favorite : Icons.favorite_border,
            loved ? 'Remover favorito' : 'Favoritar',
          ),
          item('offline', Icons.download, 'Disponibilizar offline'),
          const PopupMenuDivider(),
          item('details', Icons.info_outline, 'Detalhes da faixa'),
          item('edit', Icons.edit, 'Editar informações'),
          if (queueIndex != null)
            item('remove', Icons.delete_outline, 'Remover da fila'),
          item(
            'mix_exclusion',
            Icons.block,
            mixExclusionLabel([MixException.song(track)]),
          ),
          item(
            track.libraryHidden ? 'unhide' : 'hide',
            track.libraryHidden ? Icons.visibility : Icons.visibility_off,
            track.libraryHidden
                ? 'Reexibir na biblioteca'
                : 'Ocultar da biblioteca',
          ),
        ];
      },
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
        case 'mix_exclusion':
          await toggleExclusion([MixException.song(track)]);
        case 'hide':
        case 'unhide':
          await widget.store.setLibraryHidden([track.id], action == 'hide');
          await reloadTracks([track.id]);
          if (action == 'hide') offerHidden([track.id]);
        case 'edit':
          if (await editCatalogMetadata(
            context,
            widget.store,
            track,
            covers: withCovers,
          )) {
            await reloadTracks([track.id]);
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
        case 'reveal':
          if (track.localPath case final file?
              when !await revealFile(file) && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              Notice.error(
                content: const UiText('O arquivo não está mais nesse lugar.'),
              ),
            );
          }
        case 'details':
          showTrackDetails(track);
        case 'remove':
          if (queueIndex != null && !controller.opening) {
            await controller.removeQueueEntry(queueIndex);
            await save();
          }
        case 'playlist':
          await addToPlaylist([track]);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          Notice.error(content: const UiText('Não foi possível concluir a ação.')),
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
                if (track.localPath != null) 'reveal': 'Mostrar na pasta',
                'details': 'Detalhes da faixa',
                'mix_exclusion': mixExclusionLabel([MixException.song(track)]),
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

  /// The covers of the library inside a window opened from here.
  Widget withCovers(Widget child) => CatalogCoverScope(
    cache: coverCache,
    revision: libraryRevision,
    child: child,
  );

  Future<void> addToPlaylist(List<Track> tracks) => showDialog<void>(
    context: context,
    builder: (_) => withCovers(
      PlaylistPicker(store: widget.store, tracks: tracks),
    ),
  );

  Future<void> showTrackDetails(Track track) async {
    final stats = await widget.store.trackListening(track.id);
    if (!mounted) return;
    void act(String action) => unawaited(performTrackAction(track, action));
    await showDialog<void>(
      context: context,
      builder: (_) => withCovers(
        TrackDetails(
          track: track,
          plays: stats.plays,
          lastPlayed: stats.last,
          offline:
              track.localPath != null ||
              catalogMemory.offline.contains(track.id),
          onPlay: () => act('play'),
          onNext: () => act('next'),
          onQueue: () => act('queue'),
          onOffline: () => act('offline'),
          onEdit: () => act('edit'),
        ),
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
      builder: (context) => MtDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 360,
          child: ListView.builder(
            itemCount: ordered.length,
            itemBuilder: (context, index) => ListTile(
              title: Text(ordered[index].title),
              subtitle: Text(ordered[index].mainArtist),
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
      unawaited(
        adding
            ? providers.exportFavorites([track])
            : providers.withdrawFavorites([track]),
      );
      final ids = await widget.store.favoriteIds();
      if (mounted) setState(() => favorites = ids);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          Notice.error(content: const UiText('Não foi possível salvar favorito.')),
        );
      }
    }
  }

  /// A list was opened over a queue that had not ended: the way back to it.
  void offerPastQueue(PastQueue queue) {
    // The mini player has no room for it; the queue stays in its list.
    if (!mounted || leaveMiniPlayer != null) return;
    final name = queue.name.isEmpty ? queue.song : queue.name;
    Undo.offer(
      ScaffoldMessenger.maybeOf(context),
      name,
      () => resumePastQueue(context, pastQueues, queue),
      action: 'Retomar',
      icon: Icons.undo,
      picture: withCovers(PastQueueCover(queues: pastQueues, queue: queue, size: 48)),
      content: PastQueueLeft(queue: queue),
    );
  }

  Future<void> playNamed(List<Track> values, int index, String title) =>
      play(values, index, title: title);

  Future<void> play(List<Track> values, int index, {String? title}) async {
    // The player reads the picture by itself, without holding the sound.
    var songs = List<Track>.of(values);
    if (shelf.here case final here? when index < songs.length) {
      // The song that was asked for stays, and says why it does not play.
      final first = songs[index];
      songs = [
        for (final (i, track) in values.indexed)
          if (i == index || here.contains(track.id)) track,
      ];
      index = songs.indexWhere((track) => identical(track, first));
    }
    await controller.playQueue(songs, index, title: title);
    await save();
  }

  /// One song, to know which it is. The queue of before stays in the recent
  /// ones. Says whether it is playing.
  Future<bool> listenTo(Track track) async {
    if (controller.current?.id == track.id) {
      await controller.toggle();
    } else {
      await play([track], 0);
    }
    return controller.current?.id == track.id && controller.playing;
  }

  /// Music from outside of the library: it plays, and nothing is added.
  Future<void> playFiles(List<String> paths, {bool queue = false}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final empty = uiFormat(
      context,
      'Nenhuma música encontrada.',
      'No music found.',
    );
    try {
      final songs = await compute(songsInside, paths);
      final found = <Track>[];
      // In blocks: the covers of a big folder do not fit in memory at once.
      for (var i = 0; i < songs.length; i += 25) {
        final block = songs.skip(i).take(25).toList();
        found.addAll(
          await widget.store.addForPlayback(
            await compute(readLocalTracks, block),
          ),
        );
        if (!mounted) return;
      }
      if (found.isEmpty) {
        messenger?.showSnackBar(Notice.error(content: UiText(empty)));
        return;
      }
      if (queue && controller.queue.isNotEmpty) {
        await controller.insertTracks(found, controller.queue.length);
        await save();
      } else {
        await play(
          found,
          0,
          title: paths.length == 1 && found.length > 1
              ? path.basename(paths.single)
              : null,
        );
      }
    } catch (_) {
      if (mounted) {
        messenger?.showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível adicionar arquivos.'),
          ),
        );
      }
    }
  }

  final _opened = <String>[];
  Timer? _openedTimer;

  /// The system opens several files one by one: the ones that come together
  /// make a single queue.
  void openedFiles(List<String> paths) {
    _opened.addAll(paths);
    _openedTimer?.cancel();
    _openedTimer = Timer(const Duration(milliseconds: 300), () {
      final all = List.of(_opened);
      _opened.clear();
      if (!mounted) return;
      final lists = all.where(playlistFile.hasMatch).toList();
      unawaited(lists.isEmpty ? playFiles(all) : playPlaylists(lists));
    });
  }

  /// Playlists from outside of the app play in the place of the queue. They
  /// are saved only when the person asks.
  Future<void> playPlaylists(List<String> files) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final found = <Track>[];
    final names = <String>[];
    var missing = 0;
    try {
      for (final file in files) {
        final list = await readPlaylistFile(widget.store, file, List.of(tracks));
        names.add(list.name);
        found.addAll(list.songs);
        missing += list.missing;
      }
      if (!mounted) return;
      if (found.isEmpty) {
        messenger?.showSnackBar(
          Notice.error(
            content: UiText(
              uiFormat(
                context,
                'Nenhuma música de ${names.join(', ')} foi encontrada.',
                'No song of ${names.join(', ')} was found.',
              ),
            ),
          ),
        );
        return;
      }
      final title = names.join(', ');
      // The notice of this playlist is the one to be read.
      await pastQueues.quietly(() => play(found, 0, title: title));
      final known = await widget.store.playlistNames();
      if (!mounted) return;
      final songs = found.length == 1
          ? uiFormat(context, '1 música', '1 song')
          : uiFormat(
              context,
              '${found.length} músicas',
              '${found.length} songs',
            );
      final lost = missing == 0
          ? ''
          : missing == 1
          ? uiFormat(context, ', 1 não encontrada', ', 1 not found')
          : uiFormat(
              context,
              ', $missing não encontradas',
              ', $missing not found',
            );
      final inApp = names.every(
        (name) => known.contains(name.trim().toLowerCase()),
      );
      messenger?.showSnackBar(
        Notice(
          icon: Icons.queue_music,
          duration: const Duration(seconds: 8),
          content: UiText('$title: $songs$lost'),
          action: inApp ? null : 'Guardar em Playlists',
          onAction: inApp
              ? null
              : () {
                  messenger.hideCurrentSnackBar();
                  unawaited(savePlaylists(files));
                },
        ),
      );
    } catch (_) {
      if (mounted) unreadablePlaylist();
    }
  }

  void unreadablePlaylist() => ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    Notice.error(
      content: UiText(
        uiFormat(
          context,
          'Não foi possível ler a playlist.',
          'The playlist could not be read.',
        ),
      ),
    ),
  );

  Future<void> savePlaylists(List<String> files) async {
    final results = await importPlaylistBatch(widget.store, [
      for (final file in files)
        PlaylistImportFile(file, () => compute(readPlaylistText, file)),
    ], List.of(tracks));
    if (!mounted) return;
    final saved = results.where((result) => result.id != null).toList();
    if (saved.isEmpty) return unreadablePlaylist();
    final names = saved.map((result) => result.name).join(', ');
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      Notice(
        content: UiText(
          uiFormat(
            context,
            '$names: em Playlists.',
            '$names: in Playlists.',
          ),
        ),
      ),
    );
  }

  void dropFiles(DraggedFiles files, DropChoice choice) {
    switch (choice) {
      case DropChoice.save:
        unawaited(savePlaylists(files.paths));
      case DropChoice.play when files.playlist:
        unawaited(playPlaylists(files.paths));
      case DropChoice.play:
        unawaited(playFiles(files.paths));
      case DropChoice.queue:
        unawaited(playFiles(files.paths, queue: true));
      case DropChoice.library:
        unawaited(addDroppedFolders(files.paths));
    }
  }

  Future<void> addDroppedFolders(List<String> folders) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final busy = uiFormat(
      context,
      'Aguarde a sincronização terminar e solte a pasta de novo.',
      'Wait for the sync to finish and drop the folder again.',
    );
    if (loading || localSync.running || providers.busy || downloads.running) {
      messenger?.showSnackBar(Notice.error(content: UiText(busy)));
      return;
    }
    final before = tracks.length;
    for (final folder in folders) {
      await syncLocalSource(folder);
      if (!mounted) return;
    }
    if (storageError != null) return;
    final n = tracks.length - before;
    messenger?.showSnackBar(
      Notice(
        content: UiText(
          mounted && n > 0
              ? uiFormat(
                  context,
                  'Pasta adicionada, com $n músicas novas.',
                  'Folder added, with $n new songs.',
                )
              : uiFormat(context, 'Pasta adicionada.', 'Folder added.'),
        ),
      ),
    );
  }

  /// Says that songs left the lists and offers to bring them back.
  void offerHidden(List<String> ids) {
    if (!mounted) return;
    Undo.offer(
      ScaffoldMessenger.maybeOf(context),
      ids.length == 1
          ? uiFormat(
              context,
              'Música escondida da biblioteca.',
              'Song hidden from the library.',
            )
          : uiFormat(
              context,
              '${ids.length} músicas escondidas da biblioteca.',
              '${ids.length} songs hidden from the library.',
            ),
      () async {
        await widget.store.setLibraryHidden(ids, false);
        if (mounted) await reloadTracks(ids);
      },
    );
  }

  bool discoverPrepared = false;
  Timer? discoverTimer, moodsTimer;

  /// Discover takes a moment to find what to show: it is ready before the
  /// first visit of the day.
  void prepareDiscoverAhead() {
    if (discoverPrepared || widget.validation || widget.designPreview) return;
    discoverPrepared = true;
    // Nothing that is open waits for them: they have the end of the line.
    moodsTimer = Timer(const Duration(seconds: 5), () async {
      if (!mounted || loading || tracks.isEmpty || shutdownRequested) return;
      try {
        await UiWatch.instance.during('moods', prepareMoods);
      } catch (_) {
        // The page works them out when it opens.
      }
    });
    discoverTimer = Timer(const Duration(seconds: 12), () async {
      if (!mounted || loading || tracks.isEmpty || shutdownRequested) return;
      if (downloads.offlineOnly) return;
      try {
        await UiWatch.instance.during(
          'discover',
          () => warmDiscover(
            widget.store,
            List.of(tracks),
            favoriteArtists: favoriteArtistKeys,
            similar: similarForDiscover,
          ),
        );
      } catch (_) {
        // The page works it out when it opens.
      }
    });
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

  /// The queue or the lyrics open beside the page; 0 when there is none.
  final sideWidth = ValueNotifier<double>(0);
  String? sideName;

  /// One panel can take the place of the other: the end of the old one must
  /// not hide the new one.
  ValueChanged<double> sidePanelWidth(String name) => (width) {
    if (!mounted || (width == 0 && sideName != name)) return;
    sideName = width == 0 ? null : name;
    sideWidth.value = width;
  };

  Widget sidePanel({bool drawer = false}) => lyricsPanel
      ? Padding(
          padding: EdgeInsets.fromLTRB(
            6,
            8,
            12,
            drawer
                ? 8 + dockRoom
                : barAttached(widget.settings)
                ? 8 + playerBarHeight(context, widget.settings)
                : 12,
          ),
          child: Material(
          key: const ValueKey('lyrics.side-panel'),
          color: Theme.of(context).cardColor,
          elevation: 8,
          shadowColor: const Color(0x2916140f),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(34),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            children: [
              Builder(
                builder: (context) => DialogHeading(
                  tone: accentTone(context),
                  size: 26,
                  title: const UiText('Letra'),
                  detail: controller.current == null
                      ? null
                      : Text(
                          controller.current!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  closeTip: 'Fechar',
                  onClose: () {
                    setState(() => lyricsOpen = false);
                    if (drawer) {
                      queueScaffoldKey.currentState?.closeEndDrawer();
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LyricsView(
                  large: true,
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
          favorite: () => favorites.contains(controller.current?.id),
          onFavorite: () async {
            final track = controller.current;
            if (track != null) await favorite(track);
          },
          onChanged: () => unawaited(save()),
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
          onBack: () {
            unawaited(Navigator.of(routeContext).maybePop());
            return true;
          },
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
    syncAll.dispose();
    discoverTimer?.cancel();
    moodsTimer?.cancel();
    historyTimer?.cancel();
    if (identical(MixExclusions.shared, mixExclusions)) {
      MixExclusions.shared = null;
      PlaylistWorkshop.shared = null;
    }
    mixExclusions.dispose();
    if (historyFollowed) {
      BackgroundMode.instance.removeListener(historyWakes);
    }
    updateTimer?.cancel();
    healthTimer?.cancel();
    health
      ..onDown = null
      ..onUp = null
      ..onAnswer = null;
    if (identical(SourceHealth.shared, health)) SourceHealth.shared = null;
    if (_newsListener case final show?) {
      BackgroundMode.instance.removeListener(show);
    }
    update.dispose();
    updates.dispose();
    _openedTimer?.cancel();
    if (historyFollowed) playHistory.dispose();
    homeMonth.dispose();
    playlistCovers.close();
    shelf.dispose();
    autoBackup.dispose();
    IncomingFiles.instance.onOpen = null;
    leveling.dispose();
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
    taskbar?.dispose();
    windows?.dispose();
    outputEqualizer?.dispose();
    pastQueues.dispose();
    controller.dispose();
    downloads.dispose();
    providers.dispose();
    health.dispose();
    localSync.dispose();
    sideWidth.dispose();
    super.dispose();
  }

  String time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  int _reading = 0;
  Future<void> reloadCatalog() async {
    _reading++;
    try {
      final values = await widget.store.loadTracks(includeCovers: false);
      if (!mounted) return;
      setState(() {
        coverCache.clear();
        catalogRevision++;
        tracks = keepUnchanged(tracks, values);
      });
      await controller.refreshMetadata(values);
    } finally {
      _reading--;
    }
    await hideArrived();
  }

  /// After a change in some songs only: the others are not read again, and
  /// what was worked out for them stays.
  Future<void> reloadTracks(Iterable<String> ids) async {
    final changed = ids.toSet();
    if (changed.isEmpty) return;
    // A whole reading in progress may have started before the change.
    if (_reading > 0 || changed.length > 5000) return reloadCatalog();
    final fresh = await widget.store.tracksOf(changed);
    if (!mounted) return;
    final next = _reading > 0 ? null : replaceTracks(tracks, changed, fresh);
    if (next == null) return reloadCatalog();
    setState(() {
      coverCache.clear();
      final upToDate = catalogMemory.catalogRevision == libraryRevision;
      catalogRevision++;
      if (upToDate) catalogMemory.catalogRevision = libraryRevision;
      tracks = next;
    });
    await controller.refreshMetadata(fresh);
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

  List<Track> searchTracks() =>
      shownTracks.where((t) => !t.libraryHidden).toList();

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

  static const filteredSections = {
    AppSection.home,
    AppSection.songs,
    AppSection.years,
    AppSection.genres,
    AppSection.artists,
    AppSection.albums,
    AppSection.favorites,
  };

  Widget pageFilters() => IconButton(
    key: const ValueKey('navigation.filters'),
    tooltip: ui(context, 'Filtros da página'),
    icon: filterIcon(),
    onPressed: () => catalogKey.currentState?.editFilters(),
  );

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

  /// The search over the page, which stays as it was underneath.
  bool searchPage = false;
  void openSearch() => setState(() => searchPage = true);
  void closeSearch() => setState(() => searchPage = false);

  Widget overPage(Widget page) => topBar
      ? Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: searchPage,
              child: TickerMode(
                enabled: !searchPage,
                child: ExcludeFocus(excluding: searchPage, child: page),
              ),
            ),
            if (searchPage)
              BelowTopBar(
                child: SearchPage(
                  recent: widget.settings.visualList(
                    'recent_searches',
                    const [],
                  ),
                  onNavigate: widget.onNavigate,
                  onClose: closeSearch,
                  onSubmitted: rememberSearch,
                  results: (text) => GlobalLibrarySearch(
                    tracks: searchTracks(),
                    query: text,
                    store: widget.store,
                    revision: catalogRevision,
                    trackActions: trackActions,
                    photos: widget.settings.visualBool('artist_photos'),
                    playing: controller.playing ? controller.current?.id : null,
                    onAddToPlaylist: addToPlaylist,
                    onPlay: (values, index) {
                      rememberSearch(text);
                      play(values, index);
                    },
                    onOpen: (type, group) {
                      rememberSearch(text);
                      closeSearch();
                      openSearchResult(type, group);
                    },
                    onPlaylist: (id) {
                      rememberSearch(text);
                      closeSearch();
                      setState(() => selectedPlaylist = id);
                      widget.onNavigate(AppSection.playlists);
                    },
                  ),
                ),
              ),
          ],
        )
      : page;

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
    widget.history?.hold(widget.section);
    setState(() => query = '');
    widget.onNavigate(
      type == 'albums'
          ? AppSection.albums
          : {'artists', 'albumArtists'}.contains(type)
          ? AppSection.artists
          : AppSection.songs,
    );
    widget.history?.release();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = catalogKey.currentState;
      state?.groupHistory.clear();
      state?.openGroup(group, type: type);
      state?.groupHistory.clear();
      state?.arrived = true;
    });
  }

  @override
  void didUpdateWidget(covariant LibraryScreen old) {
    super.didUpdateWidget(old);
    UiWatch.instance.visit(widget.section.name);
    if (historyFollowed &&
        widget.section == AppSection.insights &&
        old.section != AppSection.insights) {
      unawaited(playHistory.visit());
    }
    if (widget.section != AppSection.settings) {
      settingsDestination = null;
      settingsSection = '';
    }
    if (old.navigationReset != widget.navigationReset) {
      searchOpen = false;
      searchPage = false;
      settingsDestination = null;
      settingsSection = '';
      sectionQueries[old.section] = query;
      query = old.section == widget.section
          ? ''
          : sectionQueries[widget.section] ?? '';
      selectedPlaylist = null;
      cachedLibraryPage = null;
      folders.path = const [];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        insightSources.year.value = null;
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
  late final workshop = PlaylistWorkshop(
    store: widget.store,
    library: () => tracks,
    favorites: () => favorites,
    templates: artistRankings,
    similarity: artistSimilarity,
    offline: () => widget.settings.visualBool('offline_only', fallback: false),
    unusable: () async {
      final only = widget.settings.visualBool('offline_only', fallback: false);
      if (!only && health.outages.isEmpty) {
        return {
          for (final track in tracks)
            if (!track.available) track.id,
        };
      }
      final here = await availableOffline();
      return {
        for (final track in tracks)
          if (!here.contains(track.id) &&
              (only || !track.available || health.trackDown(track)))
            track.id,
      };
    },
    here: availableOffline,
    listening: (recipe) {
      final choice = insightsChoice(
        providers,
        recipe.source.isEmpty ? null : recipe.source,
      );
      return insightSources
          .of(choice.source, listeningInsights)
          .ofPeriod(
            user: choice.user,
            period: recipe.period,
            days: recipe.days,
            offline: widget.settings.visualBool(
              'offline_only',
              fallback: false,
            ),
          );
    },
    firstDay: (source) => insightSources
        .of(
          insightsChoice(providers, source.isEmpty ? null : source).source,
          listeningInsights,
        )
        .firstDay(),
  );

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

  /// What orders the songs of a radio: the rankings of its artists, what was
  /// heard here and the favorites.
  Future<RadioKnown> radioKnown(List<String> artists, bool offline) async => (
    rankings: await artistRankings.topTitlesOf(artists, offline: offline),
    stats: await widget.store.listeningStats(),
    favorites: favorites,
  );
  late final artistSimilarity = ArtistSimilarity(
    widget.store,
    providers.lastfm,
    community: providers.community,
  );
  /// Favorite artists by [artistNameKey].
  Set<String> get favoriteArtistKeys =>
      widget.settings.favoriteArtists.keys.toSet();

  Future<List<String>> similarForDiscover(String artist) =>
      artistSimilarity.names(
        artist,
        offline: widget.settings.visualBool('offline_only', fallback: false),
      );

  /// "Make a playlist" with a mood of Discover already chosen.
  Future<void> openMood(String mood) async {
    final id = await showGeneratePlaylist(
      context,
      workshop: workshop,
      recipe: PlaylistWorkshop.momentRecipe(mood),
      onPlay: (tracks, name) => playNamed(tracks, 0, name),
    );
    if (id == null || !mounted) return;
    setState(() => selectedPlaylist = id);
    widget.onNavigate(AppSection.playlists);
  }

  /// The moods being prepared, and whether Discover already waits for them.
  Future<List<MoodPick>>? momentsJob;
  bool momentsWanted = false;

  Future<List<MoodPick>> moments({required int seed, bool wider = false}) {
    final job = momentsJob;
    if (wider || job == null) return workshop.moments(seed: seed, wider: wider);
    momentsWanted = true;
    LibraryDesk.shared.hurry(PlaylistWorkshop.moodsName);
    return job;
  }

  /// The moods of now, ready before Discover opens.
  Future<void> prepareMoods() async {
    final memory = MomentMemory(widget.store), now = DateTime.now();
    final songs = tracks.where((track) => !track.libraryHidden).length;
    if (memory.peek(now, songs) != null) return;
    final seed = MomentMemory.seed();
    final found = await (momentsJob ??= workshop
        .moments(seed: seed, ahead: () => !momentsWanted)
        .whenComplete(() => momentsJob = null));
    // Discover may have been opened in the meantime.
    if (!mounted || memory.peek(now, songs) != null) return;
    memory.save(now, songs, found);
    if (workshop.offline()) return;
    final more = await workshop.moments(seed: seed, wider: true);
    if (mounted && identical(memory.peek(now, songs), found)) {
      memory.save(now, songs, widerMoods(found, more));
    }
  }

  /// "Made for you" for Discover: the mixes Home shows or, when it was
  /// not opened yet, new ones that Home will then show too.
  Future<Map<String, List<Track>>> madeForDiscover({bool fresh = false}) async {
    final kept = catalogMemory.homeMixes;
    if (fresh) {
      kept.clear();
      catalogMemory.home.clear();
    }
    final here = shelf.here;
    var mixes = kept.entries
        .where(
          (e) =>
              e.value.mixes.isNotEmpty &&
              // The ones of before the offline mode have other songs.
              (here == null ||
                  e.value.mixes.values.every(
                    (list) => list.every((track) => here.contains(track.id)),
                  )),
        )
        .firstOrNull
        ?.value
        .mixes;
    if (mixes == null) {
      final settings = widget.settings;
      final offline = await availableOffline();
      final only = settings.visualBool('offline_only', fallback: false);
      final values = [
        for (final track in mixTracks)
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
      mixes = (await homeInBackground(work, {'mixes'})).mixes;
      kept[discoverMixesKey] = (
        lists: const {},
        mixes: mixes,
        explore: const [],
        albums: const [],
        collections: const {},
      );
    }
    if (fresh) MixOrder.renew();
    return orderedHomeMixes(mixes, widget.settings, page: 'discover');
  }

  Future<List<Track>> Function(String)? get topMixes =>
      ownTopMixes(downloads.remote, widget.store, shownTracks);

  Future<void> openArtistSelection(
    String artist,
    bool radio,
    List<Track> candidates,
    String action,
  ) async {
    final offline = await availableOffline();
    final only = widget.settings.visualBool('offline_only', fallback: false);
    final eligible = eligibleArtistTracks(
      mixTracksOf(artist),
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
      known: radioKnown,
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
        mixTracks,
        available,
        offlineOnly: widget.settings.visualBool(
          'offline_only',
          fallback: false,
        ),
      );
      var artist = radio
          ? (seeds.length == 1
                ? seeds.first.mainArtists.firstOrNull ?? ''
                : navigationArtistName(seeds.first))
          : mixSeedArtist(seeds);
      if (!radio && artist.isEmpty) {
        final names = seeds.expand((t) => t.artistNames).toSet().toList()
          ..sort();
        if (!mounted || names.isEmpty) return;
        final chosen = await showDialog<String>(
          context: context,
          builder: (context) => MtChoices(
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
        known: radioKnown,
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
      await (values.isEmpty
          ? reloadCatalog()
          : reloadTracks([for (final t in values) t.id]));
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
          await reloadTracks([for (final t in values) t.id]);
          if (action == 'hide') offerHidden([for (final t in values) t.id]);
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
          } else {
            unawaited(providers.withdrawFavorites(values));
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
          await addToPlaylist(values);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível concluir a ação da seleção.'),
          ),
        );
      }
    }
  }

  Future<bool> saveSelection(List<Track> values) async {
    if (PlaylistCovers.shared case final covers?) {
      return await showNewPlaylist(
            context,
            covers: covers,
            store: widget.store,
            tracks: values,
          ) !=
          null;
    }
    final input = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => MtDialog(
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
      if (!mounted) return false;
      return await savePlaylist(context, widget.store, name, [
            for (final track in values) track.id,
          ]) !=
          null;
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

  void openScrobblers() => unawaited(
    showScrobblers(
      context,
      providers: providers,
      offline: downloads.offlineOnly,
      onSettings: () => openSettings(SettingsCategory.integrations),
    ),
  );

  /// A subject of Settings, from the place that is about it.
  void openSettings(SettingsCategory category, [String section = '']) {
    widget.onNavigate(AppSection.settings);
    setState(() {
      settingsDestination = category;
      settingsSection = section;
    });
  }

  PlayerBar reviewPlayerBar({VoidCallback? onFavoriteChanged}) => PlayerBar(
    onQueueEdited: save,
    availability: TrackAvailabilityButton(
      track: controller.current,
      downloads: downloads,
      small: true,
    ),
    scrobblersConnected: anyScrobbler(providers),
    onScrobblers: openScrobblers,
    lyricsActive: lyricsInPage ? pageLyrics : lyricsActive,
    queueActive:
        widget.settings.visualBool('show_queue', fallback: false) &&
        !lyricsPanel,
    scrobbling: scrobbling(providers) && !downloads.offlineOnly,
    scrobblerStatus: providers.lastfmStatusError
        ? 'Scrobblers: precisa reconectar'
        : downloads.offlineOnly
        ? 'Scrobblers: modo offline'
        : scrobbling(providers)
        ? 'Scrobblers: enviando'
        : 'Scrobblers: envio desligado',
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
        Positioned(
          left: 24,
          right: 24,
          bottom: dockRoom,
          child: UpdateNotice(
            update: update,
            onInstall: () => unawaited(installUpdate()),
            onPage: (page) => unawaited(openAddress(page)),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 4,
          child: TopWaitLine(),
        ),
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
      child: PastQueuesScope(queues: pastQueues, child: CatalogCoverScope(
        cache: coverCache,
        revision: libraryRevision,
        child: DropOverlay(
          files: IncomingFiles.instance,
          onChoice: dropFiles,
          child: PlaybackShortcuts(controller: controller, onBack: widget.onBack, onSettings: () => widget.onNavigate(AppSection.settings), child: NavigationKeys(onNavigate: widget.onNavigate, child: playbackSurface(
          besideMenu(dockLayout(
            Scaffold(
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
                          scrolledUnderElevation: 0,
                          backgroundColor: Colors.transparent,
                          surfaceTintColor: Colors.transparent,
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
                            if (!topBar)
                              OnStage(
                                stage: stage,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (filteredSections.contains(
                                      widget.section,
                                    ))
                                      pageFilters(),
                                    if (widget.nativeIntegration ||
                                        widget.designPreview)
                                      const WindowControls(divided: true)
                                    else
                                      const SizedBox(width: 20),
                                  ],
                                ),
                              ),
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
                          centerTitle: false,
                          titleSpacing: topBar
                              ? 0
                              : widget.onMenu == null
                              ? 24
                              : 4,
                          title: widget.topNav != null
                              ? dragWindow(LayoutBuilder(
                                  key: const ValueKey('search.global.container'),
                                  builder: (context, box) {
                                    final w = box.maxWidth;
                                    final search = w >= 1100 ? 300.0 : 220.0;
                                    final navWidth = (w - 2 * (search + 40))
                                        .clamp(320.0, 900.0);
                                    final corner =
                                        widget.nativeIntegration ||
                                        widget.designPreview;
                                    return Padding(
                                      // The window buttons touch the corner.
                                      padding: EdgeInsets.only(
                                        left: 20,
                                        right: corner ? 0 : 20,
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
                                            // Half of the margin that only
                                            // the left side has.
                                            child: Transform.translate(
                                              offset: Offset(
                                                corner ? -10 : 0,
                                                0,
                                              ),
                                              child: Center(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                // Search sits right beside
                                                // the navigation pill.
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    KeyRegion(
                                                      area: KeyArea.menu,
                                                      child: widget.topNav!,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    SearchButton(
                                                      onOpen: openSearch,
                                                    ),
                                                  ],
                                                ),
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
                                                  if (filteredSections
                                                      .contains(widget.section))
                                                    pageFilters(),
                                                  if (widget.settings
                                                      .visualBool(
                                                        'offline_only',
                                                        fallback: false,
                                                      ))
                                                    offlineMark(
                                                      MediaQuery.sizeOf(
                                                            context,
                                                          ).width >=
                                                          1240,
                                                    ),
                                                  if (widget.topTrailing !=
                                                      null)
                                                    widget.topTrailing!,
                                                  if (corner)
                                                    const WindowControls(
                                                      divided: true,
                                                      height: 72,
                                                    ),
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
                                  constraints: const BoxConstraints(
                                    maxWidth: 520,
                                  ),
                                  child: searchField(),
                                ),
                          leading: widget.onMenu == null
                              ? null
                              : OnStage(
                                  stage: stage,
                                  child: IconButton(
                                    tooltip: ui(context, 'Menu'),
                                    icon: const MtIcon(Icons.menu),
                                    onPressed: widget.onMenu,
                                  ),
                                ),
                        ),
                        body: pageFrame(KeyRegion(area: KeyArea.page, child: SafeArea(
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
                                              Expanded(
                                                child: overPage(underTopBar(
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
                                                                if (shelf.here?.contains(row['id']) ?? true)
                                                                  widget.store
                                                                    .trackFromRow(
                                                                      row,
                                                                    ),
                                                            ],
                                                            onPlay: play,
                                                            trackActions: trackActions,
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
                                                            tracks: shownTracks,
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
                                                            onSettings: () =>
                                                                openSettings(
                                                                  SettingsCategory
                                                                      .interface,
                                                                  'Tocando agora',
                                                                ),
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
                                                            offlineIds: shelf.here,
                                                            folder:
                                                                playlistFolder,
                                                            key: ValueKey(
                                                              'playlists.root.${widget.navigationReset}',
                                                            ),
                                                            onChanged:
                                                                markCatalogDirty,
                                                            initialPlaylist:
                                                                selectedPlaylist,
                                                            closed:
                                                                playlistsClosed,
                                                            onOpened: (id) =>
                                                                openedPlaylist =
                                                                    id,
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
                                                            onListen: listenTo,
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
                                                            tracks: shownTracks,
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
                                                            onAction: catalogAction,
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
                                                            moods: moments,
                                                            onMood: openMood,
                                                            player: controller,
                                                            playing: () => (
                                                              controller
                                                                  .queueTitle,
                                                              controller.playing,
                                                            ),
                                                            onToggle:
                                                                controller
                                                                    .toggle,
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
                                                        AppSection.folders =>
                                                          foldersPage(),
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
                                                          initialSection:
                                                              settingsSection,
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
                                                          syncAll: SyncAllPanel(
                                                            sync: syncAll,
                                                            canStart: () =>
                                                                !loading &&
                                                                !autoSync
                                                                    .running &&
                                                                !localSync
                                                                    .running &&
                                                                !providers
                                                                    .anyMicrosoftBusy &&
                                                                !providers
                                                                    .anyMicrosoftLoginPending &&
                                                                providers
                                                                    .additional
                                                                    .busy
                                                                    .isEmpty &&
                                                                !downloads
                                                                    .running,
                                                            last: () =>
                                                                DateTime.tryParse(
                                                                  widget
                                                                          .settings
                                                                          .preferences
                                                                          .getString(
                                                                            AutoSync
                                                                                .lastKey,
                                                                          ) ??
                                                                      '',
                                                                ),
                                                          ),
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
                                                          updates: updates,
                                                          update: update,
                                                          onInstall: installUpdate,
                                                          report: reportText,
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
                                                      })),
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
                                            onWidth: sidePanelWidth(
                                              lyricsPanel ? 'lyrics' : 'queue',
                                            ),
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
                                                // Down to the bottom of the
                                                // window, with the player
                                                // beside it, or above a bar
                                                // that takes the whole width.
                                                child: DockInset(
                                                  value:
                                                      barAttached(
                                                        widget.settings,
                                                      )
                                                      ? playerBarHeight(
                                                          context,
                                                          widget.settings,
                                                        )
                                                      : 4,
                                                  child: sidePanel(),
                                                ),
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
                        ))),
                      ),
            KeyRegion(area: KeyArea.player, child: reviewPlayerBar()),
          )),
        )))),
      )),
    ),
  );

  /// Sections that scroll under the top bar: they leave its room themselves.
  /// The others are placed below it.
  Widget underTopBar(Widget page) {
    if (!topBar) return page;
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
          AppSection.folders,
          AppSection.downloads,
          AppSection.history,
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

  /// The side menu takes the whole height; the page and the player are beside
  /// it.
  Widget besideMenu(Widget content) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.sidebar case final menu?)
        KeyRegion(area: KeyArea.menu, child: menu),
      Expanded(child: content),
    ],
  );

  /// Room for the player at the end of the page: the usual one, or more under
  /// the taller bars.
  double get dockRoom =>
      max(dockClearance, playerBarHeight(context, widget.settings) + 16);

  /// The player floats over the page, which scrolls under it.
  Widget dockLayout(Widget content, Widget bar) {
    // The page runs to the bottom of the window and scrolls under the bar;
    // scrolling pages leave its room as padding at their end.
    return Stack(
      children: [
        Positioned.fill(
          child: DockInset(
            value: dockRoom,
            child: content,
          ),
        ),
        // A floating player takes the width that the queue and the lyrics
        // leave; one held to the sides keeps the whole width under them.
        ValueListenableBuilder(
          valueListenable: sideWidth,
          builder: (context, side, _) {
            final beside = barAttached(widget.settings) ? 0.0 : side;
            return Positioned(
              left: 0,
              right: beside,
              bottom: 0,
              child: BarRoom(beside: beside > 0, child: bar),
            );
          },
        ),
      ],
    );
  }
}

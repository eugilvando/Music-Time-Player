import 'dart:async';

import 'package:flutter/material.dart';

import '../design_icon.dart';
import '../navigation.dart';
import '../settings_dialog.dart' show SettingsCategory;
import '../ui_language.dart';
import 'mobile_browse.dart';
import 'mobile_catalog.dart';
import 'mobile_host.dart';
import 'mobile_nav.dart';
import 'mobile_pages.dart';
import 'mobile_player.dart';
import 'mobile_sheets.dart';
import 'mobile_style.dart';

const _filtered = {
  AppSection.songs,
  AppSection.years,
  AppSection.genres,
  AppSection.artists,
  AppSection.albums,
  AppSection.favorites,
};

/// The phone interface: one screen at a time, with the mini player and four
/// tabs at the bottom.
class MobileShell extends StatefulWidget {
  const MobileShell({
    super.key,
    required this.host,
    required this.section,
    required this.navigationReset,
    this.settingsCategory,
    this.closeCatalogGroup,
  });
  final MobileHost host;
  final AppSection section;
  final int navigationReset;

  /// The settings page requested by an existing screen.
  final SettingsCategory? settingsCategory;

  /// Goes one level up inside the catalogue page, when there is one.
  final bool Function()? closeCatalogGroup;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  late final navigator = MobileNavigator(widget.section);
  late final catalog = MobileCatalog(host);
  MobileHost get host => widget.host;

  @override
  void initState() {
    super.initState();
    navigator.addListener(changed);
    catalog.addListener(changed);
    host.downloads.addListener(downloaded);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) catalog.refresh();
    });
  }

  Timer? availability;
  /// Rebuilding a large catalogue waits until the downloads are quiet.
  void downloaded() {
    availability?.cancel();
    availability = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (host.downloads.running) {
        downloaded();
      } else {
        catalog.retry();
      }
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant MobileShell old) {
    super.didUpdateWidget(old);
    navigator.sync(
      widget.section,
      old.section,
      category: widget.settingsCategory,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) catalog.refresh();
    });
  }

  @override
  void dispose() {
    availability?.cancel();
    host.downloads.removeListener(downloaded);
    navigator.dispose();
    catalog.dispose();
    super.dispose();
  }

  /// Keeps the application section in step with the visible screen. Screens
  /// without a section of their own count as the library.
  void follow() => host.showSection(
    navigator.current.appSection ?? AppSection.library,
    category: navigator.current.category,
  );

  void push(MobileRoute route) {
    navigator.push(route);
    follow();
  }

  void tab(MobileView view) {
    navigator.reset(MobileRoute(view));
    follow();
  }

  void back() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (navigator.current.view == MobileView.section &&
        (widget.closeCatalogGroup?.call() ?? false)) {
      return;
    }
    navigator.pop();
    follow();
  }

  void openPlayer() => push(const MobileRoute(MobileView.player));
  void openOffline() => push(const MobileRoute(MobileView.offline));
  void openEqualizer() => push(const MobileRoute(MobileView.equalizer));
  void openAlbum(String seed) =>
      push(MobileRoute(MobileView.album, seed: seed));
  void openCategory(SettingsCategory category) =>
      push(MobileRoute(MobileView.settingsPage, category: category));
  void openSection(AppSection section) {
    navigator.push(MobileRoute.forSection(section));
    host.openCatalog(section);
  }

  MobileView get tabOf {
    for (final route in navigator.stack.reversed) {
      switch (route.view) {
        case MobileView.home ||
            MobileView.library ||
            MobileView.search ||
            MobileView.settings:
          return route.view;
        case MobileView.settingsPage:
          return MobileView.settings;
        default:
          continue;
      }
    }
    return MobileView.home;
  }

  String title(BuildContext context) => switch (navigator.current.view) {
    MobileView.home => 'Music Time',
    MobileView.library => ui(context, 'Biblioteca'),
    MobileView.search => ui(context, 'Buscar'),
    MobileView.settings || MobileView.settingsPage => ui(context, 'Ajustes'),
    MobileView.section => ui(context, navigator.current.section!.label),
    MobileView.album => ui(context, 'Álbum'),
    MobileView.offline => ui(context, 'Offline'),
    MobileView.equalizer => ui(context, 'Equalizador'),
    MobileView.player => ui(context, 'Tocando agora'),
  };

  Widget body(MobileRoute route) => switch (route.view) {
    MobileView.home => MobileHome(
      host: host,
      catalog: catalog,
      openPlayer: openPlayer,
      openAlbum: openAlbum,
    ),
    MobileView.library => MobileLibrary(
      host: host,
      catalog: catalog,
      openCategory: openSection,
      openAlbum: openAlbum,
    ),
    MobileView.search => MobileSearch(
      host: host,
      catalog: catalog,
      openAlbum: openAlbum,
      openEqualizer: openEqualizer,
    ),
    MobileView.settings => MobileSettingsMenu(
      openCategory: openCategory,
      openOffline: openOffline,
      openEqualizer: openEqualizer,
    ),
    // The existing page follows the section; wait until both agree.
    MobileView.section || MobileView.settingsPage =>
      route.appSection == widget.section
          ? host.sectionPage()
          : const SizedBox.shrink(),
    MobileView.album => MobileAlbum(
      host: host,
      catalog: catalog,
      seed: route.seed!,
      openAlbum: openAlbum,
      openEqualizer: openEqualizer,
    ),
    MobileView.offline => MobileOffline(
      host: host,
      openCategory: openCategory,
    ),
    MobileView.equalizer => MobileEqualizer(
      host: host,
      openCategory: openCategory,
    ),
    MobileView.player => MobilePlayer(
      host: host,
      catalog: catalog,
      close: back,
      openAlbum: openAlbum,
      openEqualizer: openEqualizer,
    ),
  };

  Widget header(BuildContext context, MobileRoute route) {
    final root = {
      MobileView.home,
      MobileView.library,
      MobileView.search,
      MobileView.settings,
    }.contains(route.view);
    final offline = host.settings.visualBool('offline_only', fallback: false);
    return Padding(
      padding: EdgeInsets.fromLTRB(root ? 20 : 8, 8, 8, 8),
      child: Row(
        children: [
          if (!root)
            MobileIcon(icon: Icons.arrow_back, label: 'Voltar', onPressed: back),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mobileTitle(context, 26),
              ),
            ),
          ),
          if (route.view == MobileView.section &&
              _filtered.contains(route.section))
            MobileIcon(
              icon: Icons.filter_alt,
              label: 'Filtros da página',
              onPressed: host.openFilters,
            ),
          if (route.view != MobileView.offline)
            MobileIcon(
              icon: offline ? Icons.offline_pin : Icons.download,
              label: 'Offline e downloads',
              selected: offline,
              onPressed: openOffline,
            ),
        ],
      ),
    );
  }

  Widget miniPlayer(BuildContext context) {
    final player = host.player;
    final track = player.current!;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        key: const ValueKey('mobile.mini'),
        color: mobileTint(context, .08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.primary.withValues(alpha: .22)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: openPlayer,
                  child: Row(
                    children: [
                      MobileCover(
                        track: track,
                        covers: host.covers,
                        revision: host.revision,
                        size: 44,
                        radius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: MobileLabel(track.title, track.artist),
                      ),
                    ],
                  ),
                ),
              ),
              MobileIcon(
                icon: Icons.queue_music,
                label: 'Fila',
                onPressed: () => showQueueSheet(context, host),
              ),
              IconButton.filled(
                key: const ValueKey('mobile.mini.toggle'),
                tooltip: ui(
                  context,
                  player.playing ? 'Pausar' : 'Reproduzir',
                ),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => unawaited(player.toggle()),
                icon: MtIcon(
                  player.playing ? Icons.pause : Icons.play_arrow,
                  color: scheme.onPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget tabs(BuildContext context) {
    const values = [
      (MobileView.home, Icons.home, 'Início'),
      (MobileView.library, Icons.library_music, 'Biblioteca'),
      (MobileView.search, Icons.search, 'Buscar'),
      (MobileView.settings, Icons.settings, 'Ajustes'),
    ];
    return NavigationBar(
      key: const ValueKey('mobile.tabs'),
      selectedIndex: values.indexWhere((v) => v.$1 == tabOf),
      onDestinationSelected: (i) {
        FocusManager.instance.primaryFocus?.unfocus();
        tab(values[i].$1);
      },
      destinations: [
        for (final (view, icon, label) in values)
          NavigationDestination(
            key: ValueKey('mobile.tab.${view.name}'),
            icon: MtIcon(icon),
            label: ui(context, label),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final route = navigator.current;
    final connection = host.providers.microsoftSources
        .where((p) => p.pendingMicrosoftCode != null)
        .firstOrNull;
    final setup =
        route.view == MobileView.home && !host.loading && host.tracks.isEmpty;
    final player = route.view == MobileView.player;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: mobileTheme(context),
      child: PopScope(
        canPop: !navigator.canPop && connection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (connection != null) {
          connection.cancelMicrosoftLogin();
        } else {
          back();
        }
      },
      child: Scaffold(
        body: Builder(builder: (context) => Stack(
          children: [
            // The page stays mounted while the sign-in code covers it.
            Offstage(
              offstage: connection != null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!player && !setup) header(context, route),
                  for (final message in host.errors)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      child: UiText(
                        message,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Expanded(
                    child: setup
                        ? MobileSetup(
                            host: host,
                            connectOneDrive: () =>
                                openCategory(SettingsCategory.onedrive),
                          )
                        : KeyedSubtree(
                            key: ValueKey(
                              'mobile.${route.view.name}.${route.section?.name}.${route.category?.name}.${route.seed}',
                            ),
                            child: body(route),
                          ),
                  ),
                  if (!player && !setup && !keyboard) ...[
                    if (host.player.current != null) miniPlayer(context),
                    const SizedBox(height: 4),
                    tabs(context),
                  ],
                ],
              ),
            ),
            if (connection != null) MobileCode(connection: connection),
          ],
        )),
      ),
      ),
    );
  }
}

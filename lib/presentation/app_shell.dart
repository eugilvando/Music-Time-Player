import 'vivid_dialog.dart';
import 'design_icon.dart';
import 'media_card_size.dart';
import 'ui_language.dart';

import 'package:flutter/material.dart';

import 'library_screen.dart';
import 'navigation.dart';
import 'side_nav.dart';
import 'top_nav.dart';
import '../settings/sidebar_layout.dart';
import '../settings/app_settings.dart';
import '../persistence/library_store.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.settings,
    required this.store,
    this.nativeIntegration = false,
    this.validation = false,
    this.designPreview = false,
    this.smokeAudio,
    this.startupNotice,
  });
  final AppSettings settings;
  final LibraryStore store;
  final bool nativeIntegration, validation;
  final bool designPreview;
  final String? smokeAudio, startupNotice;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection selected = AppSection.home;
  final libraryKey = GlobalKey();
  int navigationReset = 0;
  final scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    if (widget.validation) selected = AppSection.nowPlaying;
    if (widget.startupNotice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            Notice(
              content: Text(widget.startupNotice!),
              duration: const Duration(seconds: 12),
            ),
          );
        }
      });
    }
  }

  void goHome() {
    setState(() {
      selected = AppSection.home;
      navigationReset++;
    });
    scaffoldKey.currentState?.closeDrawer();
  }

  /// Sections for the top bar: the downloads tab is always offered with the
  /// library group, as in the design.
  List<AppSection> topSections() {
    final list = visibleSections();
    final inLibrary = list.any(libraryGroup.contains) ||
        list.contains(AppSection.library);
    return [
      ...list,
      if (inLibrary && !list.contains(AppSection.downloads))
        AppSection.downloads,
    ];
  }

  List<NavGroup> menuGroups() => navGroups(
    widget.settings.preferences.getStringList('visual.$navGroupsKey'),
  );

  List<AppSection> visibleSections() {
    final enabled = widget.settings.visualList('sidebar_items', sidebarItems);
    return sidebarOrder(
          widget.settings.visualList('sidebar_order', sidebarItems),
        )
        .where(enabled.contains)
        .map((id) => AppSection.values.firstWhere((s) => s.name == id))
        .toList();
  }

  Widget sidebar({required bool drawer, bool compact = false}) => SideNav(
    groups: sideGroups(
      visibleSections(),
      groups: widget.settings.preferences.getStringList('visual.$navGroupsKey'),
      order: widget.settings.preferences.getStringList('visual.sidebar_order'),
    ),
    selected: selected,
    compact: compact,
    fontSize: widget.settings.visualNumber('font_navigation', 14),
    fontFamily: widget.settings.secondaryFont,
    onHome: goHome,
    onCollapse: drawer
        ? null
        : () => widget.settings.updateVisual('sidebar_collapsed', !compact),
    onSelect: (section) {
      setState(() {
        selected = section;
        navigationReset++;
      });
      if (drawer) scaffoldKey.currentState?.closeDrawer();
    },
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.settings,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final classic = widget.settings.visualBool(
          'classic_navigation',
          fallback: false,
        );
        final topNav = !classic;
        final collapsed = widget.settings.visualBool(
          'sidebar_collapsed',
          fallback: false,
        );
        return Scaffold(
          key: scaffoldKey,
          drawer: desktop || topNav
              ? null
              : Drawer(
                  width: SideNav.width + 2 * SideNav.margin,
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(SideNav.margin),
                      child: sidebar(drawer: true),
                    ),
                  ),
                ),
          body: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: MediaCardSizeScope.wrap(
                        widget.settings,
                        LibraryScreen(
                          key: libraryKey,
                          section: selected,
                          navigationReset: navigationReset,
                          onMenu: topNav || desktop
                              ? null
                              : () => scaffoldKey.currentState?.openDrawer(),
                          onNavigate: (section) =>
                              setState(() => selected = section),
                          settings: widget.settings,
                          store: widget.store,
                          nativeIntegration: widget.nativeIntegration,
                          validation: widget.validation,
                          designPreview: widget.designPreview,
                          topNav: topNav
                              ? TopNav(
                                  groups: menuGroups(),
                                  sections: topSections()
                                      .where((s) => s != AppSection.settings)
                                      .toList(),
                                  selected: selected,
                                  fontSize: widget.settings.visualNumber(
                                    'font_navigation',
                                    14,
                                  ),
                                  fontFamily: widget.settings.secondaryFont,
                                  maxWidth: (constraints.maxWidth - 680).clamp(320.0, 900.0),
                                  onSelect: (section) => setState(() {
                                    selected = section;
                                    navigationReset++;
                                  }),
                                )
                              : null,
                          subNav:
                              topNav &&
                                  LibrarySubNav.groupOf(selected, menuGroups())
                                          ?.items
                                          .isNotEmpty ==
                                      true
                              ? LibrarySubNav(
                                  groups: menuGroups(),
                                  sections: topSections(),
                                  selected: selected,
                                  onSelect: (section) => setState(() {
                                    selected = section;
                                    navigationReset++;
                                  }),
                                )
                              : null,
                          topTrailing: topNav
                              ? IconButton(
                                  key: const ValueKey('navigation.settings'),
                                  tooltip: ui(context, 'Configurações'),
                                  isSelected: selected == AppSection.settings,
                                  icon: const MtIcon(Icons.settings),
                                  onPressed: () => setState(() {
                                    selected = AppSection.settings;
                                    navigationReset++;
                                  }),
                                )
                              : null,
                          sidebar: desktop && !topNav
                              ? SafeArea(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      SideNav.margin,
                                      SideNav.margin,
                                      0,
                                      SideNav.margin,
                                    ),
                                    child: SizedBox(
                                      width: collapsed
                                          ? SideNav.compactWidth
                                          : SideNav.width,
                                      child: sidebar(
                                        drawer: false,
                                        compact: collapsed,
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                          smokeAudio: widget.smokeAudio,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

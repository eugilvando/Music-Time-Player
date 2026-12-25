import 'dart:async';

import 'package:flutter/gestures.dart';
import 'page_history.dart';
import 'vivid_dialog.dart';
import 'design_icon.dart';
import 'media_card_size.dart';
import 'ui_language.dart';

import 'package:flutter/material.dart';

import '../application/update_check.dart' show UpdateWatch;
import 'whats_new.dart';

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
    GestureBinding.instance.pointerRouter.addGlobalRoute(mouseBack);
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

  final history = PageHistory();

  /// Shows [section]; [reset] also takes it to its beginning.
  void open(AppSection section, {bool reset = true}) {
    if (section != selected) history.remember(selected);
    setState(() {
      selected = section;
      if (reset) navigationReset++;
    });
  }

  bool back() => history.back((visit) {
    setState(() => selected = visit.section);
    history.restore?.call(visit.place);
  });

  /// The button on the side of the mouse; over a dialog it closes it.
  void mouseBack(PointerEvent event) {
    if (!mounted ||
        event is! PointerDownEvent ||
        event.buttons & kBackMouseButton == 0) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent == false) {
      unawaited(Navigator.of(context, rootNavigator: true).maybePop());
    } else {
      back();
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(mouseBack);
    super.dispose();
  }

  void goHome() {
    open(AppSection.home);
    scaffoldKey.currentState?.closeDrawer();
  }

  List<AppSection> visibleSections() => [
    for (final id in widget.settings.menu.shown)
      AppSection.values.firstWhere((s) => s.name == id),
  ];

  List<NavGroup> menuGroups() => widget.settings.menu.groupsFor();

  /// The row under the top bar: the tabs of the library in its pages, always,
  /// whatever the menu shows. In the page of a group of the person, the ones
  /// of that group.
  List<AppSection> get tabsHere {
    AppSection named(String id) =>
        AppSection.values.firstWhere((s) => s.name == id);
    final tabs = [
      for (final (id, on) in widget.settings.tabs)
        if (on) named(id),
    ];
    if (tabs.contains(selected)) return tabs;
    final group = menuGroups()
        .where((g) => g.items.contains(selected.name))
        .firstOrNull;
    if (selected == AppSection.library || group == null) return const [];
    if (group.items.contains(AppSection.library.name)) return tabs;
    return [
      for (final s in visibleSections())
        if (group.items.contains(s.name)) s,
    ];
  }

  Widget sidebar({required bool drawer, bool compact = false}) => SideNav(
    groups: sideGroups(widget.settings.menu),
    selected: selected,
    compact: compact,
    fontSize: widget.settings.visualNumber('font_navigation', 14),
    fontFamily: widget.settings.secondaryFont,
    onHome: goHome,
    onCollapse: drawer
        ? null
        : () => widget.settings.updateVisual('sidebar_collapsed', !compact),
    onSelect: (section) {
      open(section);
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
                          onNavigate: (section) => open(section, reset: false),
                          history: history,
                          onBack: back,
                          settings: widget.settings,
                          store: widget.store,
                          nativeIntegration: widget.nativeIntegration,
                          validation: widget.validation,
                          designPreview: widget.designPreview,
                          topNav: topNav
                              ? TopNav(
                                  groups: menuGroups(),
                                  sections: visibleSections()
                                      .where((s) => s != AppSection.settings)
                                      .toList(),
                                  selected: selected,
                                  fontSize: widget.settings.visualNumber(
                                    'font_navigation',
                                    14,
                                  ),
                                  fontFamily: widget.settings.secondaryFont,
                                  maxWidth: (constraints.maxWidth - 680).clamp(320.0, 900.0),
                                  onSelect: open,
                                )
                              : null,
                          subNav: topNav && tabsHere.isNotEmpty
                              ? LibrarySubNav(
                                  items: tabsHere,
                                  selected: selected,
                                  onSelect: open,
                                )
                              : null,
                          topTrailing: topNav
                              ? IconButton(
                                  key: const ValueKey('navigation.settings'),
                                  tooltip: ui(context, 'Configurações'),
                                  isSelected: selected == AppSection.settings,
                                  icon: WaitingMark(
                                    waiting: UpdateWatch.waiting,
                                    child: const MtIcon(Icons.settings),
                                  ),
                                  onPressed: () => open(AppSection.settings),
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

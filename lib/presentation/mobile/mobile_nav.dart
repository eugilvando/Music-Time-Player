import 'package:flutter/foundation.dart';

import '../navigation.dart';
import '../settings_dialog.dart' show SettingsCategory;

enum MobileView {
  home,
  library,
  search,
  settings,
  section,
  settingsPage,
  album,
  offline,
  equalizer,
  player,
}

class MobileRoute {
  const MobileRoute(this.view, {this.section, this.seed, this.category});
  final MobileView view;

  /// The catalogue page shown by [MobileView.section].
  final AppSection? section;

  /// A track of the album shown by [MobileView.album].
  final String? seed;
  final SettingsCategory? category;

  /// The application section behind this screen, when it has one.
  AppSection? get appSection => switch (view) {
    MobileView.home => AppSection.home,
    MobileView.library => AppSection.library,
    MobileView.settings || MobileView.settingsPage => AppSection.settings,
    MobileView.section => section,
    MobileView.offline => AppSection.downloads,
    MobileView.player => AppSection.nowPlaying,
    MobileView.search || MobileView.album || MobileView.equalizer => null,
  };

  bool same(MobileRoute other) =>
      view == other.view &&
      section == other.section &&
      seed == other.seed &&
      category == other.category;

  static MobileRoute forSection(
    AppSection section, {
    SettingsCategory? category,
  }) => switch (section) {
    AppSection.home => const MobileRoute(MobileView.home),
    AppSection.library => const MobileRoute(MobileView.library),
    AppSection.settings =>
      category == null
          ? const MobileRoute(MobileView.settings)
          : MobileRoute(MobileView.settingsPage, category: category),
    AppSection.downloads => const MobileRoute(MobileView.offline),
    AppSection.nowPlaying => const MobileRoute(MobileView.player),
    _ => MobileRoute(MobileView.section, section: section),
  };
}

/// The screens opened on the phone, from the tab root to the visible one.
class MobileNavigator extends ChangeNotifier {
  MobileNavigator([AppSection initial = AppSection.home]) {
    sync(initial, null);
  }
  final List<MobileRoute> stack = [const MobileRoute(MobileView.home)];
  MobileRoute get current => stack.last;
  bool get canPop => stack.length > 1 || current.view != MobileView.home;

  void push(MobileRoute route) {
    if (current.same(route)) return;
    stack.add(route);
    notifyListeners();
  }

  /// Opens one of the tabs, forgetting the screens above it.
  void reset(MobileRoute route) {
    stack
      ..clear()
      ..add(route);
    notifyListeners();
  }

  void pop() {
    if (stack.length > 1) {
      stack.removeLast();
    } else {
      stack[0] = const MobileRoute(MobileView.home);
    }
    notifyListeners();
  }

  /// Follows a section change made by an existing page. It runs while the
  /// parent rebuilds, so it does not notify.
  void sync(
    AppSection section,
    AppSection? previous, {
    SettingsCategory? category,
  }) {
    if (section == previous) return;
    if ((current.appSection ?? AppSection.library) == section) return;
    final route = MobileRoute.forSection(section, category: category);
    if (!current.same(route)) stack.add(route);
  }
}

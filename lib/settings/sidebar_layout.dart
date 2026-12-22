/// Sidebar sections in their default order, grouped as the menu shows them.
const sidebarGroups = <String, List<String>>{
  'Ouvir': ['home', 'nowPlaying', 'discover'],
  'Biblioteca': [
    'library',
    'songs',
    'albums',
    'artists',
    'years',
    'genres',
    'playlists',
  ],
  'Você': ['favorites', 'history', 'insights'],
};

const sidebarItems = [
  'home',
  'nowPlaying',
  'discover',
  'library',
  'songs',
  'albums',
  'artists',
  'years',
  'genres',
  'playlists',
  'favorites',
  'history',
  'insights',
];

List<String> sidebarOrder(List<String> saved) => [
  ...saved.where(sidebarItems.contains).toSet(),
  ...sidebarItems.where((id) => !saved.contains(id)),
];

bool validSidebarItems(Object? value) =>
    value is List &&
    value.length <= sidebarItems.length &&
    value.toSet().length == value.length &&
    value.every(sidebarItems.contains);

/// Group headings by the first visible item of each group. A custom order is
/// shown exactly as saved, without headings that could contradict it.
Map<String, String> sidebarHeadings(List<String> visible, {List<String>? saved}) {
  if (saved != null) {
    final order = sidebarOrder(saved);
    for (var i = 0; i < sidebarItems.length; i++) {
      if (order[i] != sidebarItems[i]) return const {};
    }
  }
  return {
    for (final group in sidebarGroups.entries)
      if (visible.where(group.value.contains).isNotEmpty)
        visible.firstWhere(group.value.contains): group.key,
  };
}

/// A named set of sections. In the top bar it is one pill with a menu; in
/// the classic sidebar its name heads its items.
class NavGroup {
  const NavGroup(this.name, this.items);
  final String name;
  final List<String> items;

  String encode() => '$name|${items.join(',')}';
  static NavGroup? decode(String value) {
    final split = value.indexOf('|');
    if (split <= 0) return null;
    final name = value.substring(0, split).trim();
    final items = value
        .substring(split + 1)
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (name.isEmpty || name.length > 40) return null;
    return NavGroup(name, items);
  }
}

/// Groups of the 4.0 top bar before the user organizes them.
const defaultNavGroups = [
  NavGroup('Biblioteca', [
    'library',
    'songs',
    'artists',
    'albums',
    'years',
    'genres',
    'favorites',
    'history',
  ]),
];

const navGroupsKey = 'nav_groups';

bool validNavGroups(Object? value) {
  if (value is! List || value.length > sidebarItems.length) return false;
  final seen = <String>{}, names = <String>{};
  for (final raw in value) {
    if (raw is! String) return false;
    final group = NavGroup.decode(raw);
    if (group == null || !names.add(group.name)) return false;
    for (final id in group.items) {
      if (!sidebarItems.contains(id) || !seen.add(id)) return false;
    }
  }
  return true;
}

/// Saved groups, or null when the user never organized them.
List<NavGroup>? savedNavGroups(List<String>? raw) {
  if (raw == null || !validNavGroups(raw)) return null;
  return [for (final value in raw) NavGroup.decode(value)!];
}

/// Groups as the menu should show them. Until the user organizes them, the
/// top bar groups the library and the classic sidebar keeps its headings.
List<NavGroup> navGroups(List<String>? raw, {bool sidebar = false}) =>
    savedNavGroups(raw) ??
    (sidebar
        ? [
            for (final entry in sidebarGroups.entries)
              NavGroup(entry.key, entry.value),
          ]
        : defaultNavGroups);

/// Visible sections in menu order. A group appears where its first visible
/// item is and gathers all its visible items there.
List<({NavGroup? group, List<String> items})> navEntries(
  List<String> visibleInOrder,
  List<NavGroup> groups,
) {
  final result = <({NavGroup? group, List<String> items})>[];
  final done = <String>{};
  for (final id in visibleInOrder) {
    final group = groups.where((g) => g.items.contains(id)).firstOrNull;
    if (group == null) {
      result.add((group: null, items: [id]));
    } else if (done.add(group.name)) {
      result.add((
        group: group,
        items: visibleInOrder.where(group.items.contains).toList(),
      ));
    }
  }
  return result;
}

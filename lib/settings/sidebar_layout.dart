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
    'folders',
    'playlists',
  ],
  'Você': ['favorites', 'history', 'downloads', 'insights'],
};

/// Pages the menu did not organize before 5.2.0, and the one each follows.
/// They are kept apart from the others ([newPagesKey]): 5.1.0 refuses a list
/// with pages it does not know.
const newPages = {'folders': 'genres', 'downloads': 'history'};
const newPagesKey = 'menu_new_pages';

/// Every page of the menu in its usual order.
const menuPages = [
  'home',
  'nowPlaying',
  'discover',
  'library',
  'songs',
  'albums',
  'artists',
  'years',
  'genres',
  'folders',
  'playlists',
  'favorites',
  'history',
  'downloads',
  'insights',
];

/// The menu as the person left it.
class MenuLayout {
  const MenuLayout(this.order, this.visible, this.groups);

  /// All the pages, also the hidden ones.
  final List<String> order;
  final Set<String> visible;

  /// Null until the person organizes them.
  final List<NavGroup>? groups;

  bool get usualOrder {
    for (var i = 0; i < order.length; i++) {
      if (order[i] != menuPages[i]) return false;
    }
    return true;
  }

  List<String> get shown => [
    for (final id in order)
      if (visible.contains(id)) id,
  ];

  /// The groups of the top bar and, with [sidebar], of the side menu.
  List<NavGroup> groupsFor({bool sidebar = false}) =>
      groups ?? navGroups(null, sidebar: sidebar);

  /// [order], [items] and [groups] are what earlier versions wrote; [extra]
  /// says where the new pages are, as "page|after|group|shown". Whoever never
  /// saw them finds each one in its usual place, once.
  factory MenuLayout.read({
    List<String>? order,
    List<String>? items,
    List<String>? groups,
    List<String>? extra,
  }) {
    final pages = sidebarOrder(order ?? sidebarItems);
    final visible = {...(items ?? sidebarItems).where(pages.contains)};
    final made = savedNavGroups(groups);
    final sets = made == null
        ? null
        : [
            for (final g in made) NavGroup(g.name, [...g.items]),
          ];
    // With any page of the library in the menu, so are the new ones.
    final library = visible.any(defaultNavGroups.first.items.contains);
    final said = {
      for (final line in extra ?? const <String>[])
        if (line.split('|') case [
          final id,
          final after,
          final group,
          final shown,
        ] when newPages.containsKey(id))
          id: (after: after, group: group, shown: shown == '1'),
    };
    for (final id in {...said.keys, ...newPages.keys}) {
      final place = said[id];
      final after = place?.after ?? newPages[id]!;
      pages.insert(after.isEmpty ? 0 : pages.indexOf(after) + 1, id);
      if (place?.shown ?? library) visible.add(id);
      if (sets == null) continue;
      final NavGroup? group;
      if (place == null || place.group == '*') {
        group =
            sets.where((g) => g.items.contains(newPages[id])).firstOrNull ??
            sets.where((g) => g.items.contains('library')).firstOrNull;
      } else if (place.group.isEmpty) {
        group = null;
      } else {
        group =
            sets.where((g) => g.name == place.group).firstOrNull ??
            (() {
              final own = NavGroup(place.group, []);
              sets.add(own);
              return own;
            })();
      }
      group?.items.add(id);
    }
    return MenuLayout(pages, visible, sets);
  }

  MenuLayout copy({
    List<String>? order,
    Set<String>? visible,
    List<NavGroup>? groups,
  }) => MenuLayout(
    order ?? this.order,
    visible ?? this.visible,
    groups ?? this.groups,
  );

  /// What to write: the lists of earlier versions, without the new pages, and
  /// these apart.
  ({
    List<String> order,
    List<String> items,
    List<String>? groups,
    List<String> extra,
  })
  get saved => (
    order: order.where(sidebarItems.contains).toList(),
    items: shown.where(sidebarItems.contains).toList(),
    groups: groups == null
        ? null
        : [
            for (final g in groups!)
              if (g.items.where(sidebarItems.contains).toList()
                  case final known when known.isNotEmpty)
                NavGroup(g.name, known).encode(),
          ],
    extra: [
      for (final (i, id) in order.indexed)
        if (newPages.containsKey(id))
          [
            id,
            i == 0 ? '' : order[i - 1],
            groups == null
                ? '*'
                : groups!
                          .where((g) => g.items.contains(id))
                          .firstOrNull
                          ?.name ??
                      '',
            visible.contains(id) ? '1' : '0',
          ].join('|'),
    ],
  );
}

/// The tabs of the library: the row under the top bar. They have their own
/// order, and taking a page out of the menu leaves its tab where it is.
const libraryTabs = [
  'songs',
  'albums',
  'artists',
  'years',
  'genres',
  'folders',
  'playlists',
  'favorites',
  'history',
  'downloads',
];
const libraryTabsKey = 'library_tabs';

/// Every tab with whether it shows. Until the person organizes them they
/// follow the order of the menu, and Playlists shows only when the menu has
/// it together with the library.
List<(String, bool)> readLibraryTabs(String saved, MenuLayout menu) {
  final result = <(String, bool)>[];
  for (final line in saved.split(',')) {
    if (line.split(':') case [final id, final on]
        when libraryTabs.contains(id) && !result.any((t) => t.$1 == id)) {
      result.add((id, on == '1'));
    }
  }
  final library = menu
      .groupsFor()
      .where((g) => g.items.contains('library'))
      .firstOrNull;
  bool usual(String id) =>
      id != 'playlists' || (library?.items.contains(id) ?? false);
  for (final id in menu.order) {
    if (libraryTabs.contains(id) && !result.any((t) => t.$1 == id)) {
      result.add((id, usual(id)));
    }
  }
  return result;
}

String writeLibraryTabs(List<(String, bool)> tabs) =>
    [for (final (id, on) in tabs) '$id:${on ? 1 : 0}'].join(',');

/// The pages that every version knows.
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
    'folders',
    'favorites',
    'history',
    'downloads',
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

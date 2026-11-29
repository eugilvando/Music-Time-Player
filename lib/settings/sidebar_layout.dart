/// Sidebar sections in their default order, grouped as the menu shows them.
const sidebarGroups = <String, List<String>>{
  'Ouvir': ['home', 'nowPlaying'],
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

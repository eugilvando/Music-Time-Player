import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'navigation.dart';
import 'ui_language.dart';

/// Sections grouped under the "Library" split button, in menu order.
const libraryGroup = [
  AppSection.songs,
  AppSection.artists,
  AppSection.albums,
  AppSection.years,
  AppSection.genres,
  AppSection.favorites,
  AppSection.history,
  AppSection.downloads,
];

/// Top navigation of the 4.0 design: pill tabs where "Library" is a split
/// button whose arrow opens the sections it groups.
class TopNav extends StatelessWidget {
  const TopNav({
    super.key,
    required this.sections,
    required this.selected,
    required this.onSelect,
    this.fontSize = 14,
    this.fontFamily,
    this.maxWidth = 900,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final double fontSize;
  final String? fontFamily;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = maxWidth < 760;
    final grouped = sections.where(libraryGroup.contains).toList()
      ..sort((a, b) => libraryGroup.indexOf(a) - libraryGroup.indexOf(b));
    final inGroup = grouped.contains(selected) || selected == AppSection.library;
    final singles = [
      for (final s in sections)
        if (s != AppSection.library && !libraryGroup.contains(s)) s,
    ];
    final hasLibrary = sections.contains(AppSection.library) || grouped.isNotEmpty;
    Widget label(AppSection s, bool on, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MtIcon(s.icon, size: 18, color: color),
        if (!compact || on) ...[
          const SizedBox(width: 8),
          UiText(
            s.label,
            style: TextStyle(
              fontSize: fontSize,
              fontFamily: fontFamily,
              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ],
    );
    Widget pill(AppSection s) {
      final on = s == selected;
      final color = on ? scheme.onPrimary : scheme.onSurfaceVariant;
      return Material(
        color: on ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('navigation.${s.name}'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => onSelect(s),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
              child: label(s, on, color),
            ),
          ),
        ),
      );
    }

    Widget library() {
      final color = inGroup ? scheme.onPrimary : scheme.onSurfaceVariant;
      final bg = inGroup ? scheme.primary : Colors.transparent;
      const left = BorderRadius.horizontal(
        left: Radius.circular(20),
        right: Radius.circular(4),
      );
      const right = BorderRadius.horizontal(
        left: Radius.circular(4),
        right: Radius.circular(20),
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: bg,
            borderRadius: left,
            child: InkWell(
              key: const ValueKey('navigation.library'),
              borderRadius: left,
              onTap: () => onSelect(
                sections.contains(AppSection.songs)
                    ? AppSection.songs
                    : AppSection.library,
              ),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: compact ? 12 : 16,
                    right: 12,
                  ),
                  child: label(
                    AppSection.library,
                    inGroup || selected == AppSection.library,
                    color,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 1),
          PopupMenuButton<AppSection>(
            key: const ValueKey('navigation.library.menu'),
            tooltip: ui(context, 'Mais'),
            position: PopupMenuPosition.under,
            offset: const Offset(0, 8),
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            onSelected: onSelect,
            itemBuilder: (_) => [
              for (final s in grouped)
                PopupMenuItem(
                  key: ValueKey('navigation.${s.name}'),
                  value: s,
                  height: 40,
                  child: Row(
                    children: [
                      MtIcon(s.icon, size: 18),
                      const SizedBox(width: 12),
                      UiText(
                        s.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: s == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            child: Material(
              color: bg,
              borderRadius: right,
              child: SizedBox(
                height: 40,
                width: 32,
                child: Icon(Icons.expand_more, size: 20, color: color),
              ),
            ),
          ),
        ],
      );
    }

    final home = singles.where((s) => s.index < AppSection.library.index);
    final rest = singles.where((s) => s.index > AppSection.library.index);
    return DecoratedBox(
      key: const ValueKey('navigation.topnav'),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in home) ...[pill(s), const SizedBox(width: 2)],
            if (hasLibrary) ...[library(), const SizedBox(width: 2)],
            for (final s in rest) ...[pill(s), const SizedBox(width: 2)],
          ],
        ),
      ),
    );
  }
}

/// Second row under the header: the sections grouped by "Library", with the
/// current one underlined.
class LibrarySubNav extends StatelessWidget {
  const LibrarySubNav({
    super.key,
    required this.sections,
    required this.selected,
    required this.onSelect,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;

  static const order = [
    AppSection.songs,
    AppSection.years,
    AppSection.genres,
    AppSection.artists,
    AppSection.albums,
    AppSection.favorites,
    AppSection.history,
    AppSection.playlists,
    AppSection.downloads,
  ];
  static bool applies(AppSection s) => order.contains(s);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = sections.where(order.contains).toList();
    return DecoratedBox(
      key: const ValueKey('navigation.subnav'),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SizedBox(
        height: 45,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final s in items)
              InkWell(
                key: ValueKey('navigation.sub.${s.name}'),
                onTap: () => onSelect(s),
                child: Container(
                  height: 44,
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 3,
                        color: s == selected
                            ? scheme.primary
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MtIcon(
                        s.icon,
                        size: 18,
                        color: s == selected
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      UiText(
                        s.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: s == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: s == selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

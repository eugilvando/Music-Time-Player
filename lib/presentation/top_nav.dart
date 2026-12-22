import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'design_icon.dart';
import '../settings/sidebar_layout.dart';
import 'navigation.dart';
import 'text_sizes.dart';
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
    this.groups = defaultNavGroups,
    this.fontSize = 14,
    this.fontFamily,
    this.maxWidth = 900,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final List<NavGroup> groups;
  final double fontSize;
  final String? fontFamily;
  final double maxWidth;

  /// Members of [group] as sections; the group holding the library also
  /// offers Downloads.
  static List<AppSection> members(NavGroup group, List<AppSection> sections) => [
    for (final s in sections)
      if (group.items.contains(s.name) ||
          (s == AppSection.downloads && group.items.contains('library')))
        s,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = maxWidth < 760;
    final entries = navEntries(
      [
        for (final s in sections)
          if (s != AppSection.downloads) s.name,
      ],
      groups,
    );
    Widget label(IconData icon, String text, bool on, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MtIcon(icon, size: 18, color: color),
        if (!compact || on) ...[
          const SizedBox(width: 8),
          UiText(
            text,
            // The menu has its own size in Settings.
            textScaler: TextSizes.system(context),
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
              child: label(s.icon, s.label, on, color),
            ),
          ),
        ),
      );
    }

    Widget group(NavGroup group, List<AppSection> items) {
      final library = items.contains(AppSection.library);
      final main = library ? AppSection.library : items.first;
      final menu = [
        for (final s in items)
          if (s != main) s,
      ];
      final on = items.contains(selected);
      final color = on ? scheme.onPrimary : scheme.onSurfaceVariant;
      final bg = on ? scheme.primary : Colors.transparent;
      final id = library ? 'library' : 'group.${group.name}';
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
            borderRadius: menu.isEmpty ? BorderRadius.circular(20) : left,
            child: InkWell(
              key: ValueKey('navigation.$id'),
              borderRadius: menu.isEmpty ? BorderRadius.circular(20) : left,
              onTap: () => onSelect(main),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: compact ? 12 : 16,
                    right: menu.isEmpty ? (compact ? 12 : 16) : 12,
                  ),
                  child: label(
                    main.icon,
                    library ? main.label : group.name,
                    on,
                    color,
                  ),
                ),
              ),
            ),
          ),
          if (menu.isNotEmpty) ...[
            const SizedBox(width: 1),
            PopupMenuButton<AppSection>(
              key: ValueKey('navigation.$id.menu'),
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
                for (final s in menu)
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
                  child: MtIcon(Icons.expand_more, size: 20, color: color),
                ),
              ),
            ),
          ],
        ],
      );
    }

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
            for (final entry in entries) ...[
              if (entry.group case final g?)
                group(g, members(g, sections))
              else
                pill(AppSection.values.firstWhere((s) => s.name == entry.items.single)),
              const SizedBox(width: 2),
            ],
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
    this.groups = defaultNavGroups,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;

  final List<NavGroup> groups;

  /// The group that holds [s], if the sub navigation applies to it.
  static NavGroup? groupOf(AppSection s, List<NavGroup> groups) =>
      s == AppSection.library
      ? null
      : groups
            .where(
              (g) =>
                  g.items.contains(s.name) ||
                  (s == AppSection.downloads && g.items.contains('library')),
            )
            .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final group = groupOf(selected, groups);
    final items = group == null
        ? <AppSection>[]
        : [
            for (final s in TopNav.members(group, sections))
              if (s != AppSection.library) s,
          ];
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

/// Glass of the top bar: the page and its background pass under it, blurred.
/// Without the blur (Settings → Interface → Movement and transparency) the
/// bar is solid.
class TopBarGlass extends StatelessWidget {
  const TopBarGlass({
    super.key,
    required this.enabled,
    required this.blur,
    required this.child,
  });
  final bool enabled, blur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = DecoratedBox(
      key: const ValueKey('navigation.glass'),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor.withValues(
          alpha: blur ? (dark ? .62 : .72) : 1,
        ),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.onSurface.withValues(alpha: .08),
          ),
        ),
      ),
      child: child,
    );
    if (!blur) return surface;
    return ClipRect(
      child: BackdropFilter.grouped(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: surface,
      ),
    );
  }
}

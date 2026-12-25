import 'vivid_dialog.dart';
import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import '../settings/sidebar_layout.dart';
import 'navigation.dart';
import 'ui_language.dart';
import 'design_icon.dart';

/// Organizes the menu: order, visibility and groups. Groups become a pill
/// with a menu in the top bar and a heading in the classic sidebar.
class SidebarSettings extends StatelessWidget {
  const SidebarSettings({super.key, required this.settings});
  final AppSettings settings;

  Future<void> saveGroups(List<NavGroup> values) => settings.setMenu(
    settings.menu.copy(
      groups: [
        for (final g in values)
          if (g.items.isNotEmpty) g,
      ],
    ),
  );

  Future<String?> askName(BuildContext context, {String initial = ''}) {
    final field = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => MtDialog(
        title: UiText(initial.isEmpty ? 'Novo grupo' : 'Renomear grupo'),
        content: TextField(
          key: const ValueKey('sidebar.group.name'),
          controller: field,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(labelText: ui(context, 'Nome do grupo')),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text),
            child: const UiText('Salvar'),
          ),
        ],
      ),
    ).then((value) {
      final name = value?.replaceAll('|', ' ').trim() ?? '';
      return name.isEmpty ? null : name;
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) {
      final menu = settings.menu;
      final current = menu.groupsFor();
      NavGroup? groupOf(String id) =>
          current.where((g) => g.items.contains(id)).firstOrNull;
      // Members of a group stay together, where its first item is.
      final order = [
        for (final entry in navEntries(menu.order, current))
          ...entry.items,
      ];
      final visible = menu.visible;
      final colors = Theme.of(context).colorScheme;

      Future<void> setGroup(String id, String? name) async {
        final next = [
          for (final g in current)
            NavGroup(g.name, [
              for (final item in g.items)
                if (item != id) item,
              if (g.name == name) id,
            ]),
          if (name != null && !current.any((g) => g.name == name))
            NavGroup(name, [id]),
        ];
        await saveGroups(next);
      }

      Future<void> move(int from, int to) async {
        final items = List<String>.of(order);
        final id = items.removeAt(from);
        items.insert(to, id);
        // The organized order also fixes the groups shown by both menus.
        await settings.setMenu(menu.copy(order: items, groups: current));
        // Dropped between two items of a group: it joins that group. Away
        // from its own group: it leaves it.
        final prev = to > 0 ? groupOf(items[to - 1]) : null;
        final next = to + 1 < items.length ? groupOf(items[to + 1]) : null;
        final own = groupOf(id);
        final target = prev != null && prev == next
            ? prev
            : own != null && (prev == own || next == own)
            ? own
            : null;
        if (target?.name != own?.name) await setGroup(id, target?.name);
      }

      Widget heading(NavGroup group) => Padding(
        key: ValueKey('sidebar.group.${group.name}'),
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          children: [
            MtIcon(Icons.folder_open, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ui(context, group.name),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .3,
                ),
              ),
            ),
            IconButton(
              tooltip: ui(context, 'Renomear grupo'),
              icon: const MtIcon(Icons.edit, size: 18),
              onPressed: () async {
                final name = await askName(context, initial: group.name);
                if (name == null || name == group.name) return;
                if (current.any((g) => g.name == name)) return;
                await saveGroups([
                  for (final g in current)
                    g.name == group.name ? NavGroup(name, g.items) : g,
                ]);
              },
            ),
            IconButton(
              tooltip: ui(context, 'Desfazer grupo'),
              icon: const MtIcon(Icons.link_off, size: 18),
              onPressed: () => saveGroups([
                for (final g in current)
                  if (g.name != group.name) g,
              ]),
            ),
          ],
        ),
      );

      return Column(
        children: [
          const UiText(
            'Vale para a barra do topo, a seta da Biblioteca e o menu lateral. Desligar aqui tira só do menu: as abas e os cards da Biblioteca têm ordem própria, em Biblioteca, Organizar biblioteca. Um grupo vira um botão com menu na barra de cima e um título no menu lateral.',
          ),
          const SizedBox(height: 12),
          ReorderableListView.builder(
            key: const ValueKey('sidebar.organizer'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: order.length,
            onReorderItem: move,
            itemBuilder: (context, i) {
              final id = order[i];
              final section = AppSection.values.firstWhere((s) => s.name == id);
              final group = groupOf(id);
              final first =
                  group != null && (i == 0 || groupOf(order[i - 1]) != group);
              return Column(
                key: ValueKey('sidebar.setting.$id'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (first) heading(group),
                  Container(
                    margin: EdgeInsets.only(left: group == null ? 0 : 12),
                    decoration: BoxDecoration(
                      border: group == null
                          ? null
                          : Border(
                              left: BorderSide(
                                color: colors.primary.withValues(alpha: .5),
                                width: 2,
                              ),
                            ),
                    ),
                    child: ListTile(
                      contentPadding: EdgeInsets.only(
                        left: group == null ? 0 : 8,
                      ),
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: MtIcon(Icons.drag_handle),
                        ),
                      ),
                      title: Row(
                        children: [
                          MtIcon(section.icon, size: 20),
                          const SizedBox(width: 14),
                          Expanded(child: UiText(section.label)),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PopupMenuButton<String>(
                            key: ValueKey('sidebar.groupMenu.$id'),
                            tooltip: ui(context, 'Grupo'),
                            icon: const MtIcon(Icons.folder),
                            onSelected: (value) async {
                              if (value == '\u0000new') {
                                final name = await askName(context);
                                if (name != null) await setGroup(id, name);
                              } else {
                                await setGroup(
                                  id,
                                  value == '\u0000none' ? null : value,
                                );
                              }
                            },
                            itemBuilder: (_) => [
                              for (final g in current)
                                CheckedPopupMenuItem(
                                  value: g.name,
                                  checked: g == group,
                                  child: Text(ui(context, g.name)),
                                ),
                              if (group != null)
                                const PopupMenuItem(
                                  value: '\u0000none',
                                  child: UiText('Fora de grupos'),
                                ),
                              const PopupMenuDivider(),
                              const PopupMenuItem(
                                value: '\u0000new',
                                child: UiText('Novo grupo…'),
                              ),
                            ],
                          ),
                          PopupMenuButton<int>(
                            tooltip: ui(context, 'Mover item'),
                            icon: const MtIcon(Icons.swap_vert),
                            onSelected: (to) => move(i, to),
                            itemBuilder: (_) => [
                              if (i > 0)
                                PopupMenuItem(
                                  value: i - 1,
                                  child: const UiText('Move up'),
                                ),
                              if (i < order.length - 1)
                                PopupMenuItem(
                                  value: i + 1,
                                  child: const UiText('Move down'),
                                ),
                            ],
                          ),
                          Switch(
                            key: ValueKey('sidebar.visibility.$id'),
                            value: visible.contains(id),
                            onChanged: (enabled) {
                              final next = Set<String>.of(visible);
                              if (enabled) {
                                next.add(id);
                              } else {
                                next.remove(id);
                              }
                              // As shown: members of a group together.
                              settings.setMenu(
                                menu.copy(order: order, visible: next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          TextButton(
            onPressed: () => settings.resetVisualKeys({
              'sidebar_order',
              'sidebar_items',
              navGroupsKey,
              newPagesKey,
            }),
            child: const UiText('Restore sidebar'),
          ),
        ],
      );
    },
  );
}

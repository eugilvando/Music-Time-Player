import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'home_page.dart';
import 'media_card_size.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'view_style_selector.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

Completer<void>? _homeEditor;

/// Opens the panel of Home beside the page, which follows each change.
Future<void> customizeHome(BuildContext context, AppSettings settings) {
  if (_homeEditor != null) return _homeEditor!.future;
  final closed = Completer<void>();
  _homeEditor = closed;
  late OverlayEntry entry;
  void close() {
    entry.remove();
    entry.dispose();
    _homeEditor = null;
    closed.complete();
  }

  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: min(440, MediaQuery.sizeOf(context).width * .8),
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: Theme.of(context).cardColor,
                  elevation: 12,
                  shadowColor: const Color(0x3316140f),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(34),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      children: [
                        DialogHeading(
                          tone: amberTone,
                          title: const UiText('Personalizar início'),
                          detail: const UiText('As mudanças aparecem na hora.'),
                          onClose: close,
                        ),
                        Expanded(child: HomeEditor(settings: settings)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
  return closed.future;
}

/// The looks a section can have, in plain words. The first grid is the look
/// drawn for the section, where it has one.
Map<String, Map<String, String>> homeLooks(String key) => {
  'grid': {
    'grid': switch (key) {
      'favorite_tracks' => 'Cartão colorido',
      'most_played_artists' => 'Cartão de posições',
      'discover_albums' ||
      'discover_artists' ||
      'favorite_playlists' => 'Cartões coloridos',
      _ => 'Capas',
    },
    'compact_grid': 'Capas pequenas',
    'compact_cards_grid': 'Cartões curtos',
  },
  'list': {
    'detailed': 'Com detalhes',
    'compact': 'Simples',
    'compact_cards_list': 'Cartões curtos',
  },
  'carousel': {
    'carousel': 'Capas',
    'carousel_small': 'Capas pequenas',
    'carousel_compact': 'Cartões curtos',
    'carousel_3': '3 linhas',
    'carousel_5': '5 linhas',
  },
};

/// Sections whose colored cards have a size of their own.
bool _ownSize(String key, String mode) =>
    mode == 'grid' &&
    const {
      'favorite_tracks',
      'most_played_artists',
      'discover_albums',
      'discover_artists',
      'favorite_playlists',
    }.contains(key);

/// Every section of Home in a line: its place, its name, how it looks and
/// whether it shows. The options are inside the line, one section at a time.
class HomeEditor extends StatefulWidget {
  const HomeEditor({super.key, required this.settings});
  final AppSettings settings;
  @override
  State<HomeEditor> createState() => _HomeEditorState();
}

class _HomeEditorState extends State<HomeEditor> {
  AppSettings get settings => widget.settings;
  String? open;

  static const counts = [
    1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 18, 20, 24, 30, 40, 50, 75, 100, //
  ];
  static final spaces = <double, String>{
    0: 'Nenhum',
    12: 'Pequeno',
    24: 'Médio',
    48: 'Grande',
  };

  bool hasLook(String key) =>
      !const {
        'continue',
        'mixes',
        'numbers',
        'unfinished',
        'month',
      }.contains(key);
  bool hasCount(String key) => !const {
    'continue',
    'numbers',
    'unfinished',
    'month',
  }.contains(key);

  void setLook(String key, String mode) {
    Map<String, dynamic> modes;
    try {
      modes = Map.of(
        jsonDecode(settings.visualChoice('home_modes', '{}'))
            as Map<String, dynamic>,
      );
    } catch (_) {
      modes = {};
    }
    modes[key] = mode;
    settings.updateVisual('home_modes', jsonEncode(modes));
  }

  void show(String key, bool value, List<String> order, List<String> selected) {
    final next = List<String>.of(selected);
    value ? next.add(key) : next.remove(key);
    if (const {'numbers', 'quick_picks', 'unfinished', 'month'}.contains(key)) {
      settings.updateVisual('home_$key', value);
    }
    settings.updateVisual('home_sections', order.where(next.contains).toList());
  }

  String familyOf(String key, String mode) => homeLooks(key).entries
      .firstWhere(
        (family) => family.value.containsKey(mode),
        orElse: () => homeLooks(key).entries.first,
      )
      .key;

  String summary(String key) {
    final parts = <String>[];
    if (hasCount(key)) {
      parts.add(
        uiCount(
          context,
          homeSectionCount(settings, key).round(),
          'item',
          'itens',
        ),
      );
    }
    if (hasLook(key)) {
      final mode = homeSectionMode(settings, key);
      final family = familyOf(key, mode);
      final look = ui(context, homeLooks(key)[family]![mode] ?? 'Capas');
      parts.add(
        _ownSize(key, mode)
            ? look
            : '${ui(context, ViewStyleSelector.labels[family]!)}, ${look.toLowerCase()}',
      );
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final selected = homeSectionsShown(settings);
      final order = [
        ...selected,
        ...{
          ...homeSections.keys,
          ...newHomeSections.keys,
        }.where((k) => !selected.contains(k)),
      ];
      final space = settings.visualNumber('home_section_spacing', 24);
      return ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        itemCount: order.length,
        onReorderItem: (oldIndex, newIndex) {
          order.insert(newIndex, order.removeAt(oldIndex));
          settings.updateVisual(
            'home_sections',
            order.where(selected.contains).toList(),
          );
        },
        footer: Padding(
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 8),
          child: _Option(
            title: 'Espaço entre as seções',
            child: PillChoice<double>(
              key: const ValueKey('home.sectionSpacing'),
              // The nearest one, for a value chosen before.
              value: spaces.keys.reduce(
                (a, b) => (a - space).abs() <= (b - space).abs() ? a : b,
              ),
              items: spaces,
              onChanged: (value) =>
                  settings.updateVisual('home_section_spacing', value),
            ),
          ),
        ),
        itemBuilder: (context, i) {
          final key = order[i];
          final on = selected.contains(key);
          final options = on && hasCount(key);
          final expanded = options && open == key;
          final about = on ? summary(key) : '';
          return Column(
            key: ValueKey(key),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!on && i == selected.length)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 22, 12, 6),
                  child: UiText(
                    'Escondidas',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              Material(
                color: expanded
                    ? colors.surfaceContainerLow
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      key: ValueKey('home.open.$key'),
                      onTap: options
                          ? () => setState(() => open = expanded ? null : key)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 9, 10, 9),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: i,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: MtIcon(
                                    Icons.drag_handle,
                                    size: 20,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  UiText(
                                    allHomeSections[key]!,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: on
                                          ? null
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                  if (about.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        about,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (options) ...[
                              MtIcon(
                                expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 20,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                            ],
                            Semantics(
                              label: ui(context, allHomeSections[key]!),
                              child: Switch(
                                value: on,
                                onChanged: (value) =>
                                    show(key, value, order, selected),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (expanded) this.options(key),
                  ],
                ),
              ),
              if (!expanded) const SizedBox(height: 2),
            ],
          );
        },
      );
    },
  );

  Widget options(String key) {
    final mode = homeSectionMode(settings, key);
    final looks = homeLooks(key);
    final family = familyOf(key, mode);
    final count = homeSectionCount(settings, key).round();
    void setCount(int? value) {
      if (value == null) return;
      settings.updateVisual('home_count_$key', value.toDouble());
    }

    final size =
        MediaCardSizeScope.homeSection(settings, key, const SizedBox())
            as MediaCardSizeScope;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          if (hasLook(key))
            _Option(
              key: ValueKey('home.style.$key'),
              title: 'Como mostrar',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      for (final name in looks.keys)
                        Expanded(
                          child: _FamilyTile(
                            key: ValueKey('home.look.$name'),
                            icon: ViewStyleSelector.icons[name]!,
                            label: ViewStyleSelector.labels[name]!,
                            selected: name == family,
                            onTap: () => setLook(key, looks[name]!.keys.first),
                          ),
                        ),
                    ],
                  ),
                  PillChoice<String>(
                    value: mode,
                    items: looks[family]!,
                    onChanged: (value) => setLook(key, value),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              const Expanded(child: _OptionTitle('Quantos itens')),
              MtStepper(
                keyPrefix: 'home.count.$key',
                label: '$count',
                onMinus: count <= counts.first
                    ? null
                    : () => setCount(counts.lastWhere((n) => n < count)),
                onPlus: count >= counts.last
                    ? null
                    : () => setCount(counts.firstWhere((n) => n > count)),
              ),
            ],
          ),
          if (hasLook(key) && !_ownSize(key, mode))
            _Option(
              title: 'Tamanho',
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in mediaCardSizes.keys)
                    Tooltip(
                      message: ui(context, name),
                      child: _SizePill(
                        uiFormat(
                          context,
                          const {
                            'Extra Small': 'PP',
                            'Small': 'P',
                            'Medium': 'M',
                            'Large': 'G',
                            'Extra Large': 'GG',
                          }[name]!,
                          const {
                            'Extra Small': 'XS',
                            'Small': 'S',
                            'Medium': 'M',
                            'Large': 'L',
                            'Extra Large': 'XL',
                          }[name]!,
                        ),
                        selected:
                            name ==
                            (size.value == 'Larger'
                                ? 'Extra Large'
                                : size.value),
                        onTap: () => size.onChanged(name),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _OptionTitle extends StatelessWidget {
  const _OptionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => UiText(
    text,
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
  );
}

class _Option extends StatelessWidget {
  const _Option({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [_OptionTitle(title), child],
  );
}

class _FamilyTile extends StatelessWidget {
  const _FamilyTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Theme.of(context).cardColor,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            child: Column(
              spacing: 7,
              children: [
                MtIcon(icon, size: 24),
                UiText(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SizePill extends StatelessWidget {
  const _SizePill(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected ? colors.onSurface : colors.outlineVariant,
      ),
      backgroundColor: Colors.transparent,
      selectedColor: colors.onSurface,
      labelStyle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: selected ? colors.surface : colors.onSurface,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

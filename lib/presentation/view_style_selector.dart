import 'vivid.dart';
import 'vivid_dialog.dart';
import 'rounded_select.dart';
import 'design_icon.dart';
import 'media_card_size.dart';

import 'package:flutter/material.dart';

import 'ui_language.dart';

/// Compact toolbar entry. Each layout has a button and its own style field.
class ViewStyleButton extends StatelessWidget {
  const ViewStyleButton({
    super.key,
    required this.value,
    required this.families,
    required this.onChanged,
    this.actions = const {},
    this.sizeScope,
  });
  final MediaCardSizeScope? sizeScope;
  final String value;
  final Map<String, Map<String, String>> families;
  final Map<String, String> actions;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: ui(context, 'Visualização'),
    icon: const MtIcon(Icons.view_module_outlined),
    onPressed: () async {
      final sizes = sizeScope ?? MediaCardSizeScope.of(context);
      final result = await showDialog<String>(
        context: context,
        builder: (context) => MtDialog(
          title: const UiText('Visualização'),
          tone: roseTone,
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, family) in families.entries.indexed) ...[
                    if (i > 0) const SizedBox(height: 20),
                    Row(
                      spacing: 10,
                      children: [
                        MtIcon(ViewStyleSelector.icons[family.key], size: 20),
                        UiText(
                          ViewStyleSelector.labels[family.key] ?? family.key,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final style in family.value.entries)
                          ChoiceChip(
                            key: ValueKey('view.style.${style.key}'),
                            label: UiText(style.value),
                            selected: style.key == value,
                            onSelected: (_) =>
                                Navigator.pop(context, style.key),
                          ),
                      ],
                    ),
                  ],
                  // Lists have no card size.
                  if (sizes != null &&
                      (value.startsWith('grid') || value == 'compact_card')) ...[
                    const Divider(height: 36),
                    MediaCardSizePicker(scope: sizes),
                  ],
                  if (actions.isNotEmpty) const Divider(height: 36),
                  for (final action in actions.entries)
                    TextButton(
                      onPressed: () => Navigator.pop(context, action.key),
                      child: UiText(action.value),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Fechar'),
            ),
          ],
        ),
      );
      if (context.mounted && result != null) onChanged(result);
    },
  );
}

/// The button chooses a layout family; the adjacent field lists its styles.
class ViewStyleSelector extends StatelessWidget {
  const ViewStyleSelector({
    super.key,
    required this.value,
    required this.families,
    required this.onChanged,
  });
  final String value;
  final Map<String, Map<String, String>> families;
  final ValueChanged<String> onChanged;
  static const labels = {
    'list': 'List',
    'grid': 'Grid',
    'cards': 'Cards',
    'carousel': 'Carousel',
  };
  static const icons = {
    'list': Icons.view_list_outlined,
    'grid': Icons.grid_view,
    'cards': Icons.view_agenda_outlined,
    'carousel': Icons.view_carousel_outlined,
  };
  @override
  Widget build(BuildContext context) {
    final family = families.keys.firstWhere(
      (key) => families[key]!.containsKey(value),
      orElse: () => families.keys.first,
    );
    final styles = families[family]!;
    return Wrap(
      spacing: 8,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PopupMenuButton<String>(
          key: const ValueKey('view.family'),
          tooltip: ui(context, 'View type'),
          onSelected: (key) => onChanged(families[key]!.keys.first),
          itemBuilder: (_) => [
            for (final key in families.keys)
              PopupMenuItem(
                value: key,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [MtIcon(icons[key]), UiText(labels[key] ?? key)],
                ),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                MtIcon(icons[family], size: 20),
                UiText(labels[family] ?? family),
                const MtIcon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 154,
          child: RoundedSelect(
            child: DropdownButton<String>(
              borderRadius: BorderRadius.circular(16),
              key: const ValueKey('view.style'),
              isExpanded: true,
              value: styles.containsKey(value) ? value : styles.keys.first,
              items: [
                for (final entry in styles.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: UiText(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (style) {
                if (style != null) onChanged(style);
              },
            ),
          ),
        ),
        if (MediaCardSizeScope.of(context) case final sizes?)
          SizedBox(width: 210, child: MediaCardSizePicker(scope: sizes)),
      ],
    );
  }
}

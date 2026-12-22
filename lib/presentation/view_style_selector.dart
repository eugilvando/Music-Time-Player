import 'vivid.dart';
import 'vivid_dialog.dart';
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

/// Names and icons of the ways to show a list.
abstract final class ViewStyleSelector {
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
}

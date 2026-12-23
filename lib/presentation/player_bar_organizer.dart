import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../settings/app_settings.dart';
import '../settings/player_bar_layout.dart';
import 'cover_scope.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'player_bar_look.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

const barIcons = <String, IconData>{
  'cover': Icons.album,
  'favorite': Icons.favorite,
  'offline': Icons.offline_pin,
  'actions': Icons.music_note,
  'scrobblers': Icons.sensors,
  'play': Icons.play_arrow,
  'skip': Icons.skip_next,
  'shuffle': Icons.shuffle,
  'repeat': Icons.repeat,
  'continuous': Icons.all_inclusive,
  'volume': Icons.volume_up,
  'sleep': Icons.bedtime_outlined,
  'lyrics': Icons.lyrics,
  'queue': Icons.queue_music,
  'expand': Icons.expand_less,
  'mini': Icons.picture_in_picture_alt,
};

/// The color and the drawing of each block, the same everywhere.
(Tone, IconData) barBlockLook(BuildContext context, BarBlock block) =>
    switch (block) {
      BarBlock.music => (violetTone, Icons.music_note),
      BarBlock.controls => (accentTone(context), Icons.play_arrow),
      BarBlock.progress => (amberTone, Icons.linear_scale),
      BarBlock.sound => (tealTone, Icons.volume_up),
      BarBlock.panels => (roseTone, Icons.queue_music),
    };

/// The bar taken apart, over the page: blocks to drag and things to take out.
Future<void> showBarOrganizer(
  BuildContext context,
  AppSettings settings, {
  Track? track,
}) {
  final scope = context.getInheritedWidgetOfExactType<CatalogCoverScope>();
  final above = playerBarHeight(context, settings);
  final organizer = BarOrganizer(settings: settings, track: track);
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black38,
    builder: (context) => Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        // Over the bar, which shows each change.
        padding: EdgeInsets.fromLTRB(24, 24, 24, above + 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1344),
          child: scope == null
              ? organizer
              : CatalogCoverScope(
                  cache: scope.cache,
                  revision: scope.revision,
                  child: organizer,
                ),
        ),
      ),
    ),
  );
}

class BarOrganizer extends StatelessWidget {
  const BarOrganizer({super.key, required this.settings, this.track});
  final AppSettings settings;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).cardColor,
      elevation: 16,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(40),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final shown = barShown(settings);
          final blocks = [
            for (final block in barBlocks(settings))
              if (barItemsOf(block, shown).isNotEmpty) block,
          ];
          final out = [
            for (final id in barItems.keys)
              if (!shown.contains(id)) id,
          ];
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: UiText(
                          'Organizar a barra',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: displayStyle(26, color: colors.onSurface),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('bar.restore'),
                      onPressed: () => restoreBar(settings),
                      icon: const MtIcon(Icons.restore, size: 18),
                      label: const UiText('Restaurar'),
                    ),
                    const SizedBox(width: 8),
                    PlayPill(
                      key: const ValueKey('bar.done'),
                      label: 'Concluir',
                      icon: Icons.check,
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                SizedBox(
                  height: 100 + 34 * letterGrowth(context),
                  child: ReorderableListView.builder(
                    key: const ValueKey('bar.blocks'),
                    scrollDirection: Axis.horizontal,
                    buildDefaultDragHandles: false,
                    itemCount: blocks.length,
                    proxyDecorator: (child, _, animation) => AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Transform.rotate(
                        angle:
                            -.035 * Curves.easeOut.transform(animation.value),
                        child: child,
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: child,
                      ),
                    ),
                    onReorderItem: (from, to) =>
                        _move(settings, blocks, from, to),
                    itemBuilder: (context, i) => Padding(
                      key: ValueKey('bar.block.${blocks[i].name}'),
                      padding: const EdgeInsets.only(right: 14),
                      child: ReorderableDragStartListener(
                        index: i,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: _BlockCard(
                            block: blocks[i],
                            items: barItemsOf(blocks[i], shown),
                            settings: settings,
                            track: track,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (out.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const UiText('Fora da barra', style: settingLabel),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in out)
                        BarItemChip(id: id, on: false, settings: settings),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Positions of what is on screen, which leaves out the empty blocks.
Future<void> _move(
  AppSettings settings,
  List<BarBlock> visible,
  int from,
  int to,
) {
  final all = barBlocks(settings);
  final moved = visible[from];
  final rest = [...visible]..removeAt(from);
  final others = [...all]..remove(moved);
  final at = to >= rest.length ? others.length : others.indexOf(rest[to]);
  return moveBarBlock(settings, moved, at);
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({
    required this.block,
    required this.items,
    required this.settings,
    required this.track,
  });
  final BarBlock block;
  final List<String> items;
  final AppSettings settings;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (tone, _) = barBlockLook(context, block);
    final mark = readableAccent(tone.paper, colors.surface);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: mark, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                MtIcon(Icons.drag_indicator, size: 20, color: mark),
                UiText(
                  block.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: mark,
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [for (final id in items) item(context, id)],
            ),
          ],
        ),
      ),
    );
  }

  Widget item(BuildContext context, String id) {
    final colors = Theme.of(context).colorScheme;
    final always = id == barAlways;
    Widget pill(Widget child) => Container(
      height: 40,
      constraints: const BoxConstraints(maxWidth: 170, minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(widthFactor: 1, child: child),
    );
    final picture = switch (id) {
      'cover' => ToneCover(track, 48),
      'title' => pill(
        Text(
          track?.title ?? ui(context, 'Nome'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: settings.primaryFont,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      'artist' => pill(
        Text(
          track == null
              ? ui(context, 'Artista e álbum')
              : '${track!.mainArtist} · ${track!.album}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5),
        ),
      ),
      'skip' => pill(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MtIcon(Icons.skip_previous, size: 23),
            MtIcon(Icons.skip_next, size: 23),
          ],
        ),
      ),
      'line' => pill(
        SizedBox(
          width: 104,
          child: LinearProgressIndicator(
            value: .4,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
      'times' => pill(
        const Text(
          '0:46 / 2:00',
          maxLines: 1,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
      _ => Container(
        width: always ? 46 : 40,
        height: always ? 46 : 40,
        decoration: BoxDecoration(
          color: always ? colors.primary : colors.surface,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: MtIcon(
            barIcons[id],
            size: always ? 25 : 21,
            color: always
                ? colors.onPrimary
                : id == 'favorite'
                ? colors.primary
                : colors.onSurface,
          ),
        ),
      ),
    };
    final name = ui(context, barItems[id]!.$2);
    if (always) return Tooltip(message: name, child: picture);
    final action = uiFormat(context, 'Tirar $name', 'Take out $name');
    return Tooltip(
      message: action,
      child: Semantics(
        button: true,
        label: action,
        child: InkWell(
          key: ValueKey('bar.item.$id'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => showBarItem(settings, id, false),
          child: ExcludeSemantics(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                picture,
                Positioned(
                  right: -6,
                  top: -7,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: colors.onSurface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.surfaceContainerHighest,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: MtIcon(
                        Icons.close,
                        size: 12,
                        color: colors.surface,
                      ),
                    ),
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

/// A thing of the bar by its name: filled while it is there.
class BarItemChip extends StatelessWidget {
  const BarItemChip({
    super.key,
    required this.id,
    required this.on,
    required this.settings,
  });
  final String id;
  final bool on;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final always = id == barAlways;
    final ink = always
        ? colors.onSurface
        : on
        ? colors.surface
        : colors.onSurface;
    return Semantics(
      toggled: on,
      child: Material(
        color: always
            ? colors.onSurface.withValues(alpha: .14)
            : on
            ? colors.onSurface
            : Colors.transparent,
        shape: StadiumBorder(
          side: on || always
              ? BorderSide.none
              : BorderSide(color: colors.onSurface.withValues(alpha: .3)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('bar.chip.$id'),
          onTap: always ? null : () => showBarItem(settings, id, !on),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 8, always ? 14 : 9, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                UiText(
                  barItems[id]!.$2,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                if (!always)
                  MtIcon(on ? Icons.close : Icons.add, size: 16, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The same choices of [BarOrganizer] as a list, for Settings.
class PlayerBarOrganizer extends StatelessWidget {
  const PlayerBarOrganizer({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final blocks = barBlocks(settings), shown = barShown(settings);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReorderableListView.builder(
            key: const ValueKey('player.organizer'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: blocks.length,
            onReorderItem: (from, to) =>
                moveBarBlock(settings, blocks[from], to),
            itemBuilder: (context, i) => _BlockRow(
              key: ValueKey('player.organizer.${blocks[i].name}'),
              index: i,
              block: blocks[i],
              shown: shown,
              settings: settings,
            ),
          ),
          const Divider(height: 1),
          SettingRow(
            label: 'Tamanho',
            control: MtSegments<String>(
              key: const ValueKey('player.barSize'),
              keyPrefix: 'player.barSize',
              value: settings.visualChoice('bar_size', 'medium'),
              items: {
                'small': uiFormat(context, 'P', 'S'),
                'medium': 'M',
                'large': uiFormat(context, 'G', 'L'),
              },
              onChanged: (value) => settings.updateVisual('bar_size', value),
            ),
          ),
        ],
      );
    },
  );
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({
    super.key,
    required this.index,
    required this.block,
    required this.shown,
    required this.settings,
  });
  final int index;
  final BarBlock block;
  final Set<String> shown;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (tone, icon) = barBlockLook(context, block);
    final chips = Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final id in block.items)
          BarItemChip(id: id, on: shown.contains(id), settings: settings),
      ],
    );
    final head = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReorderableDragStartListener(
          index: index,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
              child: MtIcon(
                Icons.drag_indicator,
                size: 22,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(color: tone.paper, shape: BoxShape.circle),
          child: SizedBox.square(
            dimension: 40,
            child: Center(child: MtIcon(icon, size: 21, color: tone.ink)),
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: 92 * letterGrowth(context),
          child: UiText(block.label, style: settingLabel),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: MediaQuery.sizeOf(context).width < 900
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [head, chips],
                )
              : Row(
                  children: [
                    head,
                    const SizedBox(width: 12),
                    Expanded(child: chips),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The looks of the bar, each one as it is with the blocks of the person.
class BarStyleChoices extends StatelessWidget {
  const BarStyleChoices({
    super.key,
    required this.settings,
    required this.preview,
  });
  final AppSettings settings;
  final Widget Function(String style) preview;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final columns = box.maxWidth >= 860 ? 2 : 1;
      final width =
          ((box.maxWidth - gap * (columns - 1)) / columns * 10).floor() / 10;
      final colors = Theme.of(context).colorScheme;
      final value = barStyle(settings);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final entry in barStyles.entries)
            SizedBox(
              width: width,
              height: math.max(106, 46 + width * .094),
              child: Semantics(
                button: true,
                selected: entry.key == value,
                label: ui(context, entry.value),
                child: Material(
                  color: colors.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: BorderSide(
                      width: entry.key == value ? 3 : 1,
                      color: entry.key == value
                          ? colors.primary
                          : colors.outlineVariant,
                    ),
                  ),
                  child: InkWell(
                    key: ValueKey('bar_style.${entry.key}'),
                    onTap: settings.saving
                        ? null
                        : () => settings.updateVisual('bar_style', entry.key),
                    child: ExcludeSemantics(
                      child: Stack(
                        children: [
                          Positioned(
                            left: 20,
                            right: 46,
                            top: 12,
                            child: UiText(
                              entry.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (entry.key == value)
                            Positioned(
                              right: 16,
                              top: 11,
                              child: MtIcon(
                                Icons.check,
                                size: 20,
                                color: colors.primary,
                              ),
                            ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: IgnorePointer(child: preview(entry.key)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

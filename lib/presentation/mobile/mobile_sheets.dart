import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/track.dart';
import '../../library/intelligent_queue.dart';
import '../../lyrics/lyrics_view.dart';
import '../design_icon.dart';
import '../ui_language.dart';
import 'mobile_host.dart';
import 'mobile_style.dart';

/// A panel from the bottom edge that follows playback and settings.
Future<void> showMobileSheet(
  BuildContext context,
  MobileHost host, {
  required String title,
  required Widget Function(BuildContext) builder,
  double? heightFactor,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
  builder: (context) {
    final body = ListenableBuilder(
      listenable: Listenable.merge([host.player, host.settings]),
      builder: (context, _) => builder(context),
    );
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: UiText(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mobileTitle(context, 22),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.pop(context),
            child: const UiText('Fechar'),
          ),
        ],
      ),
    );
    return heightFactor == null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              header,
              Flexible(child: SingleChildScrollView(child: body)),
            ],
          )
        : FractionallySizedBox(
            heightFactor: heightFactor,
            child: Column(children: [header, Expanded(child: body)]),
          );
  },
);

String _flowState(BuildContext context, MobileHost host) {
  final flow = host.settings.smartFlowEnabled;
  final queue = host.settings.intelligentQueueEnabled;
  if (flow && queue) return 'Flow + ${ui(context, 'Fila')}';
  if (flow) return 'Smart Flow';
  if (queue) return ui(context, 'Fila inteligente');
  return uiFormat(context, 'desligado', 'off');
}

Future<void> showQueueSheet(BuildContext context, MobileHost host) =>
    showMobileSheet(
      context,
      host,
      title: 'Fila',
      heightFactor: .88,
      builder: (context) {
        final player = host.player;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: UiText(
                'Segure e arraste para reordenar. Deslize para remover.',
                style: mobileMuted(context),
              ),
            ),
            Expanded(
              child: player.queue.isEmpty
                  ? const Center(child: UiText('A fila está vazia.'))
                  : ReorderableListView.builder(
                      key: const ValueKey('mobile.queue'),
                      buildDefaultDragHandles: false,
                      itemCount: player.queue.length,
                      onReorderItem: (oldIndex, newIndex) {
                        player.reorderQueue(oldIndex, newIndex);
                        unawaited(host.saveQueue());
                      },
                      itemBuilder: (context, index) {
                        final track = player.queue[index];
                        final key = player.queueKeys[index];
                        return Dismissible(
                          key: ValueKey('mobile.queue.$key'),
                          confirmDismiss: (_) async {
                            final at = player.queueKeys.indexOf(key);
                            if (at >= 0) {
                              await player.removeQueueEntry(at);
                              await host.saveQueue();
                            }
                            // The list rebuilds from the queue itself.
                            return false;
                          },
                          background: ColoredBox(
                            color: Theme.of(context).colorScheme.errorContainer,
                          ),
                          child: ReorderableDelayedDragStartListener(
                            index: index,
                            child: ListTile(
                              contentPadding: const EdgeInsets.only(
                                left: 20,
                                right: 8,
                              ),
                              leading: MobileCover(
                                track: track,
                                covers: host.covers,
                                revision: host.revision,
                                size: 44,
                                radius: 8,
                              ),
                              title: MobileLabel(
                                track.title,
                                track.artist,
                                highlight: index == player.queueIndex,
                              ),
                              trailing: ReorderableDragStartListener(
                                index: index,
                                child: const SizedBox.square(
                                  dimension: 48,
                                  child: Center(
                                    child: MtIcon(Icons.drag_handle),
                                  ),
                                ),
                              ),
                              onTap: () => unawaited(
                                host.play(
                                  List.of(player.queue),
                                  index,
                                  title: player.queueTitle,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showFlowSheet(context, host),
                    child: Text(
                      '${ui(context, 'Play contínuo')}: ${_flowState(context, host)}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  MobileButton(
                    label: 'Salvar como playlist',
                    onPressed: player.queue.isEmpty
                        ? null
                        : () => unawaited(host.saveQueueAsPlaylist()),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );

Future<void> showLyricsSheet(BuildContext context, MobileHost host) =>
    showMobileSheet(
      context,
      host,
      title: 'Letras',
      heightFactor: .88,
      builder: (context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: UiText(
              'Toque em uma linha para pular até ela.',
              style: mobileMuted(context),
            ),
          ),
          Expanded(
            child: LyricsView(
              controller: host.player,
              settings: host.settings,
              loader: host.lyrics,
              activeColor: mobileHighlight(context),
            ),
          ),
        ],
      ),
    );

Future<void> showFlowSheet(BuildContext context, MobileHost host) =>
    showMobileSheet(
      context,
      host,
      title: 'Play contínuo',
      builder: (context) {
        final settings = host.settings;
        Widget group(
          String name,
          String help,
          String enabledKey,
          bool enabled,
          String modeKey,
          String mode,
          Map<String, String> modes,
        ) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MobileSwitch(
              label: name,
              help: help,
              value: enabled,
              onChanged: (value) =>
                  unawaited(settings.updateVisual(enabledKey, value)),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in modes.entries)
                  ChoiceChip(
                    label: UiText(entry.value),
                    selected: mode == entry.key,
                    onSelected: (_) async {
                      await settings.updateVisual(modeKey, entry.key);
                      await settings.updateVisual(enabledKey, true);
                    },
                  ),
              ],
            ),
          ],
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              group(
                'Fila inteligente',
                'Continua quando a fila termina.',
                'smart_play',
                settings.intelligentQueueEnabled,
                'continuous_mode',
                settings.intelligentQueueMode,
                intelligentQueueModes,
              ),
              const Divider(height: 32),
              group(
                'Smart Flow',
                'Intercala sugestões entre as músicas.',
                'smart_flow',
                settings.smartFlowEnabled,
                'smart_flow_mode',
                settings.smartFlowMode,
                smartFlowModes,
              ),
            ],
          ),
        );
      },
    );

Future<void> showTimerSheet(BuildContext context, MobileHost host) =>
    showMobileSheet(
      context,
      host,
      title: 'Timer para dormir',
      builder: (context) {
        final player = host.player;
        Widget choice(String label, bool selected, VoidCallback onTap) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                selected: selected,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                title: UiText(label),
                trailing: selected ? const MtIcon(Icons.check_circle) : null,
                onTap: onTap,
              ),
            );
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              choice('Desligado', !player.sleeping, player.setSleepTimer),
              for (final minutes in const [15, 30, 45, 60])
                choice(
                  '$minutes min',
                  player.sleepDelay?.inMinutes == minutes,
                  () => player.setSleepTimer(
                    delay: Duration(minutes: minutes),
                  ),
                ),
              choice(
                'Fim da faixa',
                player.sleepAfterTrack,
                () => player.setSleepTimer(afterTrack: true),
              ),
            ],
          ),
        );
      },
    );

Future<void> showTrackSheet(
  BuildContext context,
  MobileHost host,
  Track track, {
  required ValueChanged<String> openAlbum,
  required VoidCallback openEqualizer,
}) => showMobileSheet(
  context,
  host,
  title: 'Ações',
  builder: (context) {
    final actions = {
      'next': 'Tocar a seguir',
      'queue': 'Adicionar à fila',
      'playlist': 'Adicionar à playlist',
      'offline': 'Disponibilizar offline',
      'favorite': host.favorites.contains(track.id)
          ? 'Remover favorito'
          : 'Favoritar',
      if (track.album.isNotEmpty) 'album': 'Ir para álbum',
      if (track.artist.isNotEmpty) 'artist': 'Ir para artista',
      'mix': 'Iniciar mix a partir deste item',
      'radio': 'Iniciar rádio a partir deste item',
      'details': 'Detalhes da faixa',
      'edit': 'Editar informações no catálogo',
      (track.libraryHidden ? 'unhide' : 'hide'): track.libraryHidden
          ? 'Reexibir na biblioteca'
          : 'Ocultar da biblioteca',
      'equalizer': 'Equalizador',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: MobileLabel(track.title, track.artist),
        ),
        const SizedBox(height: 8),
        for (final entry in actions.entries)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: UiText(entry.value),
            onTap: () {
              Navigator.pop(context);
              switch (entry.key) {
                case 'album':
                  openAlbum(track.id);
                case 'equalizer':
                  openEqualizer();
                default:
                  unawaited(host.trackAction(track, entry.key));
              }
            },
          ),
        const SizedBox(height: 16),
      ],
    );
  },
);

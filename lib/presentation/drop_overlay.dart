import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../platform/incoming_files.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// What each half of the window does with what is dropped on it.
enum DropChoice { play, queue, library, save }

/// Shows, over the page and out of focus, the two things that can be done
/// with the music being dragged. The side under the pointer is the chosen one.
class DropOverlay extends StatefulWidget {
  const DropOverlay({
    super.key,
    required this.files,
    required this.onChoice,
    required this.child,
  });
  final IncomingFiles files;
  final void Function(DraggedFiles files, DropChoice choice) onChoice;
  final Widget child;

  @override
  State<DropOverlay> createState() => _DropOverlayState();
}

class _DropOverlayState extends State<DropOverlay> {
  @override
  void initState() {
    super.initState();
    widget.files.onDrop = drop;
  }

  @override
  void didUpdateWidget(DropOverlay old) {
    super.didUpdateWidget(old);
    if (!identical(old.files, widget.files)) old.files.onDrop = null;
    widget.files.onDrop = drop;
  }

  @override
  void dispose() {
    if (widget.files.onDrop == drop) widget.files.onDrop = null;
    super.dispose();
  }

  static List<DropChoice> choices(DraggedFiles files) => files.folder
      ? const [DropChoice.library, DropChoice.play]
      : files.playlist
      ? const [DropChoice.play, DropChoice.save]
      : const [DropChoice.play, DropChoice.queue];

  DropChoice chosen(DraggedFiles files, Offset at) {
    final width = MediaQuery.sizeOf(context).width;
    return choices(files)[at.dx < width / 2 ? 0 : 1];
  }

  void drop(DraggedFiles files, Offset at) {
    if (mounted) widget.onChoice(files, chosen(files, at));
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      ListenableBuilder(
        listenable: widget.files,
        builder: (context, _) {
          final files = widget.files.dragged;
          if (files == null) return const SizedBox.shrink();
          final active = chosen(files, widget.files.pointer);
          final narrow = MediaQuery.sizeOf(context).width < 740;
          return Positioned.fill(
            key: const ValueKey('drop.overlay'),
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Material(
                  color: const Color(0xb30c0f10),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      narrow ? 20 : 64,
                      56,
                      narrow ? 20 : 64,
                      40,
                    ),
                    child: Column(
                      children: [
                        Text(
                          name(context, files),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: displayStyle(
                            narrow ? 24 : 34,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: 1120,
                                maxHeight: 440,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final (i, choice)
                                      in choices(files).indexed) ...[
                                    if (i > 0) const SizedBox(width: 24),
                                    Expanded(
                                      child: _Side(
                                        key: ValueKey('drop.${choice.name}'),
                                        choice: choice,
                                        folder: files.folder,
                                        active: choice == active,
                                        narrow: narrow,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        UiText(
                          uiFormat(
                            context,
                            'Solte em um dos lados. Esc cancela.',
                            'Drop on one of the sides. Esc cancels.',
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ],
  );

  String name(BuildContext context, DraggedFiles files) {
    if (files.paths.length == 1) return p.basename(files.paths.single);
    final n = files.paths.length;
    return files.folder
        ? uiFormat(context, '$n pastas', '$n folders')
        : files.playlist
        ? uiFormat(context, '$n playlists', '$n playlists')
        : uiFormat(context, '$n músicas', '$n songs');
  }
}

class _Side extends StatelessWidget {
  const _Side({
    super.key,
    required this.choice,
    required this.folder,
    required this.active,
    required this.narrow,
  });
  final DropChoice choice;
  final bool folder, active, narrow;

  @override
  Widget build(BuildContext context) {
    final tone = switch (choice) {
      DropChoice.play => accentTone(context),
      DropChoice.queue => violetTone,
      DropChoice.library || DropChoice.save => tealTone,
    };
    final (icon, title, detail) = switch (choice) {
      DropChoice.play when folder => (
        Icons.play_arrow,
        uiFormat(context, 'Só tocar', 'Just play'),
        uiFormat(
          context,
          'A pasta não entra na biblioteca.',
          'The folder does not enter the library.',
        ),
      ),
      DropChoice.play => (
        Icons.play_arrow,
        uiFormat(context, 'Tocar agora', 'Play now'),
        uiFormat(
          context,
          'Troca o que está na fila.',
          'Replaces what is in the queue.',
        ),
      ),
      DropChoice.queue => (
        Icons.queue_music,
        uiFormat(context, 'Pôr na fila', 'Add to the queue'),
        uiFormat(
          context,
          'Toca depois do que já está nela.',
          'Plays after what is already there.',
        ),
      ),
      DropChoice.save => (
        Icons.playlist_add,
        uiFormat(context, 'Guardar em Playlists', 'Save in Playlists'),
        uiFormat(
          context,
          'Entra na sua lista, com o nome que tem no arquivo.',
          'Joins your playlists, with the name it has in the file.',
        ),
      ),
      DropChoice.library => (
        Icons.library_add,
        uiFormat(context, 'Adicionar à biblioteca', 'Add to the library'),
        uiFormat(
          context,
          'A pasta vira uma fonte, sincronizada como as outras.',
          'The folder becomes a source, synced like the others.',
        ),
      ),
    };
    return AnimatedOpacity(
      opacity: active ? 1 : .62,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 120),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.paper,
          borderRadius: BorderRadius.circular(38),
          border: Border.all(
            color: active ? Colors.white : Colors.transparent,
            width: 4,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(narrow ? 20 : 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: FittedBox(
                    child: MtIcon(icon, size: narrow ? 56 : 88, color: tone.ink),
                  ),
                ),
              ),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: displayStyle(
                  narrow ? 24 : 40,
                  color: tone.ink,
                  height: 1.08,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                detail,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: narrow ? 13 : 16,
                  height: 1.35,
                  color: tone.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import '../presentation/text_sizes.dart';
import '../presentation/design_tokens.dart';
import 'package:flutter/material.dart';

import '../presentation/design_icon.dart';

import 'package:flutter/rendering.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';
import 'lyrics.dart';
import 'lyrics_loader.dart';
import '../domain/track.dart';
import '../presentation/ui_language.dart';

class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.controller,
    required this.settings,
    this.loader,
    this.immersive = false,
    this.large = false,
    this.dim,
    this.menu = true,
    this.centered = false,
    this.start = 0,
  });

  /// Bumped by [LyricsMenu] to read the lyrics again.
  static final refresh = ValueNotifier<int>(0);

  /// Whether the options go over the lines; a page can keep [LyricsMenu]
  /// among its own buttons.
  final bool menu;

  /// Big lines in the middle, for a page that is only lyrics.
  final bool centered;

  /// Room above the first big line.
  final double start;
  final bool immersive;

  /// The subject of the page: big lines, as tall as each one needs, with the
  /// options in a menu.
  final bool large;

  /// Color of the lines that are not being sung.
  final Color? dim;
  final PlayerController controller;
  final AppSettings settings;
  final Future<LyricsDocument?> Function(Track, bool)? loader;
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final scroll = ScrollController();
  Future<LyricsDocument?>? document;
  String? loadedId;
  int lastActive = -2;
  bool exploring = false;
  @override
  void initState() {
    super.initState();
    LyricsView.refresh.addListener(reload);
    updateTrack();
  }

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    updateTrack();
  }

  void updateTrack() {
    final track = widget.controller.current;
    final identity = track == null
        ? null
        : '${track.id}|${track.revision}|${track.localPath}|${widget.controller.duration.inSeconds}';
    if (identity == loadedId) return;
    loadedId = identity;
    document = track == null
        ? null
        : widget.loader?.call(track, false) ?? loadLocalLyrics(track);
    exploring = false;
    lastActive = -2;
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void reload() {
    final track = widget.controller.current;
    if (track != null) {
      setState(
        () => document =
            widget.loader?.call(track, true) ?? loadLocalLyrics(track),
      );
    }
  }

  @override
  void dispose() {
    LyricsView.refresh.removeListener(reload);
    scroll.dispose();
    super.dispose();
  }

  final measured = <(String, double, double), double>{};

  /// Height of [text] in [style], over as many lines as it needs.
  double lineHeight(BuildContext context, String text, TextStyle style, double width) {
    if (measured.length > 800) measured.clear();
    return measured.putIfAbsent((text, style.fontSize!, width), () {
      final painter = TextPainter(
        text: TextSpan(text: text.isEmpty ? '♪' : text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextSizes.system(context),
        maxLines: 4,
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      return height;
    });
  }

  void reveal(int index, double height, double extent, {double? at}) {
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final target =
          ((at ?? index * extent) - (widget.immersive ? 0 : height * .30))
              .clamp(0.0, scroll.position.maxScrollExtent);
      if (widget.settings.visualBool('reduce_motion', fallback: false) ||
          MediaQuery.disableAnimationsOf(context)) {
        scroll.jumpTo(target);
      } else {
        scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      widget.controller,
      widget.controller.progress,
    ]),
    builder: (context, _) => buildLyrics(context),
  );

  Widget buildLyrics(BuildContext context) {
    updateTrack();
    if (document == null) {
      return const Center(
        child: UiText('Selecione uma faixa para ver a letra.'),
      );
    }
    return FutureBuilder<LyricsDocument?>(
      future: document,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: reload,
              icon: const MtIcon(Icons.refresh),
              label: const UiText(
                'Não foi possível carregar a letra. Tentar novamente',
              ),
            ),
          );
        }
        final lyrics = snapshot.data;
        if (lyrics == null) {
          return Center(
            child: TextButton.icon(
              onPressed: reload,
              icon: const MtIcon(Icons.refresh),
              label: const UiText(
                'Nenhuma letra encontrada. Coloque um LRC/TXT ao lado do áudio ou inclua a letra nas tags. Tentar novamente',
              ),
            ),
          );
        }
        final offset = Duration(
          milliseconds: widget.settings.lyricsOffset(
            widget.controller.current!.id,
          ),
        );
        final position = widget.controller.position;
        final active = lyrics.activeIndex(position, adjustment: offset);
        return Column(
          children: [
            if ((widget.immersive || widget.large) && widget.menu)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (offset != Duration.zero && lyrics.synchronized)
                    Text(
                      '${ui(context, 'Ajuste')}: ${offset.inMilliseconds} ms',
                      style: TextStyle(
                        fontSize: 13,
                        color:
                            widget.dim ??
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  LyricsMenu(controller: widget.controller, settings: widget.settings),
                ],
              )
            else if (!widget.immersive && !widget.large)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (lyrics.source != null) Text('${ui(context, 'Letra')} · ${lyrics.source}'),
                  IconButton(
                    tooltip: ui(context, 'Atualizar letras'),
                    onPressed: reload,
                    icon: const MtIcon(Icons.refresh),
                  ),
                ],
              ),
            if (!widget.immersive && !widget.large && lyrics.synchronized)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: ui(context, 'Adiantar letra em 250 ms'),
                    onPressed: () => widget.settings.setLyricsOffset(
                      widget.controller.current!.id,
                      offset.inMilliseconds - 250,
                    ),
                    icon: const MtIcon(Icons.remove),
                  ),
                  Text('${ui(context, 'Ajuste')}: ${offset.inMilliseconds} ms'),
                  IconButton(
                    tooltip: ui(context, 'Atrasar letra em 250 ms'),
                    onPressed: () => widget.settings.setLyricsOffset(
                      widget.controller.current!.id,
                      offset.inMilliseconds + 250,
                    ),
                    icon: const MtIcon(Icons.add),
                  ),
                  TextButton(
                    onPressed: () => widget.settings.setLyricsOffset(
                      widget.controller.current!.id,
                      0,
                    ),
                    child: const UiText('Zerar ajuste'),
                  ),
                ],
              )
            else if (!widget.immersive && !widget.large)
              const Padding(
                padding: EdgeInsets.all(8),
                child: UiText('Letra sem sincronização'),
              ),
            if (exploring && lyrics.synchronized)
              TextButton(
                onPressed: () {
                  setState(() {
                    exploring = false;
                    lastActive = -2;
                  });
                },
                child: const UiText('Voltar à letra atual'),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (widget.large) {
                    return largeLines(context, constraints, lyrics, active, offset);
                  }
                  final extent =
                      (widget.settings.visualNumber('lyrics_font', 26) *
                              widget.settings.visualNumber(
                                'lyrics_spacing',
                                1.25,
                              ) *
                              (widget.immersive ? 1.5 : 2) +
                          (widget.immersive ? 24 : 48)) *
                      MediaQuery.textScalerOf(context).scale(1);
                  if (active != lastActive &&
                      !exploring &&
                      widget.settings.visualBool('lyrics_auto_scroll')) {
                    lastActive = active;
                    reveal(active, constraints.maxHeight, extent);
                  }
                  return NotificationListener<UserScrollNotification>(
                    onNotification: (notification) {
                      if (notification.direction != ScrollDirection.idle &&
                          !exploring) {
                        setState(() => exploring = true);
                      }
                      return false;
                    },
                    child: ListView.builder(
                      controller: scroll,
                      padding: widget.immersive
                          ? EdgeInsets.symmetric(
                              vertical: constraints.maxHeight * .35,
                            )
                          : null,
                      itemExtent: lyrics.synchronized ? extent : null,
                      itemCount: lyrics.lines.length,
                      itemBuilder: (context, index) {
                        final line = lyrics.lines[index];
                        final current = index == active;
                        final textColor = current || !lyrics.synchronized
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: .46);
                        final effective = position - lyrics.offset - offset;
                        return InkWell(
                          onTap: line.at == null
                              ? null
                              : () {
                                  exploring = false;
                                  lastActive = -2;
                                  final target =
                                      line.at! + lyrics.offset + offset;
                                  widget.controller.seek(
                                    target < Duration.zero
                                        ? Duration.zero
                                        : target,
                                  );
                                },
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical:
                                  ((widget.settings.visualNumber(
                                                'lyrics_spacing',
                                                1.25,
                                              ) -
                                              .8) *
                                          24)
                                      .clamp(2.0, 24.0),
                            ),
                            child: Align(
                              alignment: widget.immersive
                                  ? Alignment.center
                                  : Alignment.centerLeft,
                              child: line.words.isEmpty
                                  ? Text(
                                      line.text.isEmpty ? '♪' : line.text,
                                      textScaler: TextSizes.system(context),
                                      textAlign: widget.immersive
                                          ? TextAlign.center
                                          : TextAlign.start,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize:
                                            widget.settings.visualNumber(
                                              'lyrics_font',
                                              26,
                                            ) *
                                            (current ? 1 : .85),
                                        height: widget.settings.visualNumber(
                                          'lyrics_spacing',
                                          1.25,
                                        ),
                                        fontWeight: FontWeight.w700,
                                        fontFamily: MtDesign.headingFont,
                                        color: textColor,
                                      ),
                                    )
                                  : Text.rich(
                                      TextSpan(
                                        children: [
                                          for (
                                            var w = 0;
                                            w < line.words.length;
                                            w++
                                          )
                                            TextSpan(
                                              text: line.words[w].text,
                                              style: TextStyle(
                                                color:
                                                    current &&
                                                        effective >=
                                                            line.words[w].at &&
                                                        (w + 1 ==
                                                                line
                                                                    .words
                                                                    .length ||
                                                            effective <
                                                                line
                                                                    .words[w +
                                                                        1]
                                                                    .at)
                                                    ? Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                    : textColor,
                                              ),
                                            ),
                                        ],
                                      ),
                                      textAlign: widget.immersive
                                          ? TextAlign.center
                                          : TextAlign.start,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: widget.settings.visualNumber(
                                          'lyrics_font',
                                          26,
                                        ),
                                        height: widget.settings.visualNumber(
                                          'lyrics_spacing',
                                          1.25,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// The lines of the page: the one being sung bigger, the others softer.
  Widget largeLines(
    BuildContext context,
    BoxConstraints box,
    LyricsDocument lyrics,
    int active,
    Duration offset,
  ) {
    final colors = Theme.of(context).colorScheme;
    // The size chosen in Settings, in proportion to the room of the page.
    final base =
        widget.settings.visualNumber('lyrics_font', 26) *
        (box.maxWidth / 490).clamp(.66, widget.centered ? 1.8 : 1.65);
    final spacing = widget.settings.visualNumber('lyrics_spacing', 1.25);
    TextStyle style(bool current) => TextStyle(
      fontSize: current && lyrics.synchronized ? base * 1.4 : base,
      height: 1.14,
      fontWeight: current ? FontWeight.w800 : FontWeight.w700,
      fontFamily: MtDesign.headingFont,
      letterSpacing: -base * .01,
      color: current || !lyrics.synchronized
          ? colors.onSurface
          : widget.dim ?? colors.onSurface.withValues(alpha: .5),
    );
    final gap = base * .72 * spacing / 1.25;
    final width = box.maxWidth - 40;
    double heightOf(int index) =>
        lineHeight(
          context,
          lyrics.lines[index].text,
          style(index == active),
          width,
        ) +
        gap;
    if (active != lastActive &&
        !exploring &&
        widget.settings.visualBool('lyrics_auto_scroll')) {
      lastActive = active;
      var at = 0.0;
      for (var i = 0; i < active; i++) {
        at += heightOf(i);
      }
      reveal(active, box.maxHeight, 0, at: at);
    }
    final position = widget.controller.position - lyrics.offset - offset;
    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        if (notification.direction != ScrollDirection.idle && !exploring) {
          setState(() => exploring = true);
        }
        return false;
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView.builder(
          key: const ValueKey('lyrics.large'),
          controller: scroll,
          padding: EdgeInsets.only(
            top: widget.start,
            bottom: box.maxHeight * .5,
          ),
          itemExtentBuilder: (index, _) =>
              index < lyrics.lines.length ? heightOf(index) : null,
          itemCount: lyrics.lines.length,
          itemBuilder: (context, index) {
            final line = lyrics.lines[index];
            final current = index == active;
            final look = style(current);
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: line.at == null
                  ? null
                  : () {
                      exploring = false;
                      lastActive = -2;
                      final target = line.at! + lyrics.offset + offset;
                      widget.controller.seek(
                        target < Duration.zero ? Duration.zero : target,
                      );
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: widget.centered
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: Text.rich(
                    textAlign: widget.centered
                        ? TextAlign.center
                        : TextAlign.start,
                    line.words.isEmpty || !current
                        ? TextSpan(text: line.text.isEmpty ? '♪' : line.text)
                        : TextSpan(
                            children: [
                              // What was not sung yet waits in the soft color.
                              for (final word in line.words)
                                TextSpan(
                                  text: word.text,
                                  style: TextStyle(
                                    color: position >= word.at
                                        ? colors.onSurface
                                        : widget.dim ??
                                              colors.onSurface.withValues(
                                                alpha: .5,
                                              ),
                                  ),
                                ),
                            ],
                          ),
                    textScaler: TextSizes.system(context),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: look,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The options of the lyrics: read them again and move them in time.
class LyricsMenu extends StatelessWidget {
  const LyricsMenu({
    super.key,
    required this.controller,
    required this.settings,
    this.outlined = false,
    this.color,
  });
  final Color? color;
  final PlayerController controller;
  final AppSettings settings;

  /// With a ring, beside other buttons of a page.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final ink = mtAccentText(context);
    return PopupMenuButton<String>(
      key: const ValueKey('lyrics.menu'),
      tooltip: ui(context, 'Opções das letras'),
      enabled: controller.current != null,
      icon: MtIcon(Icons.more_horiz, color: color ?? (outlined ? ink : null)),
      style: outlined
          ? IconButton.styleFrom(
              minimumSize: const Size(38, 38),
              maximumSize: const Size(38, 38),
              padding: EdgeInsets.zero,
              side: BorderSide(color: ink),
            )
          : null,
      onSelected: (action) {
        final id = controller.current?.id;
        if (id == null) return;
        if (action == 'refresh') {
          LyricsView.refresh.value++;
          return;
        }
        settings.setLyricsOffset(
          id,
          action == 'reset'
              ? 0
              : settings.lyricsOffset(id) + (action == 'earlier' ? -250 : 250),
        );
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'refresh', child: UiText('Atualizar letras')),
        PopupMenuItem(
          value: 'earlier',
          child: UiText('Adiantar letra em 250 ms'),
        ),
        PopupMenuItem(value: 'later', child: UiText('Atrasar letra em 250 ms')),
        PopupMenuItem(value: 'reset', child: UiText('Zerar ajuste')),
      ],
    );
  }
}

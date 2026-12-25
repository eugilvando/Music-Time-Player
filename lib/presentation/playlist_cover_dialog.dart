import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/artwork.dart' show maxArtworkBytes, validatedArtwork;
import '../library/playlist_cover.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'bounded_artwork.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'playlist_cover_art.dart';
import 'playlist_covers.dart';
import 'playlist_folder_panel.dart' show playlistCoverFrom;
import 'settings_controls.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// A picture of the person, light enough for the library. Null when none was
/// chosen.
Future<Uint8List?> pickPlaylistPicture() async {
  final file = await openFile(
    acceptedTypeGroups: [
      const XTypeGroup(label: 'Imagem', extensions: ['png', 'jpg', 'jpeg']),
    ],
  );
  if (file == null) return null;
  const refused = FormatException(
    'Use uma imagem PNG ou JPEG de até 4 MB.',
  );
  if (await file.length() > maxArtworkBytes) throw refused;
  final bytes = await file.readAsBytes();
  if (validatedArtwork(bytes) == null) throw refused;
  return await playlistCoverFrom(bytes) ?? (throw refused);
}

/// The names of the models and of the colors.
String _model(BuildContext context, CoverModel model) => switch (model) {
  CoverModel.disc => uiFormat(context, 'Disco', 'Disc'),
  CoverModel.albums => uiFormat(context, 'Capas', 'Covers'),
  CoverModel.name => uiFormat(context, 'Nome', 'Name'),
  CoverModel.artist => uiFormat(context, 'Artista', 'Artist'),
  CoverModel.mosaic => uiFormat(context, 'Mosaico', 'Mosaic'),
  CoverModel.bars => uiFormat(context, 'Barras', 'Bars'),
  CoverModel.tape => uiFormat(context, 'Fita', 'Tape'),
  CoverModel.poster => uiFormat(context, 'Cartaz', 'Poster'),
  CoverModel.letter => uiFormat(context, 'Letra', 'Letter'),
  CoverModel.duotone => uiFormat(context, 'Duas cores', 'Two colors'),
  CoverModel.horizon => uiFormat(context, 'Horizonte', 'Horizon'),
};

/// The name of one of [coverTones].
String coverColorName(BuildContext context, int color) => [
  uiFormat(context, 'Roxo', 'Purple'),
  uiFormat(context, 'Coral', 'Coral'),
  uiFormat(context, 'Amarelo', 'Yellow'),
  uiFormat(context, 'Verde', 'Green'),
  uiFormat(context, 'Azul', 'Blue'),
  uiFormat(context, 'Rosa', 'Pink'),
  uiFormat(context, 'Limão', 'Lime'),
  uiFormat(context, 'Preto', 'Black'),
  uiFormat(context, 'Laranja', 'Orange'),
  uiFormat(context, 'Vinho', 'Wine'),
  uiFormat(context, 'Turquesa', 'Turquoise'),
  uiFormat(context, 'Céu', 'Sky'),
  uiFormat(context, 'Lavanda', 'Lavender'),
  uiFormat(context, 'Floresta', 'Forest'),
  uiFormat(context, 'Terra', 'Earth'),
  uiFormat(context, 'Areia', 'Sand'),
][color];

/// What came of the window of the cover: a style or a picture.
typedef CoverChoice = ({CoverStyle? style, Uint8List? picture});

/// Generates the cover of a playlist that exists, and offers to take it back.
/// True when it changed.
Future<bool> showPlaylistCover(
  BuildContext context, {
  required PlaylistCovers covers,
  required int id,
  required String name,
}) async {
  final before = await covers.styleOf(id);
  final stuff = await covers.stuffOf(await covers.tracksOf(id));
  try {
    if (!context.mounted) return false;
    final start =
        before ?? CoverStyle(color: covers.nextColor());
    final chosen = await showDialog<CoverChoice>(
      context: context,
      builder: (_) => PlaylistCoverDialog(
        covers: covers,
        name: name,
        stuff: stuff,
        style: start.model == null
            ? stuff.another(start, covers.random)
            : start,
      ),
    );
    if (chosen == null || !context.mounted) return false;
    final own = await covers.folderPicture(id);
    if (!context.mounted) return false;
    if (own != null) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (_) => FolderPictureDialog(
          before: own,
          after: chosen.picture == null
              ? PlaylistCoverArt(
                  style: chosen.style!,
                  name: name,
                  stuff: stuff,
                  songs: covers.songs(stuff.count),
                )
              : BoundedArtwork(chosen.picture!),
          made: chosen.picture == null,
        ),
      );
      if (yes != true || !context.mounted) return false;
      await covers.folder?.call()?.takePicture(id);
    }
    final Future<void> Function() undo;
    if (chosen.style case final style?) {
      undo = await covers.use(id, name, style);
    } else {
      final picture = await covers.store.playlistCover(id);
      await covers.store.setPlaylistCover(id, chosen.picture);
      undo = () => covers.store.setPlaylistCover(
        id,
        picture,
        made: before?.encode(),
      );
    }
    if (context.mounted) {
      Undo.offer(
        ScaffoldMessenger.maybeOf(context),
        own == null
            ? uiFormat(context, 'Capa trocada', 'Cover changed')
            : uiFormat(
                context,
                'Capa trocada e salva na pasta',
                'Cover changed and saved in the folder',
              ),
        undo,
      );
    }
    return true;
  } finally {
    // The window may still be leaving the screen.
    Timer(const Duration(seconds: 1), stuff.dispose);
  }
}

class PlaylistCoverDialog extends StatefulWidget {
  const PlaylistCoverDialog({
    super.key,
    required this.covers,
    required this.name,
    required this.stuff,
    required this.style,
  });
  final PlaylistCovers covers;
  final String name;
  final CoverStuff stuff;
  final CoverStyle style;
  @override
  State<PlaylistCoverDialog> createState() => _PlaylistCoverDialogState();
}

class _PlaylistCoverDialogState extends State<PlaylistCoverDialog> {
  late CoverStyle style = widget.style;
  String? problem;
  bool busy = false;
  String get songs => widget.covers.songs(widget.stuff.count);

  Future<void> run(Future<void> Function() act) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await act();
    } on FormatException catch (failure) {
      problem = failure.message;
    } catch (_) {
      problem = 'Não foi possível salvar a imagem.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> save() => run(() async {
    final location = await getSaveLocation(
      suggestedName:
          '${widget.name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ').trim()}.png',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'PNG', extensions: ['png']),
      ],
    );
    if (location == null) return;
    await XFile.fromData(
      await PlaylistCoverPainter(
        style: style,
        name: widget.name,
        stuff: widget.stuff,
        songs: songs,
      ).png(1080),
      mimeType: 'image/png',
    ).saveTo(location.path);
  });

  Future<void> picture() => run(() async {
    final picture = await pickPlaylistPicture();
    if (picture == null || !mounted) return;
    Navigator.pop<CoverChoice>(context, (style: null, picture: picture));
  });

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: UiText(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= 900;
    final side = wide ? math.min(400.0, screen.height - 330) : 220.0;
    final art = SizedBox(
      width: math.max(180, side),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlaylistCoverArt(
            key: const ValueKey('cover.preview'),
            style: style,
            name: widget.name,
            stuff: widget.stuff,
            songs: songs,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('cover.another'),
            onPressed: () => setState(
              () => style = widget.stuff.another(style, widget.covers.random),
            ),
            icon: const MtIcon(Icons.shuffle, size: 18),
            label: const UiText('Outra'),
          ),
        ],
      ),
    );
    Border ring(bool on) => Border.all(
      width: 3,
      color: on ? colors.onSurface : Colors.transparent,
    );
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading('Modelo'),
        Wrap(
          spacing: 6,
          runSpacing: 10,
          children: [
            for (final model in CoverModel.values)
              if (widget.stuff.has(model))
                Semantics(
                  button: true,
                  selected: style.model == model,
                  child: InkWell(
                    key: ValueKey('cover.model.${model.name}'),
                    borderRadius: BorderRadius.circular(18),
                    onTap: () =>
                        setState(() => style = style.copy(model: model)),
                    child: Column(
                      children: [
                        Container(
                          width: 70,
                          height: 70,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: ring(style.model == model),
                          ),
                          child: PlaylistCoverArt(
                            style: style.copy(model: model),
                            name: widget.name,
                            stuff: widget.stuff,
                            radius: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _model(context, model),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 20),
        heading('Cor'),
        Wrap(
          spacing: 2,
          runSpacing: 6,
          children: [
            for (final (i, tone) in coverTones.indexed)
              Tooltip(
                message: coverColorName(context, i),
                child: Semantics(
                  button: true,
                  selected: style.color == i,
                  label: coverColorName(context, i),
                  child: InkWell(
                    key: ValueKey('cover.color.$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => style = style.copy(color: i)),
                    child: Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: ring(style.color == i),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone.paper,
                          border: Border.all(color: colors.outlineVariant),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SettingSwitch(
          key: const ValueKey('cover.name'),
          label: 'Nome da playlist',
          value: style.name,
          onChanged: (value) =>
              setState(() => style = style.copy(name: value)),
        ),
        SettingSwitch(
          key: const ValueKey('cover.count'),
          label: 'Número de músicas',
          value: style.count,
          onChanged: (value) =>
              setState(() => style = style.copy(count: value)),
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: UiText(problem!, style: TextStyle(color: colors.error)),
          ),
      ],
    );
    return MtDialog(
      tone: coverTones[style.color],
      title: const UiText('Capa da playlist'),
      content: SizedBox(
        width: 860,
        child: SingleChildScrollView(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    art,
                    const SizedBox(width: 40),
                    Expanded(child: options),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [art, const SizedBox(height: 20), options],
                ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          key: const ValueKey('cover.picture'),
          onPressed: busy ? null : picture,
          icon: const MtIcon(Icons.image_outlined, size: 18),
          label: const UiText('Usar uma imagem'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('cover.save'),
          onPressed: busy ? null : save,
          icon: const MtIcon(Icons.download, size: 18),
          label: const UiText('Salvar PNG'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('cover.use'),
          onPressed: busy
              ? null
              : () => Navigator.pop<CoverChoice>(context, (
                  style: style,
                  picture: null,
                )),
          child: const UiText('Usar esta capa'),
        ),
      ],
    );
  }
}

/// The folder of playlists has a picture of the person: it is not written
/// over without asking.
class FolderPictureDialog extends StatelessWidget {
  const FolderPictureDialog({
    super.key,
    required this.before,
    required this.after,
    required this.made,
  });
  final Uint8List before;
  final Widget after;
  final bool made;
  @override
  Widget build(BuildContext context) {
    Widget side(Widget picture) => Expanded(
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: picture,
        ),
      ),
    );
    Widget name(String label) => Expanded(
      child: UiText(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
    return MtDialog(
      tone: amberTone,
      title: const UiText('Trocar a imagem da pasta?'),
      content: SizedBox(
        width: 480,
        // As tall as the covers and their names: the arrow is beside the
        // covers, and a low window scrolls.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  side(BoundedArtwork(before)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: MtIcon(
                      Icons.arrow_forward,
                      key: ValueKey('cover.folder.arrow'),
                      size: 24,
                    ),
                  ),
                  side(after),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  name('Na pasta'),
                  const SizedBox(width: 52),
                  name(made ? uiFormat(context, 'Gerada', 'Generated') : 'Nova'),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('cover.folder.replace'),
          onPressed: () => Navigator.pop(context, true),
          child: const UiText('Trocar'),
        ),
      ],
    );
  }
}

/// A new playlist, with its name and its cover. Returns its id.
Future<int?> showNewPlaylist(
  BuildContext context, {
  required PlaylistCovers covers,
  required LibraryStore store,
  List<Track> tracks = const [],
  String name = '',
}) async {
  final stuff = await covers.stuffOf(tracks);
  try {
    if (!context.mounted) return null;
    final made = await showDialog<(String, CoverChoice)>(
      context: context,
      builder: (_) => _NewPlaylistDialog(
        covers: covers,
        stuff: stuff,
        tracks: tracks.length,
        name: name,
      ),
    );
    if (made == null) return null;
    final (chosen, (:style, :picture)) = made;
    final id = await store.makePlaylistOf(chosen, [
      for (final track in tracks) track.id,
    ]);
    if (style != null) {
      await covers.use(id, chosen, style);
    } else {
      // Its own picture, or the four covers.
      await store.setPlaylistCover(id, picture);
    }
    return id;
  } finally {
    Timer(const Duration(seconds: 1), stuff.dispose);
  }
}

class _NewPlaylistDialog extends StatefulWidget {
  const _NewPlaylistDialog({
    required this.covers,
    required this.stuff,
    required this.tracks,
    required this.name,
  });
  final PlaylistCovers covers;
  final CoverStuff stuff;
  final int tracks;
  final String name;
  @override
  State<_NewPlaylistDialog> createState() => _NewPlaylistDialogState();
}

class _NewPlaylistDialogState extends State<_NewPlaylistDialog> {
  late final name = TextEditingController(text: widget.name);
  late CoverStyle style = widget.stuff.another(
    CoverStyle(color: widget.covers.nextColor()),
    widget.covers.random,
  );
  String kind = 'made';
  Uint8List? picture;
  String? problem;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> choose(String value) async {
    if (value != 'picture') return setState(() => kind = value);
    try {
      final chosen = await pickPlaylistPicture();
      if (chosen == null || !mounted) return;
      setState(() {
        picture = chosen;
        kind = value;
        problem = null;
      });
    } on FormatException catch (failure) {
      if (mounted) setState(() => problem = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => problem = 'Não foi possível ler a imagem.');
      }
    }
  }

  Future<void> edit() async {
    final chosen = await showDialog<CoverChoice>(
      context: context,
      builder: (_) => PlaylistCoverDialog(
        covers: widget.covers,
        name: name.text.trim(),
        stuff: widget.stuff,
        style: style,
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (chosen.style case final value?) {
        style = value;
        kind = 'made';
      } else {
        picture = chosen.picture;
        kind = 'picture';
      }
    });
  }

  void create() {
    final text = name.text.trim();
    if (text.isEmpty) return;
    Navigator.pop<(String, CoverChoice)>(context, (
      text,
      (
        style: kind == 'made' ? style : null,
        picture: kind == 'picture' ? picture : null,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final colors = Theme.of(context).colorScheme;
    final Widget art = switch (kind) {
      'picture' when picture != null => BoundedArtwork(picture!),
      'four' => Column(
        children: [
          for (var row = 0; row < 2; row++)
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        color: colors.surfaceContainerHighest,
                        child: switch (widget.stuff.albums.elementAtOrNull(
                          row * 2 + col,
                        )) {
                          final picture? => RawImage(
                            image: picture,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                          null => null,
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      _ => PlaylistCoverArt(
        style: style,
        name: name.text,
        stuff: widget.stuff,
        songs: widget.covers.songs(widget.stuff.count),
      ),
    };
    final left = SizedBox(
      width: wide ? 300 : 200,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: art,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('new.playlist.another'),
                  onPressed: () => setState(() {
                    kind = 'made';
                    style = widget.stuff.another(style, widget.covers.random);
                  }),
                  child: const UiText('Outra', maxLines: 1),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('new.playlist.edit'),
                  onPressed: edit,
                  child: const UiText('Editar', maxLines: 1),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('new.playlist.name'),
          controller: name,
          autofocus: true,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: ui(context, 'Nome da playlist'),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => create(),
        ),
        const SizedBox(height: 14),
        const UiText(
          'Capa',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        MtSegments<String>(
          keyPrefix: 'new.playlist.cover',
          value: kind,
          items: {
            'made': uiFormat(context, 'Gerada', 'Generated'),
            'four': ui(context, 'Quatro capas'),
            'picture': ui(context, 'Imagem'),
          },
          onChanged: choose,
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: UiText(problem!, style: TextStyle(color: colors.error)),
          ),
      ],
    );
    return MtDialog(
      tone: limeTone,
      title: const UiText('Criar playlist'),
      detail: widget.tracks == 0
          ? null
          : Text(uiCount(context, widget.tracks, 'faixa', 'faixas')),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    left,
                    const SizedBox(width: 36),
                    Expanded(child: right),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [left, const SizedBox(height: 18), right],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('new.playlist.create'),
          onPressed: name.text.trim().isEmpty ? null : create,
          icon: const MtIcon(Icons.playlist_add, size: 18),
          label: const UiText('Criar playlist'),
        ),
      ],
    );
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui_image;

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/local_metadata.dart';
import '../persistence/library_store.dart';
import 'bounded_artwork.dart';
import 'design_icon.dart';
import 'dialog_fields.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// A year, a track or a disc: empty, or from 1 to 9999.
String? _numberProblem(BuildContext context, String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return null;
  final number = int.tryParse(text);
  return number == null || number < 1 || number > 9999
      ? ui(context, 'De 1 a 9999')
      : null;
}

String? _titleProblem(BuildContext context, String? value) =>
    (value ?? '').trim().isEmpty ? ui(context, 'Informe um título') : null;

/// A picture from this computer, no bigger than what the app shows, or null.
Future<Uint8List?> pickCover(BuildContext context) async {
  final file = await openFile(
    acceptedTypeGroups: [
      const XTypeGroup(label: 'PNG / JPEG', extensions: ['png', 'jpg', 'jpeg']),
    ],
  );
  if (file == null) return null;
  try {
    if (await file.length() > 4 * 1024 * 1024) {
      throw const FormatException('Use uma imagem PNG ou JPEG de até 4 MB.');
    }
    final bytes = await File(file.path).readAsBytes();
    final buffer = await ui_image.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui_image.ImageDescriptor.encoded(buffer);
      try {
        final scale = math.min(
          1.0,
          1024 / math.max(descriptor.width, descriptor.height),
        );
        final codec = await descriptor.instantiateCodec(
          targetWidth: math.max(1, (descriptor.width * scale).round()),
          targetHeight: math.max(1, (descriptor.height * scale).round()),
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            return (await frame.image.toByteData(
              format: ui_image.ImageByteFormat.png,
            ))!.buffer.asUint8List();
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        Notice.error(
          content: Text(ui(context, 'Use uma imagem PNG ou JPEG de até 4 MB.')),
        ),
      );
    }
    return null;
  }
}

Future<bool> chooseAlbumCover(
  BuildContext context,
  LibraryStore store,
  List<Track> tracks,
) async {
  final cover = await pickCover(context);
  if (cover == null) return false;
  await store.setCatalogAlbumCover(tracks.map((t) => t.id).toList(), cover);
  return true;
}

/// The cover of what is being edited and the button that changes it. The new
/// one is only kept with the rest, by the button that saves.
class _CoverColumn extends StatelessWidget {
  const _CoverColumn({
    required this.track,
    required this.picked,
    required this.onPicked,
    required this.side,
  });
  final Track track;
  final Uint8List? picked;
  final ValueChanged<Uint8List> onPicked;
  final double side;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: side,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (picked case final picked?)
          ClipRRect(
            borderRadius: BorderRadius.circular(side * .15),
            child: SizedBox.square(
              dimension: side,
              child: BoundedArtwork(picked),
            ),
          )
        else
          dialogCover(track, side),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const ValueKey('metadata.cover'),
          onPressed: () async {
            final cover = await pickCover(context);
            if (cover != null && context.mounted) onPicked(cover);
          },
          child: const UiText('Trocar capa'),
        ),
        const SizedBox(height: 10),
        UiText(
          'PNG ou JPEG de até 4 MB, para o álbum inteiro.',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

/// The fields beside the cover, or below it in a narrow window.
class _BesideCover extends StatelessWidget {
  const _BesideCover({required this.cover, required this.fields});
  final Widget Function(double side) cover;
  final Widget fields;
  @override
  Widget build(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 760
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            cover(190),
            const SizedBox(width: 28),
            Expanded(child: fields),
          ],
        )
      : Column(
          children: [cover(150), const SizedBox(height: 20), fields],
        );
}

/// Closes with 'save' or 'reset'.
class _TrackEditor extends StatefulWidget {
  const _TrackEditor({
    required this.track,
    required this.text,
    required this.names,
    required this.onCover,
  });
  final Track track;
  final Map<String, TextEditingController> text;
  final Map<String, NamesController> names;
  final ValueChanged<Uint8List> onCover;
  @override
  State<_TrackEditor> createState() => _TrackEditorState();
}

class _TrackEditorState extends State<_TrackEditor> {
  final form = GlobalKey<FormState>();
  Uint8List? cover;

  Widget field(
    String key,
    String label, {
    String? Function(BuildContext, String?)? problem,
    String? hint,
  }) => FieldLabel(
    label,
    child: TextFormField(
      key: ValueKey('metadata.$key'),
      controller: widget.text[key],
      keyboardType: problem == _numberProblem ? TextInputType.number : null,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        hintText: hint == null ? null : ui(context, hint),
      ),
      validator: problem == null ? null : (value) => problem(context, value),
    ),
  );

  Widget list(String key, String label, {bool short = false}) => FieldLabel(
    label,
    child: NamesField(
      short: short,
      key: ValueKey('metadata.$key'),
      controller: widget.names[key]!,
    ),
  );

  @override
  Widget build(BuildContext context) => MtDialog(
    scrollable: true,
    tone: plumTone,
    title: const UiText('Editar informações'),
    detail: const UiText('Vale só no Music Time. O arquivo não muda.'),
    content: SizedBox(
      width: 720,
      child: Form(
        key: form,
        child: _BesideCover(
          cover: (side) => _CoverColumn(
            track: widget.track,
            picked: cover,
            side: side,
            onPicked: (value) {
              widget.onCover(value);
              setState(() => cover = value);
            },
          ),
          fields: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: fieldGap,
            children: [
              field('title', 'Título', problem: _titleProblem),
              list('artist', 'Artistas'),
              FieldRow(
                children: [
                  field('album', 'Álbum'),
                  list('albumArtist', 'Artistas de álbum', short: true),
                ],
              ),
              list('genre', 'Gêneros'),
              FieldRow(
                children: [
                  field('year', 'Ano', problem: _numberProblem),
                  field('trackNumber', 'Faixa', problem: _numberProblem),
                  field('discNumber', 'Disco', problem: _numberProblem),
                ],
              ),
              field('edition', 'Edição', hint: 'Deluxe, ao vivo, remaster'),
            ],
          ),
        ),
      ),
    ),
    actions: [
      if (MediaQuery.sizeOf(context).width < 560)
        IconButton.outlined(
          tooltip: ui(context, 'Restaurar originais'),
          onPressed: () => Navigator.pop(context, 'reset'),
          icon: const MtIcon(Icons.refresh, size: 18),
        )
      else
        TextButton.icon(
          onPressed: () => Navigator.pop(context, 'reset'),
          icon: const MtIcon(Icons.refresh, size: 18),
          label: const UiText('Restaurar originais'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(context, 'save');
        },
        child: const UiText('Salvar no app'),
      ),
    ],
  );
}

void _disposeLater(Iterable<ChangeNotifier> fields) =>
    // The window still shows them while it closes.
    Future<void>.delayed(const Duration(seconds: 1), () {
      for (final field in fields) {
        field.dispose();
      }
    });

Future<bool> editCatalogMetadata(
  BuildContext context,
  LibraryStore store,
  Track track, {
  CoverWrap? covers,
}) async {
  final wrap = covers ?? coversOf(context);
  final text = {
    'title': TextEditingController(text: track.title),
    'album': TextEditingController(text: track.album),
    'year': TextEditingController(text: track.year?.toString() ?? ''),
    'trackNumber': TextEditingController(
      text: track.trackNumber?.toString() ?? '',
    ),
    'discNumber': TextEditingController(
      text: track.discNumber?.toString() ?? '',
    ),
    'edition': TextEditingController(text: track.edition),
  };
  final names = {
    'artist': NamesController(track.artistNames),
    'albumArtist': NamesController(track.albumArtistNames),
    'genre': NamesController(track.genreNames),
  };
  Uint8List? cover;
  try {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => wrap(
        _TrackEditor(
          track: track,
          text: text,
          names: names,
          onCover: (value) => cover = value,
        ),
      ),
    );
    if (action == null) return false;
    if (action == 'reset') {
      await store.setUserMetadata([track.id], {}, clear: true);
      return true;
    }
    // Names left as they were keep the way the file separates them.
    List<String> list(String key, List<String> original) =>
        names[key]!.touched ? names[key]!.names : original;
    final artists = list('artist', track.artistNames),
        albumArtists = list('albumArtist', track.albumArtistNames),
        genres = list('genre', track.genreNames);
    if (cover case final cover?) {
      final key = albumKey(track);
      final album = track.album.trim().isEmpty
          ? [track.id]
          : [
              for (final other in await store.loadTracks(
                includeCovers: false,
                includeHidden: true,
              ))
                if (albumKey(other) == key) other.id,
            ];
      await store.setCatalogAlbumCover(
        album.isEmpty ? [track.id] : album,
        cover,
      );
    }
    await store.setUserMetadata(
      [track.id],
      {
        'title': text['title']!.text.trim(),
        'artist': artists.join('; '),
        'artists': artists,
        'album': text['album']!.text.trim(),
        if (text['album']!.text != track.album ||
            names['albumArtist']!.touched ||
            text['edition']!.text != track.edition)
          'albumId': '',
        'albumArtist': albumArtists.join('; '),
        'albumArtists': albumArtists,
        'genre': genres.join('; '),
        'genres': genres,
        'edition': text['edition']!.text.trim(),
        for (final key in ['year', 'trackNumber', 'discNumber'])
          key: int.tryParse(text[key]!.text.trim()),
      },
    );
    return true;
  } finally {
    _disposeLater([...text.values, ...names.values]);
  }
}

/// What the tracks of an album have in common. Only the checked fields change.
class _AlbumEditor extends StatefulWidget {
  const _AlbumEditor({
    required this.tracks,
    required this.text,
    required this.names,
    required this.mixed,
    required this.apply,
    required this.onCover,
  });
  final List<Track> tracks;
  final Map<String, TextEditingController> text;
  final Map<String, NamesController> names;
  final Set<String> mixed, apply;
  final ValueChanged<Uint8List> onCover;
  @override
  State<_AlbumEditor> createState() => _AlbumEditorState();
}

class _AlbumEditorState extends State<_AlbumEditor> {
  final form = GlobalKey<FormState>();
  Uint8List? cover;
  bool listed = false;

  @override
  void initState() {
    super.initState();
    for (final entry in widget.names.entries) {
      entry.value.addListener(() {
        if (entry.value.touched && mounted) {
          setState(() => widget.apply.add(entry.key));
        }
      });
    }
  }

  Widget checked(String key, String label, Widget child) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 28, right: 4),
        child: SizedBox.square(
          dimension: 48,
          child: Checkbox(
            key: ValueKey('album.apply.$key'),
            semanticLabel: '${ui(context, 'Trocar')} ${ui(context, label)}',
            value: widget.apply.contains(key),
            onChanged: (value) => setState(
              () => value == true
                  ? widget.apply.add(key)
                  : widget.apply.remove(key),
            ),
          ),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldLabel(label, child: child),
            if (widget.mixed.contains(key))
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 7, 6, 0),
                child: UiText(
                  'Desmarcado, cada faixa mantém o seu.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget field(
    String key,
    String label, {
    String? Function(BuildContext, String?)? problem,
    String? hint,
  }) => checked(
    key,
    label,
    TextFormField(
      key: ValueKey('album.$key'),
      controller: widget.text[key],
      keyboardType: problem == _numberProblem ? TextInputType.number : null,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        hintText: widget.mixed.contains(key)
            ? ui(context, 'Vários valores')
            : hint == null
            ? null
            : ui(context, hint),
      ),
      onChanged: (_) => setState(() => widget.apply.add(key)),
      validator: (value) => problem == null || !widget.apply.contains(key)
          ? null
          : problem(context, value),
    ),
  );

  Widget list(String key, String label) => checked(
    key,
    label,
    NamesField(
      key: ValueKey('album.$key'),
      controller: widget.names[key]!,
      hint: widget.mixed.contains(key) ? 'Vários valores' : 'Adicionar',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tracks = widget.tracks;
    final colors = Theme.of(context).colorScheme;
    final changes = widget.apply.length + (cover == null ? 0 : 1);
    return MtDialog(
      scrollable: true,
      tone: blueTone,
      title: const UiText('Editar o álbum'),
      detail: Text(
        uiFormat(
          context,
          'Só os campos marcados mudam, em ${uiCount(context, tracks.length, 'faixa', 'faixas')}. Os arquivos ficam iguais.',
          'Only the checked fields change, in ${uiCount(context, tracks.length, 'faixa', 'faixas')}. The files stay the same.',
        ),
      ),
      content: SizedBox(
        width: 740,
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BesideCover(
                cover: (side) => _CoverColumn(
                  track: tracks.firstWhere(
                    (t) => t.hasArtwork,
                    orElse: () => tracks.first,
                  ),
                  picked: cover,
                  side: side,
                  onPicked: (value) {
                    widget.onCover(value);
                    setState(() => cover = value);
                  },
                ),
                fields: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: fieldGap,
                  children: [
                    field('album', 'Álbum', problem: _titleProblem),
                    list('albumArtist', 'Artistas de álbum'),
                    list('genre', 'Gêneros'),
                    FieldRow(
                      flex: const [4, 5],
                      children: [
                        field('year', 'Ano', problem: _numberProblem),
                        field('edition', 'Edição', hint: 'Deluxe, ao vivo'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Divider(height: 1, color: colors.outlineVariant),
              InkWell(
                key: const ValueKey('album.tracks'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => listed = !listed),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      const Expanded(
                        child: UiText(
                          'Faixas deste álbum',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      MtIcon(
                        listed ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
              if (listed)
                for (final t in tracks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 34,
                          child: Text(
                            '${t.trackNumber ?? '–'}',
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            t.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${ui(context, 'Disco')} ${t.discNumber ?? '–'}',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('album.save'),
          onPressed: changes == 0
              ? null
              : () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, true);
                  }
                },
          child: Text(
            changes == 0
                ? ui(context, 'Salvar no app')
                : uiFormat(
                    context,
                    'Salvar $changes ${changes == 1 ? 'campo' : 'campos'}',
                    'Save $changes ${changes == 1 ? 'field' : 'fields'}',
                  ),
          ),
        ),
      ],
    );
  }
}

Future<bool> editAlbumMetadata(
  BuildContext context,
  LibraryStore store,
  List<Track> tracks,
) async {
  if (tracks.isEmpty) return false;
  final wrap = coversOf(context);
  String value(Track t, String key) => switch (key) {
    'album' => t.album,
    'albumArtist' => t.albumArtistNames.join('; '),
    'genre' => t.genreNames.join('; '),
    'year' => t.year?.toString() ?? '',
    _ => t.edition,
  };
  final mixed = {
    for (final key in ['album', 'albumArtist', 'genre', 'year', 'edition'])
      if (tracks.map((t) => value(t, key)).toSet().length > 1) key,
  };
  final text = {
    for (final key in ['album', 'year', 'edition'])
      key: TextEditingController(
        text: mixed.contains(key) ? '' : value(tracks.first, key),
      ),
  };
  final names = {
    'albumArtist': NamesController(
      mixed.contains('albumArtist') ? [] : tracks.first.albumArtistNames,
    ),
    'genre': NamesController(
      mixed.contains('genre') ? [] : tracks.first.genreNames,
    ),
  };
  final apply = <String>{};
  Uint8List? cover;
  try {
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => wrap(
        _AlbumEditor(
          tracks: tracks,
          text: text,
          names: names,
          mixed: mixed,
          apply: apply,
          onCover: (value) => cover = value,
        ),
      ),
    );
    if (save != true) return false;
    final ids = tracks.map((t) => t.id).toList();
    if (cover case final cover?) await store.setCatalogAlbumCover(ids, cover);
    if (apply.isEmpty) return cover != null;
    final fields = <String, Object?>{};
    for (final key in apply) {
      if (names[key] case final list?) {
        fields[key] = list.names.join('; ');
        fields['${key}s'] = list.names;
      } else {
        final input = text[key]!.text.trim();
        fields[key] = key == 'year' ? int.tryParse(input) : input;
      }
    }
    if (apply.any(const {'album', 'albumArtist', 'edition'}.contains)) {
      fields['albumId'] = '';
    }
    await store.setUserMetadata(ids, fields);
    return true;
  } finally {
    _disposeLater([...text.values, ...names.values]);
  }
}

/// An album or an artist another one can join.
class _MergeTarget {
  _MergeTarget(this.key, this.track, this.name);
  final String key, name;
  Track track;
  final albums = <String>{};
  int tracks = 0;
}

class _MergeDialog extends StatefulWidget {
  const _MergeDialog({
    required this.album,
    required this.source,
    required this.count,
    required this.targets,
  });
  final bool album;
  final Track source;

  /// Tracks of what will join another.
  final int count;
  final List<_MergeTarget> targets;
  @override
  State<_MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends State<_MergeDialog> {
  final input = TextEditingController();
  _MergeTarget? chosen;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    final query = input.text.trim().toLowerCase();
    final shown = [
      for (final target in widget.targets)
        if (query.isEmpty ||
            '${target.name} ${album ? target.track.albumArtistNames.join(' ') : ''}'
                .toLowerCase()
                .contains(query))
          target,
    ].take(80).toList();
    // In an album the tracks of both stay under one name.
    final total = widget.count + (album ? chosen?.tracks ?? 0 : 0);
    Widget picture(Track track, double side) => album
        ? dialogCover(track, side)
        : ToneCover(track, side, radius: side);
    final tall = MediaQuery.sizeOf(context).height >= 700;
    return MtDialog(
      tone: album ? clayTone : roseTone,
      title: UiText(
        album ? 'Mesclar com outro álbum' : 'Mesclar com outro artista',
      ),
      detail: UiText(
        album
            ? 'Os dois viram um só no app. Os arquivos ficam onde estão.'
            : 'As músicas passam a aparecer em um só. Os arquivos não mudam.',
      ),
      content: SizedBox(
        width: 560,
        height: 480,
        child: Column(
          children: [
            if (tall) ...[
              FromTo(
                from: picture(widget.source, 112),
                to: chosen == null ? null : picture(chosen!.track, 112),
                round: !album,
              ),
              const SizedBox(height: 22),
            ],
            DialogSearch(
              controller: input,
              hint: album ? 'Buscar álbum' : 'Buscar artista',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: UiText('Nada com esse nome.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final target = shown[i];
                        final songs = uiCount(
                          context,
                          target.tracks,
                          'faixa',
                          'faixas',
                        );
                        return DialogLine(
                          key: ValueKey('merge.${target.key}'),
                          picture: TrackCover(
                            track: target.track,
                            rounded: false,
                            indicators: false,
                          ),
                          round: !album,
                          title: target.name,
                          detail: album
                              ? [
                                  target.track.albumArtistNames.join('; '),
                                  if (target.track.year != null)
                                    '${target.track.year}',
                                  if (target.track.edition.isNotEmpty)
                                    target.track.edition,
                                  songs,
                                ].join(' · ')
                              : '${uiCount(context, target.albums.length, 'álbum', 'álbuns')} · $songs',
                          selected: target == chosen,
                          end: RadioMark(target == chosen),
                          onTap: () => setState(() => chosen = target),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('merge.confirm'),
          onPressed: chosen == null
              ? null
              : () => Navigator.pop(context, chosen),
          child: Text(
            chosen == null
                ? ui(context, 'Mesclar')
                : uiFormat(
                    context,
                    'Mesclar ${uiCount(context, total, 'faixa', 'faixas')}',
                    'Merge ${uiCount(context, total, 'faixa', 'faixas')}',
                  ),
          ),
        ),
      ],
    );
  }
}

Future<bool> mergeCatalogCollection(
  BuildContext context,
  LibraryStore store,
  List<Track> source, {
  required bool album,
  bool albumArtistRole = false,
  String? originName,
}) async {
  if (source.isEmpty) return false;
  final wrap = coversOf(context);
  final all = await store.loadTracks(includeCovers: false, includeHidden: true);
  if (!context.mounted) return false;
  String plain(String v) => v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final found = <String, _MergeTarget>{};
  void count(String key, String name, Track track) {
    final target = found.putIfAbsent(key, () => _MergeTarget(key, track, name));
    target.tracks++;
    if (track.album.isNotEmpty) target.albums.add(track.album);
    if (!target.track.hasArtwork && track.hasArtwork) target.track = track;
  }

  for (final track in all) {
    if (album) {
      if (track.album.isNotEmpty) count(albumKey(track), track.album, track);
    } else {
      for (final artist
          in albumArtistRole ? track.albumArtistNames : track.artistNames) {
        count(artist, artist, track);
      }
    }
  }
  final own = album ? source.map(albumKey).toSet() : {?originName};
  own.forEach(found.remove);
  // The ones that look like it come first: "Album" and "Album (Deluxe)".
  final name = plain(album ? source.first.album : originName ?? '');
  final stem = plain(name.replaceAll(RegExp(r'[(\[].*'), ''));
  int distance(_MergeTarget target) {
    final other = plain(target.name);
    if (stem.isEmpty) return 2;
    return other.startsWith(stem) || stem.startsWith(other)
        ? 0
        : other.contains(stem)
        ? 1
        : 2;
  }

  final targets = found.values.toList();
  final near = {for (final target in targets) target: distance(target)};
  targets.sort((a, b) {
    final order = near[a]!.compareTo(near[b]!);
    return order != 0 ? order : plain(a.name).compareTo(plain(b.name));
  });
  final target = await showDialog<_MergeTarget>(
    context: context,
    builder: (context) => wrap(
      _MergeDialog(
        album: album,
        source: source.firstWhere(
          (t) => t.hasArtwork,
          orElse: () => source.first,
        ),
        count: source.length,
        targets: targets,
      ),
    ),
  );
  if (target == null) return false;
  if (album) {
    final t = target.track;
    final ids = {
      ...source.map((t) => t.id),
      ...all.where((t) => albumKey(t) == target.key).map((t) => t.id),
    };
    await store.setUserMetadata(ids.toList(), {
      'album': t.album,
      'albumArtist': t.albumArtist,
      'albumArtists': t.albumArtistNames,
      'year': t.year,
      'edition': t.edition,
      'albumId': t.albumId.isNotEmpty
          ? t.albumId
          : 'app-merge:${sha256.convert(utf8.encode(target.key))}',
    });
  } else {
    final changes = <String, Map<String, Object?>>{};
    for (final t in source) {
      List<String> replace(List<String> names) => names
          .map(
            (name) => originName == null || plain(name) == plain(originName)
                ? target.key
                : name,
          )
          .toSet()
          .toList();
      final artists = replace(
        albumArtistRole ? t.albumArtistNames : t.artistNames,
      );
      changes[t.id] = albumArtistRole
          ? {'albumArtist': artists.join('; '), 'albumArtists': artists}
          : {'artist': artists.join('; '), 'artists': artists};
    }
    await store.setUserMetadataBatch(changes);
  }
  return true;
}

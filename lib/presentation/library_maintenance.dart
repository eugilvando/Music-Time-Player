import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/track.dart';
import '../library/converted_files.dart';
import '../library/converted_files_apply.dart';
import '../library/catalog.dart' show sortKey;
import '../library/library_checkup.dart';
import '../library/library_health.dart';
import '../library/local_metadata.dart' show compareAlbumTracks;
import '../library/repair_apply.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// What a line of the page does with the data.
enum MaintenanceCare {
  /// Only shows.
  look,

  /// Works again on what the app keeps, without plays or playlists.
  safe,

  /// Changes data, after a copy of the database.
  copy,
}

/// One look for every problem of the library, and one action for each.
class LibraryMaintenance extends StatefulWidget {
  const LibraryMaintenance({
    super.key,
    required this.store,
    required this.preferences,
    this.onApply,
    this.onChanged,
  });
  final LibraryStore store;
  final SharedPreferences preferences;

  /// Lets the screen that owns playback run the change and reload its state.
  final Future<void> Function(Future<void> Function())? onApply;
  final VoidCallback? onChanged;

  @override
  State<LibraryMaintenance> createState() => LibraryMaintenanceState();
}

class LibraryMaintenanceState extends State<LibraryMaintenance> {
  LibraryCheckup? checkup;
  bool busy = false, failed = false;
  String message = '';

  String say(String portuguese, String english) =>
      uiFormat(context, portuguese, english);
  String number(int value) => thousands(context, value);

  /// "12 músicas" or "1 música".
  String count(int n, (String, String) pt, (String, String) en) => say(
    '${number(n)} ${n == 1 ? pt.$1 : pt.$2}',
    '${number(n)} ${n == 1 ? en.$1 : en.$2}',
  );

  /// Runs one thing at a time. [work] returns what to say at the end.
  Future<void> run(Future<String> Function() work, String failure) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
      message = '';
    });
    var said = '', wrong = false;
    try {
      said = await work();
    } catch (_) {
      said = failure;
      wrong = true;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      failed = wrong;
      message = said;
    });
  }

  /// Pairs of repeated songs that the person keeps.
  static const togetherKey = 'library.kept_together';
  List<String> get together =>
      widget.preferences.getStringList(togetherKey) ?? const [];

  Future<void> keepBoth(List<ConvertedPair> pairs) => run(() async {
    await widget.preferences.setStringList(togetherKey, {
      ...together,
      for (final pair in pairs) pairKey(pair.previous.id, pair.converted.id),
    }.toList());
    await look();
    if (!mounted) return '';
    return say(
      'As duas ficam: ${count(pairs.length, ('música repetida', 'músicas repetidas'), ('song', 'songs'))} fora da lista. Nenhum arquivo mudou.',
      'Both stay: ${count(pairs.length, ('música', 'músicas'), ('repeated song', 'repeated songs'))} out of the list. No file changed.',
    );
  }, blocked);

  Future<void> showKept() => run(() async {
    await widget.preferences.remove(togetherKey);
    await look();
    return mounted
        ? say(
            'As repetidas que você manteve voltaram para a lista.',
            'The repeated songs you kept are back in the list.',
          )
        : '';
  }, blocked);

  /// The next sync reads the files again, and what they say wins.
  Future<void> readAgain(LibraryCheckup? found) async {
    final lacking = found == null
        ? const <String>{}
        : {
            for (final list in [
              found.health.untagged,
              found.health.noArtwork,
              found.health.unread,
              found.health.noDuration,
            ])
              for (final track in list) track.id,
          };
    final all = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        tone: blueTone,
        title: Text(say('Ler os arquivos de novo?', 'Read the files again?')),
        content: SizedBox(
          width: 520,
          child: Text(
            say(
              'Na próxima sincronização, o app lê de novo título, artista, álbum, ano, gênero, número e capa de cada arquivo. O que está no arquivo passa a valer, mesmo onde você escreveu outra coisa no app. Reproduções, favoritas e playlists não mudam.\n\nNa nuvem, a biblioteca inteira pode levar horas. O app continua funcionando enquanto lê.',
              'On the next sync, the app reads title, artist, album, year, genre, number and cover of each file again. What is in the file wins, even where you wrote something else in the app. Plays, favorites and playlists do not change.\n\nIn the cloud, the whole library can take hours. The app keeps working while it reads.',
            ),
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          OutlinedButton(
            key: const ValueKey('maintenance.read.all'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(say('Todas as músicas', 'Every song')),
          ),
          if (lacking.isNotEmpty)
            FilledButton(
              key: const ValueKey('maintenance.read.lacking'),
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                say(
                  'Só as ${number(lacking.length)} com algo faltando',
                  'Only the ${number(lacking.length)} missing something',
                ),
              ),
            ),
        ],
      ),
    );
    if (all == null || !mounted) return;
    await run(() async {
      final marked = await widget.store.readFilesAgain(
        all ? null : lacking.toList(),
      );
      widget.onChanged?.call();
      return mounted
          ? say(
              'Pronto. Sincronize as fontes para ler ${count(marked, ('arquivo', 'arquivos'), ('file', 'files'))} de novo.',
              'Done. Sync the sources to read ${count(marked, ('arquivo', 'arquivos'), ('file', 'files'))} again.',
            )
          : '';
    }, blocked);
  }

  Future<void> look() async {
    final found = await checkLibrary(
      widget.store,
      together: together.toSet(),
    );
    if (mounted) setState(() => checkup = found);
  }

  Future<void> check() => run(
    () async {
      await look();
      return '';
    },
    say(
      'Não foi possível verificar a biblioteca. Aguarde a sincronização terminar e tente de novo.',
      'The library could not be checked. Wait for the sync to end and try again.',
    ),
  );

  Future<void> apply(Future<void> Function() change) =>
      widget.onApply == null ? change() : widget.onApply!(change);

  String get blocked => say(
    'Nada mudou. Pause a música, aguarde a sincronização terminar e confira o espaço livre em disco.',
    'Nothing changed. Pause the music, wait for the sync to end and check the free disk space.',
  );

  String saved(String done, String file) => say(
    '$done Cópia do banco de dados em $file',
    '$done Copy of the database at $file',
  );

  /// Shows [pairs] and, when confirmed, moves the data of each one.
  Future<void> fix(
    List<ConvertedPair> pairs, {
    required Tone tone,
    required String title,
    required String about,
    required String action,
    required String done,
    bool hide = false,
  }) async {
    final answer = await showDialog<(bool, List<ConvertedPair>)>(
      context: context,
      builder: (_) => _PairsDialog(
        pairs: pairs,
        tone: tone,
        title: title,
        about: about,
        action: action,
        hide: hide,
      ),
    );
    if (answer == null || !mounted) return;
    final (change, chosen) = answer;
    if (chosen.isEmpty) return;
    if (!change) return keepBoth(chosen);
    await run(() async {
      var file = '';
      await apply(() async {
        file = await applyConversion(
          widget.store,
          widget.preferences,
          chosen,
          hidePrevious: hide,
        );
      });
      if (mounted) await look();
      return mounted ? saved(done, file) : '';
    }, blocked);
  }

  Future<void> list(
    String title,
    Tone tone,
    String about,
    List<(String, List<Track>)> parts,
  ) => showDialog<void>(
    context: context,
    builder: (_) =>
        _TracksDialog(title: title, tone: tone, about: about, parts: parts),
  );

  /// The songs that are gone; the person can take their data out as well.
  Future<void> forget(List<Track> missing) async {
    final chosen = await showDialog<List<String>>(
      context: context,
      builder: (_) => _MissingDialog(tracks: missing, store: widget.store),
    );
    if (chosen == null || chosen.isEmpty || !mounted) return;
    await run(() async {
      var result = (backup: '', removed: 0);
      await apply(
        () async => result = await forgetMissing(widget.store, chosen),
      );
      widget.onChanged?.call();
      if (mounted) await look();
      if (!mounted) return '';
      final n = count(result.removed, ('música', 'músicas'), ('song', 'songs'));
      return saved(
        say(
          'Dados de $n removidos do banco.',
          'Data of $n removed from the database.',
        ),
        result.backup,
      );
    }, blocked);
  }

  /// Songs hidden from the library, by the person or as repeated ones.
  Future<void> showHidden() async {
    if (busy) return;
    setState(() => busy = true);
    var hidden = const <Track>[];
    try {
      hidden = [
        for (final track in await widget.store.loadTracks(includeCovers: false))
          if (track.libraryHidden) track,
      ];
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (!mounted) return;
    if (hidden.isEmpty) {
      setState(() {
        failed = false;
        message = say('Nenhuma música oculta.', 'No hidden song.');
      });
      return;
    }
    final chosen = await showDialog<List<String>>(
      context: context,
      builder: (_) =>
          _MissingDialog(tracks: hidden, store: widget.store, hidden: true),
    );
    if (chosen == null || chosen.isEmpty || !mounted) return;
    await run(() async {
      await widget.store.setLibraryHidden(chosen, false);
      widget.onChanged?.call();
      if (checkup != null) await look();
      return mounted
          ? say(
              '${count(chosen.length, ('música voltou', 'músicas voltaram'), ('', ''))} para a biblioteca.',
              '${number(chosen.length)} back in the library.',
            )
          : '';
    }, blocked);
  }

  Future<String> rebuild() async {
    await widget.store.rebuildCatalogIndex();
    widget.onChanged?.call();
    return mounted
        ? say('Pronto. A busca foi refeita.', 'Done. The search was redone.')
        : '';
  }

  Future<String> fullSync() async {
    await widget.store.requestFullSync();
    widget.onChanged?.call();
    return mounted
        ? say(
            'Pronto. A próxima sincronização confere todas as pastas.',
            'Done. The next sync checks every folder.',
          )
        : '';
  }

  Future<String> archive() async {
    final sources = await widget.store.repairSources();
    if (!mounted) return '';
    if (sources.isEmpty) {
      return say('Nenhuma fonte para arquivar.', 'No source to archive.');
    }
    final chosen = await showDialog<RepairSource>(
      context: context,
      builder: (context) => MtChoices(
        tone: clayTone,
        title: Text(say('Qual fonte arquivar?', 'Which source to archive?')),
        children: [
          for (final source in sources)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(source),
              child: Text(source.label),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return '';
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        tone: clayTone,
        title: Text(say('Arquivar "${chosen.label}"?', 'Archive "${chosen.label}"?')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  say(
                    'A fonte sai do app. Reproduções, favoritas e playlists ficam guardadas, e nenhum arquivo de música é apagado. Para trazer tudo de volta, adicione a fonte de novo e sincronize.',
                    'The source leaves the app. Plays, favorites and playlists are kept, and no music file is deleted. To bring everything back, add the source again and sync.',
                  ),
                ),
                const SizedBox(height: 18),
                const _CopyNote(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('maintenance.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(say('Arquivar', 'Archive')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return '';
    var file = '';
    await apply(() async => file = await archiveSource(widget.store, chosen));
    widget.onChanged?.call();
    if (checkup != null && mounted) await look();
    return mounted
        ? saved(say('Fonte arquivada.', 'Source archived.'), file)
        : '';
  }

  Future<String> export() async {
    final english = say('pt', 'en') == 'en';
    final location = await getSaveLocation(
      suggestedName: 'MusicTime-catalogo.csv',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'CSV', extensions: ['csv']),
      ],
    );
    if (location == null) return '';
    final catalog = await widget.store.loadTracks(
      includeCovers: false,
      includeHidden: true,
    );
    final text = await compute(libraryCsv, (catalog, english));
    await XFile.fromData(
      utf8.encode(text),
      mimeType: 'text/csv',
    ).saveTo(location.path);
    return mounted ? say('Lista exportada.', 'List exported.') : '';
  }

  Future<String> summary() async {
    final counts = await widget.store.repairCounts();
    await Clipboard.setData(
      ClipboardData(
        text: [
          'Music Time library report',
          for (final entry in counts.entries) '${entry.key}: ${entry.value}',
        ].join('\n'),
      ),
    );
    return mounted ? say('Resumo copiado.', 'Summary copied.') : '';
  }

  /// Everything that is looked for, always in the same order: what needs
  /// attention has its button, the rest says that it is right.
  List<Widget> findings(LibraryCheckup? found) {
    final converted = found?.converted.pairs.length ?? 0,
        moved = found?.moved.pairs.length ?? 0,
        repeated = found?.repeated.pairs.length ?? 0,
        missing = found?.missing.length ?? 0,
        incomplete = found?.incomplete ?? 0,
        similar = found?.similar.length ?? 0;
    final rest = found == null
        ? say('Ainda não verificado', 'Not checked yet')
        : say('Tudo certo', 'All right');
    final pass = say('Ver e passar', 'Review and move');
    final view = say('Ver lista', 'See list');
    const song = ('música', 'músicas'), songEn = ('song', 'songs');
    return [
      if (converted > 0)
        _Line(
          id: 'converted',
          icon: Icons.library_music,
          tone: violetTone,
          title: say(
            converted == 1
                ? '1 música foi convertida'
                : '${number(converted)} músicas foram convertidas',
            converted == 1
                ? '1 song was converted'
                : '${number(converted)} songs were converted',
          ),
          about: say(
            'O arquivo mudou de formato, como de MP3 para Opus. Passe reproduções, favoritas e playlists para o arquivo novo.',
            'The file changed format, such as MP3 to Opus. Move plays, favorites and playlists to the new file.',
          ),
          care: MaintenanceCare.copy,
          action: pass,
          onPressed: busy
              ? null
              : () => fix(
                  found!.converted.pairs,
                  tone: violetTone,
                  title: say(
                    'Passar os dados de ${count(converted, song, songEn)}?',
                    'Move the data of ${count(converted, song, songEn)}?',
                  ),
                  about: say(
                    'Reproduções, favoritas, playlists, fila e ajustes passam para o arquivo no formato novo. Nenhum arquivo é apagado.',
                    'Plays, favorites, playlists, queue and adjustments move to the file in the new format. No file is deleted.',
                  ),
                  action: say(
                    'Passar ${number(converted)}',
                    'Move ${number(converted)}',
                  ),
                  done: say('Dados passados.', 'Data moved.'),
                ),
        ),
      if (converted == 0)
        _Line(
          id: 'converted',
          icon: Icons.library_music,
          tone: violetTone,
          title: say('Arquivos convertidos', 'Converted files'),
          about: say(
            'O arquivo mudou de formato, como de MP3 para Opus. Passe reproduções, favoritas e playlists para o arquivo novo.',
            'The file changed format, such as MP3 to Opus. Move plays, favorites and playlists to the new file.',
          ),
          care: MaintenanceCare.copy,
          rest: rest,
          right: found != null,
        ),
      if (moved > 0)
        _Line(
          id: 'moved',
          icon: Icons.folder,
          tone: tealTone,
          title: say(
            moved == 1
                ? '1 arquivo mudou de nome ou de pasta'
                : '${number(moved)} arquivos mudaram de nome ou de pasta',
            moved == 1
                ? '1 file changed its name or folder'
                : '${number(moved)} files changed their name or folder',
          ),
          about: say(
            'A música voltou em outro lugar. Passe os dados dela para o arquivo de agora.',
            'The song came back somewhere else. Move its data to the file of now.',
          ),
          care: MaintenanceCare.copy,
          action: pass,
          onPressed: busy
              ? null
              : () => fix(
                  found!.moved.pairs,
                  tone: tealTone,
                  title: say(
                    'Passar os dados de ${count(moved, ('arquivo', 'arquivos'), ('file', 'files'))}?',
                    'Move the data of ${count(moved, ('arquivo', 'arquivos'), ('file', 'files'))}?',
                  ),
                  about: say(
                    'A música é reconhecida por artista, álbum, número e título. Reproduções, favoritas e playlists passam para o arquivo de agora.',
                    'The song is recognized by artist, album, number and title. Plays, favorites and playlists move to the file of now.',
                  ),
                  action: say('Passar ${number(moved)}', 'Move ${number(moved)}'),
                  done: say('Dados passados.', 'Data moved.'),
                ),
        ),
      if (moved == 0)
        _Line(
          id: 'moved',
          icon: Icons.folder,
          tone: tealTone,
          title: say('Arquivos que mudaram de nome ou de pasta', 'Files that changed name or folder'),
          about: say(
            'A música voltou em outro lugar. Passe os dados dela para o arquivo de agora.',
            'The song came back somewhere else. Move its data to the file of now.',
          ),
          care: MaintenanceCare.copy,
          rest: rest,
          right: found != null,
        ),
      if (repeated > 0)
        _Line(
          id: 'repeated',
          icon: Icons.music_note,
          tone: roseTone,
          title: say(
            repeated == 1
                ? '1 música está repetida'
                : '${number(repeated)} músicas estão repetidas',
            repeated == 1
                ? '1 song is repeated'
                : '${number(repeated)} songs are repeated',
          ),
          about: say(
            'A mesma música em dois arquivos. O mais antigo fica oculto, e nenhum arquivo é apagado.',
            'The same song in two files. The older one is hidden, and no file is deleted.',
          ),
          care: MaintenanceCare.copy,
          action: say('Ver e ocultar', 'Review and hide'),
          onPressed: busy
              ? null
              : () => fix(
                  found!.repeated.pairs,
                  tone: roseTone,
                  title: say(
                    'Ocultar ${number(repeated)} ${repeated == 1 ? 'música repetida' : 'músicas repetidas'}?',
                    'Hide ${number(repeated)} repeated ${repeated == 1 ? 'song' : 'songs'}?',
                  ),
                  about: say(
                    'Reproduções, favoritas e playlists passam para o arquivo mais novo. O mais antigo some da biblioteca, mas continua na pasta. Para trazer de volta, use o filtro Ocultas, em Músicas.\n\nSão versões que você quer, como a de um álbum comemorativo? Marque só essas e use Manter as duas: elas não aparecem mais aqui.',
                    'Plays, favorites and playlists move to the newer file. The older one leaves the library but stays in its folder. To bring it back, use the Hidden filter, in Songs.\n\nAre they versions you want, such as an anniversary album? Mark only those and use Keep both: they do not appear here anymore.',
                  ),
                  action: say(
                    'Ocultar ${number(repeated)}',
                    'Hide ${number(repeated)}',
                  ),
                  done: say('Repetidas ocultadas.', 'Repeated songs hidden.'),
                  hide: true,
                ),
        ),
      if (repeated == 0)
        _Line(
          id: 'repeated',
          icon: Icons.music_note,
          tone: roseTone,
          title: say('Músicas repetidas', 'Repeated songs'),
          about: say(
            'A mesma música em dois arquivos. O mais antigo fica oculto, e nenhum arquivo é apagado.',
            'The same song in two files. The older one is hidden, and no file is deleted.',
          ),
          care: MaintenanceCare.copy,
          rest: rest,
          right: found != null,
        ),
      if (similar > 0)
        _Line(
          id: 'similar',
          icon: Icons.search,
          tone: limeTone,
          title: say(
            similar == 1
                ? '1 música parecida para conferir'
                : '${number(similar)} músicas parecidas para conferir',
            similar == 1
                ? '1 similar song to check'
                : '${number(similar)} similar songs to check',
          ),
          about: say(
            'Mesmo título, artista e duração, mas em álbuns diferentes ou em mais de dois arquivos. O app não muda essas sozinho.',
            'Same title, artist and duration, but in different albums or in more than two files. The app does not change these by itself.',
          ),
          care: MaintenanceCare.look,
          action: view,
          onPressed: () => list(
            say('Músicas parecidas', 'Similar songs'),
            limeTone,
            say(
              'Para ocultar uma delas, use o menu da música.',
              'To hide one of them, use the menu of the song.',
            ),
            [for (final group in found!.similar) (group.first.title, group)],
          ),
        ),
      if ((found?.kept ?? 0) > 0)
        _Line(
          id: 'kept',
          icon: Icons.library_music,
          tone: limeTone,
          title: say(
            '${count(found!.kept, ('repetida mantida', 'repetidas mantidas'), ('', ''))} por você',
            '${number(found.kept)} repeated kept by you',
          ),
          about: say(
            'As duas ficam na biblioteca e não são oferecidas de novo.',
            'Both stay in the library and are not offered again.',
          ),
          care: MaintenanceCare.look,
          action: say('Mostrar de novo', 'Show again'),
          onPressed: busy ? null : showKept,
        ),
      if (missing > 0)
        _Line(
          id: 'missing',
          icon: Icons.info_outline,
          tone: coralTone,
          title: say(
            missing == 1
                ? '1 música não foi encontrada'
                : '${number(missing)} músicas não foram encontradas',
            missing == 1
                ? '1 song was not found'
                : '${number(missing)} songs were not found',
          ),
          about: say(
            'O arquivo saiu da pasta ou a fonte está fora do ar. Os dados delas continuam guardados.',
            'The file left its folder or the source is out of the air. Their data is still kept.',
          ),
          care: MaintenanceCare.look,
          action: view,
          onPressed: () => forget(found!.missing),
        ),
      if (missing == 0)
        _Line(
          id: 'missing',
          icon: Icons.info_outline,
          tone: coralTone,
          title: say('Músicas não encontradas', 'Songs not found'),
          about: say(
            'O arquivo saiu da pasta ou a fonte está fora do ar. Os dados delas continuam guardados.',
            'The file left its folder or the source is out of the air. Their data is still kept.',
          ),
          care: MaintenanceCare.look,
          rest: rest,
          right: found != null,
        ),
      if (incomplete > 0)
        _Line(
          id: 'incomplete',
          icon: Icons.tune,
          tone: blueTone,
          title: say(
            '${count(incomplete, song, songEn)} com informações faltando',
            '${count(incomplete, song, songEn)} with missing information',
          ),
          about: say(
            'Sem artista, álbum, capa ou duração.',
            'Without artist, album, cover or duration.',
          ),
          care: MaintenanceCare.look,
          action: view,
          onPressed: () => list(
            say('Informações faltando', 'Missing information'),
            blueTone,
            say(
              'Uma música pode aparecer em mais de uma parte.',
              'A song can appear in more than one part.',
            ),
            [
              (
                say('Sem artista ou álbum', 'Without artist or album'),
                found!.health.untagged,
              ),
              (say('Sem capa', 'Without a cover'), found.health.noArtwork),
              (
                say(
                  'Informações não lidas na sincronização',
                  'Information not read during the sync',
                ),
                found.health.unread,
              ),
              (say('Sem duração', 'Without duration'), found.health.noDuration),
            ],
          ),
        ),
      if (incomplete == 0)
        _Line(
          id: 'incomplete',
          icon: Icons.tune,
          tone: blueTone,
          title: say('Informações faltando', 'Missing information'),
          about: say(
            'Sem artista, álbum, capa ou duração.',
            'Without artist, album, cover or duration.',
          ),
          care: MaintenanceCare.look,
          rest: rest,
          right: found != null,
        ),
    ];
  }

  Widget hero(LibraryCheckup? found, int kinds) => LayoutBuilder(
    builder: (context, box) {
      final roomy = box.maxWidth >= 620;
      return Material(
        color: amberTone.paper,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(roomy ? 40 : 28),
        child: Stack(
          children: [
            if (roomy && found != null)
              Positioned(
                right: 26,
                bottom: -70,
                child: ExcludeSemantics(
                  child: GhostText('$kinds', 280, amberTone.ghost),
                ),
              ),
            Padding(
              padding: EdgeInsets.all(roomy ? 36 : 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: roomy ? box.maxWidth * .68 : double.infinity,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: UiText(
                        'Manutenção da biblioteca',
                        style: displayStyle(
                          roomy ? 44 : 32,
                          color: amberTone.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      say(
                        'Procura todos os problemas de uma vez. Verificar só olha: nada muda até você escolher.',
                        'Looks for every problem at once. Checking only looks: nothing changes until you choose.',
                      ),
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.45,
                        color: amberTone.ink,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 18,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton(
                          key: const ValueKey('maintenance.check'),
                          style: FilledButton.styleFrom(
                            backgroundColor: mtInk,
                            foregroundColor: mtPaper,
                            disabledBackgroundColor: mtInk.withValues(
                              alpha: .75,
                            ),
                            disabledForegroundColor: mtPaper,
                            minimumSize: const Size(0, 50),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: busy ? null : check,
                          child: Text(
                            busy
                                ? say('Um momento…', 'One moment…')
                                : found == null
                                ? say(
                                    'Verificar a biblioteca',
                                    'Check the library',
                                  )
                                : say('Verificar de novo', 'Check again'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (found != null && !busy)
                          Text(
                            say(
                              '${count(found.total, ('música verificada', 'músicas verificadas'), ('song checked', 'songs checked'))} agora',
                              '${count(found.total, ('música verificada', 'músicas verificadas'), ('song checked', 'songs checked'))} now',
                            ),
                            style: TextStyle(
                              fontSize: 15,
                              color: amberTone.ink,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget panel(String title, String about, List<Widget> lines) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: LayoutBuilder(
      builder: (context, box) => PaperPanel(
        radius: box.maxWidth < 600 ? 26 : 36,
        padding: box.maxWidth < 600
            ? const EdgeInsets.fromLTRB(20, 22, 20, 8)
            : const EdgeInsets.fromLTRB(32, 28, 32, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: displayStyle(28, height: 1.1)),
            ),
            const SizedBox(height: 6),
            Text(
              about,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final (i, line) in lines.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              line,
            ],
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final found = checkup;
    final lines = findings(found);
    final kinds = found == null ? 0 : lines.where((l) => l is _Line && l.rest == null && l.id != 'kept').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero(found, kinds),
        if (message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: failed ? coralTone.paper : tealTone.paper,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                  child: SelectableText(
                    message,
                    key: const ValueKey('maintenance.message'),
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: failed ? coralTone.ink : tealTone.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        panel(
          found == null
              ? say('O que é verificado', 'What is checked')
              : found.clean
              ? say('Está tudo certo', 'Everything is right')
              : say('O que foi encontrado', 'What was found'),
          found == null
              ? say(
                  'Verificar a biblioteca procura tudo isto de uma vez.',
                  'Checking the library looks for all of this at once.',
                )
              : found.clean
              ? say(
                  'Nenhum problema encontrado na biblioteca.',
                  'No problem found in the library.',
                )
              : say(
                  'O que precisa de atenção tem um botão ao lado.',
                  'What needs attention has a button beside it.',
                ),
          lines,
        ),
        panel(
          say(
            'Algo não aparece como devia?',
            'Something does not appear as it should?',
          ),
          say(
            'Tente aqui antes de remover e adicionar a fonte de novo.',
            'Try here before removing and adding the source again.',
          ),
          [
            _Line(
              id: 'rebuild',
              icon: Icons.search,
              tone: limeTone,
              title: say(
                'A busca não acha uma música',
                'The search does not find a song',
              ),
              about: say(
                'Refaz a lista usada pela busca. Leva alguns segundos.',
                'Redoes the list used by the search. It takes a few seconds.',
              ),
              care: MaintenanceCare.safe,
              action: say('Refazer a busca', 'Redo the search'),
              onPressed: busy
                  ? null
                  : () => run(
                      rebuild,
                      say(
                        'Não foi possível refazer a busca. Aguarde a sincronização terminar.',
                        'The search could not be redone. Wait for the sync to end.',
                      ),
                    ),
            ),
            _Line(
              id: 'hidden',
              icon: Icons.visibility,
              tone: plumTone,
              title: say(
                'Uma música sumiu da biblioteca',
                'A song is gone from the library',
              ),
              about: say(
                'Pode estar oculta. A lista mostra todas as músicas ocultas, para trazer de volta as que você quiser.',
                'It may be hidden. The list shows every hidden song, to bring back the ones you want.',
              ),
              care: MaintenanceCare.safe,
              action: say('Ver músicas ocultas', 'See hidden songs'),
              onPressed: busy ? null : showHidden,
            ),
            _Line(
              id: 'read',
              icon: Icons.tune,
              tone: blueTone,
              title: say(
                'Os dados estão diferentes do arquivo',
                'The data is different from the file',
              ),
              about: say(
                'Lê de novo título, artista, álbum e capa. O que está no arquivo passa a valer.',
                'Reads title, artist, album and cover again. What is in the file wins.',
              ),
              care: MaintenanceCare.safe,
              action: say('Ler os arquivos de novo', 'Read the files again'),
              onPressed: busy ? null : () => readAgain(checkup),
            ),
            _Line(
              id: 'fullsync',
              icon: Icons.refresh,
              tone: tealTone,
              title: say('Músicas novas não aparecem', 'New songs do not appear'),
              about: say(
                'Na próxima sincronização, confere todas as pastas de novo. Pode demorar em bibliotecas grandes.',
                'On the next sync, checks every folder again. It can take a while in big libraries.',
              ),
              care: MaintenanceCare.safe,
              action: say('Conferir todas as pastas', 'Check every folder'),
              onPressed: busy
                  ? null
                  : () => run(
                      fullSync,
                      say(
                        'Não foi possível preparar a sincronização. Tente de novo.',
                        'The sync could not be prepared. Try again.',
                      ),
                    ),
            ),
          ],
        ),
        panel(
          say(
            'Tirar uma fonte sem perder nada',
            'Take out a source without losing anything',
          ),
          say(
            'Para trocar de computador, de pasta ou de serviço.',
            'To change computer, folder or service.',
          ),
          [
            _Line(
              id: 'archive',
              icon: Icons.storage,
              tone: clayTone,
              title: say('Arquivar uma fonte', 'Archive a source'),
              about: say(
                'A fonte sai do app. Reproduções, favoritas e playlists ficam guardadas e voltam se você adicionar a fonte de novo.',
                'The source leaves the app. Plays, favorites and playlists are kept and return if you add the source again.',
              ),
              care: MaintenanceCare.copy,
              action: say('Escolher fonte', 'Choose a source'),
              onPressed: busy ? null : () => run(archive, blocked),
            ),
          ],
        ),
        panel(
          say('Guardar ou enviar', 'Keep or send'),
          say(
            'Arquivos para você, que não mudam a biblioteca.',
            'Files for you, that do not change the library.',
          ),
          [
            _Line(
              id: 'export',
              icon: Icons.file_download,
              tone: blueTone,
              title: say('Lista de todas as músicas', 'List of every song'),
              about: say(
                'Uma planilha em CSV, com artista, álbum, formato e pasta.',
                'A CSV sheet, with artist, album, format and folder.',
              ),
              care: MaintenanceCare.look,
              action: say('Exportar', 'Export'),
              onPressed: busy
                  ? null
                  : () => run(
                      export,
                      say(
                        'Não foi possível exportar a lista.',
                        'The list could not be exported.',
                      ),
                    ),
            ),
            _Line(
              id: 'summary',
              icon: Icons.info_outline,
              tone: violetTone,
              title: say('Resumo para pedir ajuda', 'Summary to ask for help'),
              about: say(
                'Só os números da biblioteca, sem nomes de músicas nem de pastas.',
                'Only the numbers of the library, without names of songs or folders.',
              ),
              care: MaintenanceCare.look,
              action: say('Copiar', 'Copy'),
              onPressed: busy
                  ? null
                  : () => run(
                      summary,
                      say(
                        'Não foi possível copiar o resumo.',
                        'The summary could not be copied.',
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One problem or tool: what it is, what it does with the data and its button.
/// What was checked and has nothing wrong. Always green, also with "Make it
/// pop" turned off: it is a state and not a decoration.
class RightTag extends StatelessWidget {
  const RightTag(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final tone = limeTone.fixed;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.paper,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 7, 16, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MtIcon(Icons.check, size: 18, color: tone.ink),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: tone.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.id,
    required this.icon,
    required this.tone,
    required this.title,
    required this.about,
    required this.care,
    this.action = '',
    this.onPressed,
    this.rest,
    this.right = false,
  });
  final String id, title, about, action;

  /// In place of the button when there is nothing to do.
  final String? rest;

  /// Whether [rest] says that it was checked and nothing is wrong.
  final bool right;
  final IconData icon;
  final Tone tone;
  final MaintenanceCare care;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final copies = care == MaintenanceCare.copy;
    final mark = Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.paper, shape: BoxShape.circle),
      child: MtIcon(icon, size: 24, color: tone.ink),
    );
    final tag = DecoratedBox(
      decoration: BoxDecoration(
        color: copies
            ? amberTone.paper
            : colors.onSurface.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          switch (care) {
            MaintenanceCare.look => uiFormat(context, 'Só consulta', 'Only shows'),
            MaintenanceCare.safe => uiFormat(
              context,
              'Não muda dados',
              'Changes no data',
            ),
            MaintenanceCare.copy => uiFormat(
              context,
              'Guarda uma cópia antes',
              'Keeps a copy first',
            ),
          },
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: copies ? amberTone.ink : colors.onSurface,
          ),
        ),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              title,
              key: ValueKey('maintenance.title.$id'),
              style: const TextStyle(
                fontSize: 18,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
            tag,
          ],
        ),
        const SizedBox(height: 4),
        Text(
          about,
          style: TextStyle(
            fontSize: 15,
            height: 1.4,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final Widget button = rest != null && right
        ? RightTag(rest!, key: ValueKey('maintenance.rest.$id'))
        : rest != null
        ? Text(
            rest!,
            key: ValueKey('maintenance.rest.$id'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
          )
        : OutlinedButton(
      key: ValueKey('maintenance.$id'),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.onSurface,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: const StadiumBorder(),
        side: BorderSide(color: colors.outline, width: 1.5),
      ),
      onPressed: onPressed,
      child: Text(
        action,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 620 * letterGrowth(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      mark,
                      const SizedBox(width: 16),
                      Expanded(child: text),
                    ],
                  ),
                  const SizedBox(height: 14),
                  button,
                ],
              )
            : Row(
                children: [
                  mark,
                  const SizedBox(width: 20),
                  Expanded(child: text),
                  const SizedBox(width: 24),
                  button,
                ],
              ),
      ),
    );
  }
}

class _CopyNote extends StatelessWidget {
  const _CopyNote();
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: amberTone.paper,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Text(
        uiFormat(
          context,
          'Antes de mudar, o app guarda uma cópia do banco de dados.',
          'Before changing, the app keeps a copy of the database.',
        ),
        style: TextStyle(fontSize: 15, height: 1.4, color: amberTone.ink),
      ),
    ),
  );
}

String _file(Track track) =>
    path.posix.basename(track.sourceFilePath.replaceAll(r'\', '/'));

/// What stays and what gives its data away, song by song.
class _PairsDialog extends StatefulWidget {
  const _PairsDialog({
    required this.pairs,
    required this.tone,
    required this.title,
    required this.about,
    required this.action,
    required this.hide,
  });
  final List<ConvertedPair> pairs;
  final Tone tone;
  final String title, about, action;
  final bool hide;
  @override
  State<_PairsDialog> createState() => _PairsDialogState();
}

class _PairsDialogState extends State<_PairsDialog> {
  bool all = false;

  /// Repeated songs are chosen one by one.
  late final chosen = widget.pairs.toSet();

  Widget pair(BuildContext context, ConvertedPair pair) {
    final colors = Theme.of(context).colorScheme;
    final song = pair.converted;
    Widget side(String label, Track track) => Expanded(
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            TextSpan(text: _file(track)),
          ],
        ),
        style: TextStyle(
          fontSize: 14,
          height: 1.4,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (widget.hide) ...[
                Checkbox(
                  key: ValueKey('maintenance.pair.${pair.previous.id}'),
                  semanticLabel: song.title,
                  value: chosen.contains(pair),
                  onChanged: (on) => setState(
                    () => on == true ? chosen.add(pair) : chosen.remove(pair),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  [
                    song.title,
                    if (song.artist.isNotEmpty) song.artist,
                    if (widget.hide && song.album.isNotEmpty) song.album,
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(uiFormat(context, 'Fica', 'Stays'), song),
              const SizedBox(width: 16),
              side(
                widget.hide
                    ? uiFormat(context, 'Oculta', 'Hides')
                    : uiFormat(context, 'Antes', 'Before'),
                pair.previous,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.pairs.length;
    final shown = all || total <= 4 ? total : 3;
    final height = MediaQuery.sizeOf(context).height;
    return MtDialog(
      tone: widget.tone,
      title: Text(widget.title),
      content: SizedBox(
        width: 700,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height * .6),
          child: CustomScrollView(
            key: const ValueKey('maintenance.pairs'),
            shrinkWrap: shown <= 4,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    widget.about,
                    style: const TextStyle(fontSize: 16, height: 1.45),
                  ),
                ),
              ),
              if (shown > 4)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: _CopyNote(),
                  ),
                ),
              SliverList.builder(
                itemCount: shown,
                itemBuilder: (context, i) => pair(context, widget.pairs[i]),
              ),
              if (shown < total)
                SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const ValueKey('maintenance.pairs.all'),
                      onPressed: () => setState(() => all = true),
                      child: Text(
                        uiFormat(
                          context,
                          total - shown == 1
                              ? 'Ver a outra'
                              : 'Ver as outras ${thousands(context, total - shown)}',
                          total - shown == 1
                              ? 'See the other one'
                              : 'See the other ${thousands(context, total - shown)}',
                        ),
                      ),
                    ),
                  ),
                ),
              if (shown <= 4)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: _CopyNote(),
                  ),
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
        if (widget.hide)
          OutlinedButton(
            key: const ValueKey('maintenance.keep'),
            onPressed: chosen.isEmpty
                ? null
                : () => Navigator.pop(context, (false, chosen.toList())),
            child: Text(
              uiFormat(
                context,
                'Manter as duas em ${thousands(context, chosen.length)}',
                'Keep both in ${thousands(context, chosen.length)}',
              ),
            ),
          ),
        FilledButton(
          key: const ValueKey('maintenance.confirm'),
          onPressed: chosen.isEmpty
              ? null
              : () => Navigator.pop(context, (true, chosen.toList())),
          child: Text(
            widget.hide
                ? uiFormat(
                    context,
                    'Ocultar ${thousands(context, chosen.length)}',
                    'Hide ${thousands(context, chosen.length)}',
                  )
                : widget.action,
          ),
        ),
      ],
    );
  }
}

/// Songs that are not in their folder, by album, to choose which ones leave
/// the database.
class _MissingDialog extends StatefulWidget {
  const _MissingDialog({
    required this.tracks,
    required this.store,
    this.hidden = false,
  });

  /// They are hidden, and the ones chosen show again.
  final bool hidden;
  final List<Track> tracks;
  final LibraryStore store;
  @override
  State<_MissingDialog> createState() => _MissingDialogState();
}

class _MissingDialogState extends State<_MissingDialog> {
  final chosen = <String>{};
  late final albums = () {
    final result = <String, List<Track>>{};
    for (final track in widget.tracks) {
      (result['${track.mainArtist}|${track.album}'] ??= []).add(track);
    }
    final keys = {for (final key in result.keys) key: sortKey(key)};
    final order = result.keys.toList()
      ..sort((a, b) => keys[a]!.compareTo(keys[b]!));
    return [for (final key in order) result[key]!..sort(compareAlbumTracks)];
  }();

  String say(String pt, String en) => uiFormat(context, pt, en);

  void mark(List<Track> tracks, bool on) => setState(() {
    for (final track in tracks) {
      on ? chosen.add(track.id) : chosen.remove(track.id);
    }
  });

  bool? stateOf(List<Track> tracks) {
    final n = tracks.where((t) => chosen.contains(t.id)).length;
    return n == 0
        ? false
        : n == tracks.length
        ? true
        : null;
  }

  Future<void> remove() async {
    final ids = chosen.toList();
    final uses = await widget.store.usesOf(ids);
    if (!mounted) return;
    String n(int value) => thousands(context, value);
    final one = ids.length == 1;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        tone: coralTone,
        title: Text(
          uiFormat(
            context,
            'Remover ${n(ids.length)} ${one ? 'música' : 'músicas'} do banco?',
            'Remove ${n(ids.length)} ${one ? 'song' : 'songs'} from the database?',
          ),
        ),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                uiFormat(
                  context,
                  'Saem junto: ${n(uses.plays)} reproduções, ${n(uses.favorites)} favoritas e ${n(uses.playlists)} lugares em playlists. As Estatísticas deixam de contar essas reproduções.\n\nSe o arquivo voltar um dia, a música entra como nova.',
                  'Also leaving: ${n(uses.plays)} plays, ${n(uses.favorites)} favorites and ${n(uses.playlists)} places in playlists. Statistics stop counting these plays.\n\nIf the file returns one day, the song enters as a new one.',
                ),
                style: const TextStyle(fontSize: 16, height: 1.45),
              ),
              const SizedBox(height: 20),
              const _CopyNote(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('maintenance.forget.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Remover'),
          ),
        ],
      ),
    );
    if (sure == true && mounted) Navigator.pop(context, ids);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = <Object>[
      for (final album in albums) ...[album, ...album],
    ];
    Widget box(bool? value, List<Track> tracks, String label) => Checkbox(
      semanticLabel: label,
      value: value,
      tristate: value == null,
      onChanged: (_) => mark(tracks, value != true),
    );
    return MtDialog(
      tone: widget.hidden ? limeTone : coralTone,
      title: Text(
        widget.hidden
            ? say('Músicas ocultas', 'Hidden songs')
            : say('Músicas não encontradas', 'Songs not found'),
      ),
      detail: Text(
        widget.hidden
            ? say(
                'Marque as que devem voltar para a biblioteca.',
                'Mark the ones that should return to the library.',
              )
            : say(
          'Vai voltar? Coloque o arquivo no lugar e sincronize: os dados continuam. Não vai? Marque e remova do banco.',
          'Coming back? Put the file in place and sync: the data is kept. Not coming back? Mark it and remove it from the database.',
        ),
      ),
      content: SizedBox(
        width: 640,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              key: const ValueKey('maintenance.missing.all'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              tristate: true,
              value: stateOf(widget.tracks),
              onChanged: (_) =>
                  mark(widget.tracks, stateOf(widget.tracks) != true),
              title: Text(
                say(
                  'Todas (${thousands(context, widget.tracks.length)})',
                  'All (${thousands(context, widget.tracks.length)})',
                ),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                key: const ValueKey('maintenance.tracks'),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  if (rows[i] case final List<Track> album) {
                    final name = album.first.album.isEmpty
                        ? say('Sem álbum', 'No album')
                        : album.first.album;
                    return Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 8 : 20),
                      child: Row(
                        children: [
                          box(stateOf(album), album, name),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$name · ${album.first.mainArtist}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: displayStyle(18, height: 1.2),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final track = rows[i] as Track;
                  return InkWell(
                    onTap: () => mark([track], !chosen.contains(track.id)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 0, 4),
                      child: Row(
                        children: [
                          box(chosen.contains(track.id), [track], track.title),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  track.sourceFilePath,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(
            ClipboardData(
              text: [
                for (final album in albums)
                  for (final track in album)
                    '${track.artist} - ${track.album} - ${track.title} [${track.provider}] ${track.sourceFilePath}',
              ].join('\n'),
            ),
          ),
          child: const UiText('Copiar lista'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Fechar'),
        ),
        FilledButton(
          key: const ValueKey('maintenance.forget'),
          onPressed: chosen.isEmpty
              ? null
              : widget.hidden
              ? () => Navigator.pop(context, chosen.toList())
              : remove,
          child: Text(
            widget.hidden
                ? chosen.isEmpty
                      ? say('Mostrar na biblioteca', 'Show in the library')
                      : say(
                          'Mostrar ${thousands(context, chosen.length)} na biblioteca',
                          'Show ${thousands(context, chosen.length)} in the library',
                        )
                : chosen.isEmpty
                ? say('Remover do banco', 'Remove from the database')
                : say(
                    'Remover ${thousands(context, chosen.length)} do banco',
                    'Remove ${thousands(context, chosen.length)} from the database',
                  ),
          ),
        ),
      ],
    );
  }
}

/// Songs in parts, whole: the list draws only what is on the screen.
class _TracksDialog extends StatelessWidget {
  const _TracksDialog({
    required this.title,
    required this.tone,
    required this.about,
    required this.parts,
  });
  final String title, about;
  final Tone tone;
  final List<(String, List<Track>)> parts;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = <Object>[
      for (final (name, tracks) in parts)
        if (tracks.isNotEmpty) ...[
          if (name.isNotEmpty) '$name (${thousands(context, tracks.length)})',
          ...tracks,
        ],
    ];
    return MtDialog(
      tone: tone,
      title: Text(title),
      detail: Text(about),
      content: SizedBox(
        width: 640,
        height: 420,
        child: ListView.builder(
          key: const ValueKey('maintenance.tracks'),
          itemCount: rows.length,
          itemBuilder: (context, i) => switch (rows[i]) {
            final Track track => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.artist.isEmpty
                        ? track.title
                        : '${track.title} · ${track.artist}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    track.sourceFilePath,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            final Object name => Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 22, bottom: 6),
              child: Semantics(
                header: true,
                child: Text('$name', style: displayStyle(20, height: 1.2)),
              ),
            ),
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(
            ClipboardData(
              text: [
                for (final row in rows)
                  row is Track
                      ? '${row.artist} - ${row.album} - ${row.title} [${row.provider}] ${row.sourceFilePath}'
                      : '\n$row',
              ].join('\n').trim(),
            ),
          ),
          child: const UiText('Copiar lista'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Fechar'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

/// Filters of a library list (4.1 design): quick toggles first, then what is
/// played (artist, album, genre, year, format), where it comes from and the
/// visibility. Long lists open a searchable picker; the footer counts the
/// songs that pass before the filters are applied.
class CatalogFiltersDialog extends StatefulWidget {
  const CatalogFiltersDialog({
    super.key,
    required this.index,
    required this.initial,
    required this.category,
    required this.categoryLabel,
    this.query = '',
  });

  final CatalogIndex index;
  final CatalogFilters initial;
  final String category, categoryLabel, query;

  @override
  State<CatalogFiltersDialog> createState() => _CatalogFiltersDialogState();
}

class _CatalogFiltersDialogState extends State<CatalogFiltersDialog> {
  late final draft = CatalogFilters.fromJson(widget.initial.toJson());
  late final List<Track> all = widget.index.tracks;
  late final Map<String, String> sources = widget.index.sourceOptions;
  late final accounts = _options(all.map((t) => t.account));
  late final folders = _options(all.map(trackFolder));
  late final artists = _options(all.expand((t) => t.artistNames));
  late final genres = _options(all.expand((t) => t.genreNames));
  late final formats = _options(all.map(trackFormat));
  late final years = {
    for (final year
        in (all
                .map((t) => t.year)
                .whereType<int>()
                .where((y) => y > 0)
                .toSet()
                .toList()
              ..sort((a, b) => b.compareTo(a))))
      '$year': '$year',
  };
  late final albums = withAlbum
      ? {
          for (final g in widget.index.groups('albums', all))
            g.id: g.tracks.first.albumArtistNames.isEmpty
                ? g.name
                : '${g.name} · ${g.tracks.first.albumArtistNames.join('; ')}',
        }
      : const <String, String>{};

  bool get withAlbum =>
      {'songs', 'favorites', 'offline', 'folders'}.contains(widget.category);
  bool get songList =>
      {'songs', 'favorites', 'offline'}.contains(widget.category);
  bool get artistList =>
      {'artists', 'albumArtists'}.contains(widget.category);

  static Map<String, String> _options(Iterable<String> values) {
    final sorted = values.where((v) => v.trim().isNotEmpty).toSet().toList()
      ..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
    return {for (final v in sorted) v: v};
  }

  int? counted;
  String countedFor = '';
  int get matching {
    final key = draft.toJson().toString();
    if (key != countedFor) {
      countedFor = key;
      counted = widget.index.count(draft, text: widget.query);
    }
    return counted!;
  }

  String tr(String value) => ui(context, value);

  void change(VoidCallback edit) => setState(edit);

  Future<void> search(
    String title,
    Map<String, String> options,
    void Function(String) chosen,
  ) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _SearchPicker(title: tr(title), options: options),
    );
    if (value != null) change(() => chosen(value));
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      tr(text).toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: .8,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  /// Rounded field that shows the choice and opens the searchable picker.
  Widget searchField(
    String key,
    String label,
    String value,
    Map<String, String> options,
    void Function(String) chosen,
  ) {
    final colors = Theme.of(context).colorScheme;
    final shown = value.isEmpty ? tr('Todos') : options[value] ?? value;
    return SettingRow(
      label: label,
      controlWidth: 300,
      // Same pill as the selects (RoundedSelect), with search instead of a menu.
      control: Material(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: InkWell(
          key: ValueKey('filters.$key'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => search(label, options, chosen),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    shown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: value.isEmpty
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ),
                  ),
                ),
                if (value.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: MtIcon(
                      Icons.search,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  IconButton(
                    key: ValueKey('filters.$key.clear'),
                    tooltip: tr('Limpar'),
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => change(() => chosen('')),
                    icon: const MtIcon(Icons.close),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget select(
    String key,
    String label,
    String value,
    Map<String, String> options,
    void Function(String) chosen,
  ) => SettingRow(
    label: label,
    controlWidth: 300,
    control: MtSelect<String>(
      key: ValueKey('filters.$key.$value'),
      value: options.containsKey(value) ? value : '',
      translate: false,
      items: {'': tr('Todos'), ...options},
      onChanged: (v) => change(() => chosen(v)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = matching;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${tr('Filtros')} · ${tr(widget.categoryLabel)}',
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Fechar'),
                    onPressed: () => Navigator.pop(context),
                    icon: const MtIcon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading('Mostrar só'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          key: const ValueKey('filters.favorites'),
                          label: Text(tr('Favoritas')),
                          selected: draft.favorites,
                          onSelected: (v) => change(() => draft.favorites = v),
                        ),
                        if (!artistList)
                          FilterChip(
                            key: const ValueKey('filters.offline'),
                            label: Text(tr('Disponíveis offline')),
                            selected: draft.offline,
                            onSelected: (v) =>
                                change(() => draft.offline = v),
                          ),
                      ],
                    ),
                    heading('Escuta'),
                    MtSegments<String>(
                      keyPrefix: 'filters.heard',
                      value: draft.heard,
                      items: {
                        'all': uiFormat(context, 'Todas', 'All'),
                        'heard': tr('Ouvidas'),
                        'unheard': tr('Nunca ouvidas'),
                      },
                      onChanged: (v) => change(() => draft.heard = v),
                    ),
                    heading('Conteúdo'),
                    searchField(
                      'artist',
                      'Artista',
                      draft.artist,
                      artists,
                      (v) => draft.artist = v,
                    ),
                    if (withAlbum)
                      searchField(
                        'album',
                        'Álbum',
                        draft.album,
                        albums,
                        (v) => draft.album = v,
                      ),
                    searchField(
                      'genre',
                      'Gênero',
                      draft.genre,
                      genres,
                      (v) => draft.genre = v,
                    ),
                    if (years.isNotEmpty)
                      select(
                        'year',
                        'Ano de lançamento',
                        draft.year,
                        years,
                        (v) => draft.year = v,
                      ),
                    if (songList && formats.length > 1)
                      select(
                        'format',
                        'Formato',
                        draft.format,
                        formats,
                        (v) => draft.format = v,
                      ),
                    heading('Origem'),
                    if (sources.length > 1)
                      select(
                        'source',
                        'Fonte',
                        draft.source,
                        sources,
                        (v) => draft.source = v,
                      ),
                    if (accounts.length > 1)
                      select(
                        'account',
                        'Conta',
                        draft.account,
                        accounts,
                        (v) => draft.account = v,
                      ),
                    searchField(
                      'folder',
                      'Pasta (inclui subpastas)',
                      draft.folder,
                      folders,
                      (v) => draft.folder = v,
                    ),
                    heading('Visibilidade na biblioteca'),
                    MtSegments<String>(
                      keyPrefix: 'filters.visibility',
                      value: draft.visibility,
                      items: {
                        'visible': tr('Visíveis'),
                        'all': tr('Visíveis e ocultos'),
                        'hidden': tr('Só ocultos'),
                      },
                      onChanged: (v) => change(() => draft.visibility = v),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    uiFormat(
                      context,
                      '$total ${total == 1 ? 'música' : 'músicas'} com estes filtros',
                      '$total ${total == 1 ? 'song' : 'songs'} with these filters',
                    ),
                    key: const ValueKey('filters.count'),
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  Wrap(
                    spacing: 12,
                    children: [
                      TextButton(
                        key: const ValueKey('filters.clear'),
                        onPressed: draft.active
                            ? () => change(() {
                                draft
                                  ..source = ''
                                  ..account = ''
                                  ..folder = ''
                                  ..artist = ''
                                  ..album = ''
                                  ..genre = ''
                                  ..year = ''
                                  ..format = ''
                                  ..heard = 'all'
                                  ..visibility = 'visible'
                                  ..favorites = false
                                  ..offline = false;
                              })
                            : null,
                        child: Text(tr('Limpar tudo')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(tr('Cancelar')),
                      ),
                      FilledButton(
                        key: const ValueKey('filters.apply'),
                        onPressed: () => Navigator.pop(context, draft),
                        child: Text(tr('Aplicar filtros')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Searchable list for long choices (artists, albums, genres, folders).
class _SearchPicker extends StatefulWidget {
  const _SearchPicker({required this.title, required this.options});
  final String title;
  final Map<String, String> options;
  @override
  State<_SearchPicker> createState() => _SearchPickerState();
}

class _SearchPickerState extends State<_SearchPicker> {
  String text = '';
  late final keys = {
    for (final e in widget.options.entries) e.key: searchKey(e.value),
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final query = searchKey(text.trim());
    final found = [
      for (final e in widget.options.entries)
        if (query.isEmpty || keys[e.key]!.contains(query)) e,
    ];
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: ui(context, 'Fechar'),
                    onPressed: () => Navigator.pop(context),
                    icon: const MtIcon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                key: const ValueKey('filters.search'),
                autofocus: true,
                onChanged: (v) => setState(() => text = v),
                decoration: InputDecoration(
                  hintText: ui(context, 'Buscar'),
                  prefixIcon: const MtIcon(Icons.search, size: 20),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                children: [
                  if (query.isEmpty)
                    ListTile(
                      title: Text(ui(context, 'Todos')),
                      onTap: () => Navigator.pop(context, ''),
                    ),
                  for (final e in found.take(300))
                    ListTile(
                      dense: true,
                      title: Text(
                        e.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, e.key),
                    ),
                  if (found.length > 300)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        ui(context, 'Digite para ver mais resultados.'),
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  if (found.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        ui(context, 'Nenhum resultado'),
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

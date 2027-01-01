part of 'catalog_browser.dart';

// The pages of the library in the vivid design: headings, genres, years,
// artists and albums, and the page of each one of them.

/// What the page of an artist, an album, a genre or a year shows besides its
/// list, kept while its songs and the plays are the same.
class CollectionOverview {
  CollectionOverview(this.key);
  final String key;
  int heard = 0;
  Duration time = Duration.zero;

  /// The most played first; only songs that were played.
  List<Track> top = const [];
  List<CatalogGroup> artists = const [], albums = const [];

  /// Decades of a genre, or the years beside an opened one.
  List<CatalogGroup> eras = const [];
}

String decadeName(BuildContext context, int decade) => uiFormat(
  context,
  decade >= 2000 ? 'Anos $decade' : 'Anos ${decade % 100}',
  '${decade}s',
);

String shortYear(int year) => (year % 100).toString().padLeft(2, '0');

extension VividCatalog on CatalogBrowserState {
  int plays(Track track) => index.plays(track);

  /// The color of an opened group is the one of the card it came from.
  Tone toneOfGroup(CatalogGroup group, String type) {
    if (type == 'years' || type == 'decades') {
      final year = int.tryParse(group.id.split('|').last);
      return year == null ? nightTone(context) : decadeTone(year);
    }
    final place = groupTones['$type|${group.id}'];
    return place == null
        ? toneFor(context, group.name)
        : toneAt(context, place);
  }

  Tone decadeTone(int year) => toneAt(context, (202 - year ~/ 10) % 8);

  Tone placeTone(CatalogGroup group, String type, int place) {
    groupTones['$type|${group.id}'] = place;
    return toneAt(context, place);
  }

  /// Nothing narrows the list, so the cards above it make sense.
  bool get wholeList =>
      !filters.active &&
      !favoritesPage &&
      widget.query.trim().isEmpty &&
      !picking &&
      selectedIds.isEmpty &&
      !showSelection;

  Widget dockSpace() => SliverToBoxAdapter(
    child: SizedBox(height: DockInset.of(context) + 24),
  );

  // Headings ---------------------------------------------------------------

  Widget pageHeading(String about) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: UiText(
            widget.pageTitle ?? catalogCategories[category]!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayStyle(
              52,
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.12,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          about,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
    final tabs = favoritesPage
              ? MtSegments<String>(
                  value: favoriteTab,
                  items: const {
                    'all': 'All',
                    'songs': 'Songs',
                    'albums': 'Albums',
                    'artists': 'Artists',
                  },
                  keyPrefix: 'favorites',
                  onChanged: chooseFavoriteTab,
                )
              : MtSegments<bool>(
                  key: const ValueKey('catalog.quickFavorites'),
                  value: quickFavorites,
                  items: const {false: 'All', true: 'Favorites'},
                  onChanged: setQuickFavorites,
                );
    // The tabs are always whole; the order and the view scroll when there is
    // little room.
    Widget controls(double width) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (width < 560) Flexible(child: tabs) else tabs,
        const SizedBox(width: 8),
        if (controlsExpanded) ...[
          Flexible(child: toolbar()),
          const SizedBox(width: 8),
        ],
        IconButton.outlined(
          key: const ValueKey('catalog.controls.toggle'),
          tooltip: ui(context, 'Visualização e ordenação'),
          style: IconButton.styleFrom(minimumSize: const Size.square(40)),
          isSelected: controlsExpanded,
          onPressed: () => change(() => controlsExpanded = !controlsExpanded),
          icon: MtIcon(
            controlsExpanded ? Icons.chevron_right : Icons.tune,
            size: 20,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth <
              // The same open or closed: the controls never change lines, and
              // scroll when the title leaves them little room.
              (favoritesPage ? 900 : 720)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: controls(box.maxWidth),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: title),
                const SizedBox(width: 20),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .74),
                  child: controls(box.maxWidth),
                ),
              ],
            ),
    );
  }

  void chooseFavoriteTab(String value) => change(() {
    favoriteTab = value;
    clearSelection();
    loadSort();
  });

  /// The line under the name of the page.
  String pageAbout() {
    String count(int n, String one, String many) =>
        '${thousands(context, n)} ${ui(context, n == 1 ? one : many)}';
    if (favoritesPage) {
      final songs = favoriteData.tracks.length,
          albums = favoriteData.albums.length,
          artists = favoriteData.artists.length;
      final parts = [
        count(songs, 'música', 'músicas'),
        count(albums, 'álbum', 'álbuns'),
        count(artists, 'artista', 'artistas'),
      ];
      return uiFormat(
        context,
        '${parts[0]}, ${parts[1]} e ${parts[2]}',
        '${parts[0]}, ${parts[1]} and ${parts[2]}',
      );
    }
    if ({'songs', 'favorites', 'offline'}.contains(category)) {
      if (pageLoading && !pageHasData) return '';
      final time = pageTotal == widget.tracks.length
          ? libraryFacts().time
          : Duration.zero;
      return [
        count(pageTotal, 'música', 'músicas'),
        if (time.inMinutes > 0) minutesOf(context, time),
      ].join(' · ');
    }
    final shown = shownGroups.length;
    if (shown == 0) return '';
    switch (category) {
      case 'albums':
        return count(shown, 'álbum', 'álbuns');
      case 'artists' || 'albumArtists':
        return count(shown, 'artista', 'artistas');
      case 'genres':
        return count(shown, 'gênero', 'gêneros');
      case 'years':
        final years = [
          for (final g in shownGroups) ?int.tryParse(g.id),
        ]..sort();
        final n = count(years.length, 'ano', 'anos');
        if (years.length < 2) return n;
        return uiFormat(
          context,
          '$n, de ${years.first} a ${years.last}',
          '$n, from ${years.first} to ${years.last}',
        );
      default:
        return '';
    }
  }

  /// Counts over the whole library for the cards of Songs.
  ({List<Track> unheard, List<Track> recent, Duration time}) libraryFacts() {
    final key =
        '${widget.revision}|$dataRevision|${memory.statsVersion}|${identityHashCode(widget.tracks)}|${widget.tracks.length}|${stats.length}';
    if (factsKey == key) return facts!;
    factsKey = key;
    final since = DateTime.now().subtract(const Duration(days: 30));
    final unheard = <Track>[], recent = <Track>[];
    var time = Duration.zero;
    for (final t in widget.tracks) {
      time += t.duration;
      if (plays(t) == 0) unheard.add(t);
      if (t.addedAt?.isAfter(since) ?? false) recent.add(t);
    }
    recent.sort((a, b) => b.addedAt!.compareTo(a.addedAt!));
    return facts = (unheard: unheard, recent: recent, time: time);
  }

  /// The name of the page, its buttons and its filters.
  List<Widget> headingParts() => [
    pageHeading(pageAbout()),
    if (filters.active && !favoritesPage) ...[
      const SizedBox(height: 12),
      filtersBar(),
    ],
    const SizedBox(height: 24),
  ];

  /// The heading as the first part of the list, when it leaves with it.
  List<Widget> scrolledHeading() => [
    if (headingInside) ...[
      SizedBox(height: TopInset.of(context) + 12),
      ...headingParts(),
    ],
  ];

  // Lists of groups --------------------------------------------------------

  /// The list under its cards; the scroll keeps the place of the list.
  Widget groupScroll(List<Widget> top, List<Widget> slivers) =>
      CustomScrollView(
        // Another page starts from its own top.
        key: ValueKey('groups.$category.$favoriteTab'),
        controller: rootScroll,
        slivers: [
          for (final part in scrolledHeading()) SliverToBoxAdapter(child: part),
          for (final part in top) SliverToBoxAdapter(child: part),
          ...slivers,
          dockSpace(),
        ],
      );

  /// The cover or the portrait of a group, its name and one line more.
  Widget coverTile(
    CatalogGroup g,
    String type, {
    String? under,
    Widget? badge,
    VoidCallback? onTap,
    int lines = 1,
  }) {
    final round = CatalogBrowserState.roundCovers(type);
    final align = round ? TextAlign.center : TextAlign.start;
    final year = type == 'albums' ? albumReleaseYear(g) : null;
    final second =
        under ??
        (type == 'albums'
            ? [
                g.tracks.first.albumArtistNames.join('; '),
                if (year != null) '$year',
              ].join(' · ')
            : uiCount(context, g.tracks.length, 'faixa', 'faixas'));
    return dragAlbum(
      g,
      type,
      ItemActionRegion(
        child: InkWell(
          key: ValueKey('collection.${g.id}'),
          // Cards react to hover on the artwork (CoverStack), not with a box.
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          onTap: onTap ?? () => tapGroup(g, type),
          borderRadius: BorderRadius.circular(26),
          child: Column(
            crossAxisAlignment: round
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: _CoverClip(
                  round: round,
                  child: CoverStack(
                    cover: CoverNote(
                      note: badge,
                      child: groupImage(
                        g,
                        type,
                        offline: g.tracks.every((t) => offline.contains(t.id)),
                      ),
                    ),
                    actions: [
                      (
                        Alignment.topLeft,
                        IconButton(
                          tooltip: ui(context, 'Reproduzir'),
                          onPressed: () => batch(
                            'play',
                            type == 'albums' ? ordered(g.tracks) : g.tracks,
                          ),
                          icon: const MtIcon(Icons.play_arrow),
                        ),
                      ),
                      (
                        Alignment.bottomRight,
                        actions(g.tracks, collection: collectionKey(g, type)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                g.name,
                maxLines: lines,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (second.isNotEmpty)
                Text(
                  second,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: align,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  double get tileText => 14 + 44 * MediaQuery.textScalerOf(context).scale(1);

  /// One line of a list of groups.
  Widget groupLine(CatalogGroup g, String type, {bool last = false}) {
    final theme = Theme.of(context);
    final detail = view == 'detailed'
        ? '${uiCount(context, g.tracks.length, 'música', 'músicas')} · ${uiCount(context, index.groups('albums', g.tracks).length, 'álbum', 'álbuns')} · ${catalogTime(g.tracks.fold(Duration.zero, (sum, t) => sum + t.duration))}'
        : [
            if (type == 'albums') g.tracks.first.albumArtistNames.join('; '),
            uiCount(context, g.tracks.length, 'música', 'músicas'),
          ].join(' · ');
    return pickable(
      g,
      dragAlbum(
        g,
        type,
        ItemActionRegion(
          child: Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: last
                    ? null
                    : Border(
                        bottom: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
              ),
              child: ListTile(
                key: ValueKey('collection.${g.id}'),
                dense: dense,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                leading: SizedBox.square(
                  dimension: dense ? 36 : 48,
                  child: groupImage(g, type),
                ),
                title: Text(
                  g.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: actions(g.tracks, collection: collectionKey(g, type)),
                onTap: () => tapGroup(g, type),
              ),
            ),
          ),
        ),
      ),
      radius: 18,
    );
  }

  // Genres -----------------------------------------------------------------

  Widget genrePage(List<CatalogGroup> values) {
    final bySize = List.of(values)
      ..sort((a, b) {
        final size = b.tracks.length.compareTo(a.tracks.length);
        return size != 0 ? size : a.name.compareTo(b.name);
      });
    final big = bySize.take(7).toList();
    final ids = {for (final g in big) g.id};
    final others = [
      for (final g in values)
        if (!ids.contains(g.id)) g,
    ];
    shownGroups = [...big, ...others];
    // The size chosen in View; Medium keeps the measures of the design.
    final factor = (cardSizes.gridWidth / 196).clamp(.7, 1.7);
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 1000
            ? 6
            : box.maxWidth >= 680
            ? 4
            : 2;
        final places = genrePlaces(columns, big.length);
        final scale = letterGrowth(context);
        return groupScroll(
          [
            if (big.isNotEmpty) ...[
              VividGrid(
                columns: columns,
                row: 240,
                places: places,
                children: [
                  for (final (i, g) in big.indexed)
                    pickable(
                      g,
                      genreCard(g, placeTone(g, 'genres', i), places[i]),
                      radius: 36,
                    ),
                ],
              ),
              if (others.isNotEmpty)
                SectionTitle(
                  uiFormat(context, 'Mais gêneros', 'More genres'),
                ),
            ],
          ],
          [
            SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 236 * factor,
                mainAxisExtent: 130 * factor.clamp(.85, 1.4) * scale,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
              ),
              itemCount: others.length,
              itemBuilder: (_, i) => pickable(
                others[i],
                smallGenre(
                  others[i],
                  placeTone(
                    others[i],
                    'genres',
                    big.length + i + i ~/ 8 * 3,
                  ),
                ),
                radius: 26,
              ),
            ),
          ],
        );
      },
    );
  }

  /// The biggest takes four squares, the next ones two; the cards always
  /// close the rectangle.
  static List<GridPlace> genrePlaces(int columns, int count) {
    GridPlace at(int x, int y, int w, [int h = 1]) => (x: x, y: y, w: w, h: h);
    if (columns == 2) {
      return [
        at(0, 0, 2),
        at(0, 1, 2),
        at(0, 2, 2),
        at(0, 3, count == 4 ? 2 : 1),
        at(1, 3, 1),
        at(0, 4, count == 6 ? 2 : 1),
        at(1, 4, 1),
      ].take(count).toList();
    }
    final wide = columns == 6;
    if (count < 3) {
      return [
        for (var i = 0; i < count; i++) at(i * columns ~/ 2, 0, columns ~/ 2),
      ];
    }
    // The free part beside the big card, then under it when there are only
    // four columns.
    final rest = wide
        ? switch (count) {
            3 => [at(2, 0, 4), at(2, 1, 4)],
            4 => [at(2, 0, 2), at(4, 0, 2), at(2, 1, 4)],
            5 => [at(2, 0, 2), at(4, 0, 2), at(2, 1, 2), at(4, 1, 2)],
            6 => [
              at(2, 0, 2),
              at(4, 0, 2),
              at(2, 1, 2),
              at(4, 1, 1),
              at(5, 1, 1),
            ],
            _ => [
              at(2, 0, 2),
              at(4, 1, 2),
              at(4, 0, 1),
              at(5, 0, 1),
              at(2, 1, 1),
              at(3, 1, 1),
            ],
          }
        : [
            at(2, 0, 2),
            at(2, 1, 2),
            ...switch (count) {
              3 => const <GridPlace>[],
              4 => [at(0, 2, 4)],
              5 => [at(0, 2, 2), at(2, 2, 2)],
              6 => [at(0, 2, 2), at(2, 2, 1), at(3, 2, 1)],
              _ => [for (var i = 0; i < 4; i++) at(i, 2, 1)],
            },
          ];
    return [at(0, 0, 2, 2), ...rest];
  }

  Widget genreCard(CatalogGroup g, Tone tone, GridPlace place) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth, height = box.maxHeight;
      final huge = place.h > 1, wide = place.w > 1;
      final covers = coverSamples(g.tracks, wide ? 3 : 1);
      final fan = huge ? width * 1.04 : math.min(width * .56, height * 1.1);
      return VividCard(
        key: ValueKey('collection.${g.id}'),
        tone: tone,
        radius: huge ? 40 : wide ? 36 : 32,
        onTap: () => tapGroup(g, 'genres'),
        art: [
          if (wide)
            Positioned(
              right: huge ? (width - fan) / 2 : -8,
              bottom: huge ? 0 : 6,
              child: CoverFan(covers, fan),
            )
          else if (covers.isNotEmpty)
            Positioned(
              left: 20,
              bottom: 18,
              child: Transform.rotate(
                angle: -6 * math.pi / 180,
                child: ToneCover(covers.first, math.min(104, width * .5)),
              ),
            ),
        ],
        action: Positioned(
          left: wide && !huge ? 28 : null,
          right: wide && !huge ? null : huge ? 28 : 16,
          bottom: huge ? 28 : wide ? 24 : 16,
          child: PlayDot(
            tooltip: 'Reproduzir',
            size: huge ? 66 : wide ? 52 : 44,
            onPressed: () => batch('play', g.tracks),
          ),
        ),
        children: [
          Positioned(
            left: huge ? 34 : wide ? 28 : 20,
            right: 20,
            top: huge ? 32 : wide ? 26 : 20,
            child: CardHeading(
              g.name,
              tone: tone,
              size: huge ? 48 : wide ? 36 : 25,
              maxLines: huge ? 2 : 1,
              detailSize: huge ? 16 : 14,
              detail: songCount(g),
            ),
          ),
        ],
      );
    },
  );

  String songCount(CatalogGroup g) =>
      '${thousands(context, g.tracks.length)} ${ui(context, g.tracks.length == 1 ? 'faixa' : 'faixas')}';

  Widget smallGenre(CatalogGroup g, Tone tone) {
    final covers = coverSamples(g.tracks, 1);
    return VividCard(
      key: ValueKey('collection.${g.id}'),
      tone: tone,
      radius: 26,
      onTap: () => tapGroup(g, 'genres'),
      art: [
        if (covers.isNotEmpty)
          Positioned(
            right: -12,
            bottom: -14,
            child: Transform.rotate(
              angle: 10 * math.pi / 180,
              child: ToneCover(covers.first, 86),
            ),
          ),
      ],
      children: [
        Positioned(
          left: 18,
          right: 14,
          top: 18,
          child: CardHeading(
            g.name,
            tone: tone,
            size: 22,
            maxLines: 1,
            detailSize: 13,
            detail: songCount(g),
          ),
        ),
      ],
    );
  }

  // Years ------------------------------------------------------------------

  Widget yearPage(List<CatalogGroup> values, String type) {
    final most = values.fold(0, (most, g) => math.max(most, g.tracks.length));
    if (type == 'decades' || activeSort != 'title') {
      return LayoutBuilder(
        builder: (context, box) => groupScroll(const [], [
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent:
                  (type == 'decades' ? 260 : 190) *
                  (cardSizes.gridWidth / 196).clamp(.7, 1.7),
              mainAxisExtent:
                  (type == 'decades' ? 190 : 136) * letterGrowth(context),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
            ),
            itemCount: values.length,
            itemBuilder: (_, i) => type == 'decades'
                ? pickable(values[i], eraCard(values[i]), radius: 28)
                : pickable(
                    values[i],
                    yearTile(values[i], most),
                    radius: 26,
                  ),
          ),
        ]),
      );
    }
    final decades = <int?, List<CatalogGroup>>{};
    for (final g in values) {
      final year = int.tryParse(g.id);
      decades
          .putIfAbsent(year == null ? null : year ~/ 10 * 10, () => [])
          .add(g);
    }
    final order = decades.keys.toList();
    return LayoutBuilder(
      builder: (context, box) => groupScroll(const [], [
        SliverList.separated(
          itemCount: order.length,
          separatorBuilder: (_, _) => const SizedBox(height: 20),
          itemBuilder: (_, i) =>
              decadeShelf(order[i], decades[order[i]]!, most, box.maxWidth),
        ),
      ]),
    );
  }

  Widget decadeShelf(
    int? decade,
    List<CatalogGroup> years,
    int most,
    double width,
  ) {
    final growth = letterGrowth(context);
    if (decade == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: math.min(width, 434),
          height: 110 * growth,
          child: pickable(years.first, yearTile(years.first, most), radius: 26),
        ),
      );
    }
    final beside = width >= 900;
    final columns = beside ? 5 : math.max(2, (width / 150).floor()).clamp(2, 5);
    final rows = (years.length / columns).ceil();
    final row = 136.0 * growth;
    const gap = 16.0;
    final tiles = SizedBox(
      height: rows * row + (rows - 1) * gap,
      child: VividGrid(
        columns: columns,
        row: 136,
        gap: gap,
        places: flowPlaces(columns, List.filled(years.length, 1)),
        children: [
          for (final g in years) pickable(g, yearTile(g, most), radius: 26),
        ],
      ),
    );
    final height = beside ? math.max(row * rows + gap * (rows - 1), 190.0) : 200.0;
    final tracks = [for (final g in years) ...g.tracks];
    final card = SizedBox(
      height: height,
      child: decadeCard(decade, tracks, height),
    );
    if (!beside) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card, const SizedBox(height: gap), tiles],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: width * .323, child: card),
        const SizedBox(width: 20),
        Expanded(child: tiles),
      ],
    );
  }

  Widget decadeCard(int decade, List<Track> tracks, double height) {
    final tone = decadeTone(decade);
    final covers = coverSamples(tracks, 1);
    final tall = height > 240;
    return VividCard(
      key: ValueKey('decade.$decade'),
      tone: tone,
      onTap: () => openGroup(
        CatalogGroup('$decade', '$decade–${decade + 9}', tracks),
        type: 'decades',
      ),
      art: [
        Positioned(
          left: 18,
          bottom: -height * (tall ? .1 : .07),
          child: GhostText(
            shortYear(decade),
            height * (tall ? .8 : .58),
            tone.ghost,
          ),
        ),
        if (covers.isNotEmpty && tall)
          Positioned(
            right: 28,
            top: 32,
            child: Transform.rotate(
              angle: 7 * math.pi / 180,
              child: ToneCover(covers.first, 104),
            ),
          ),
      ],
      action: Positioned(
        right: 26,
        bottom: 26,
        child: PlayDot(
          tooltip: 'Reproduzir',
          size: tall ? 60 : 50,
          onPressed: () => batch('play', tracks),
        ),
      ),
      children: [
        Positioned(
          left: 32,
          right: tall ? 144 : 24,
          top: 28,
          child: CardHeading(
            decadeName(context, decade),
            tone: tone,
            size: 38,
            maxLines: 1,
            detailSize: 16,
            detail: uiCount(
              context,
              thousands(context, tracks.length),
              'faixa',
              'faixas',
            ),
          ),
        ),
      ],
    );
  }

  Widget yearTile(CatalogGroup g, int most) {
    final theme = Theme.of(context);
    final year = int.tryParse(g.id);
    final tone = year == null ? nightTone(context) : decadeTone(year);
    return Material(
      key: ValueKey('collection.${g.id}'),
      color: theme.cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: () => tapGroup(g, 'years'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedTitle(
                      ui(context, g.name),
                      maxLines: 1,
                      minSize: 14,
                      style: displayStyle(
                        year == null ? 22 : 29,
                        color: theme.colorScheme.onSurface,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      songCount(g),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ExcludeSemantics(
              child: FractionallySizedBox(
                widthFactor: most == 0
                    ? .04
                    : (g.tracks.length / most).clamp(.04, 1.0),
                child: Container(height: 8, color: tone.paper),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A decade as a small card with its number behind.
  Widget eraCard(CatalogGroup g) {
    final decade = int.tryParse(g.id.split('|').last);
    final tone = decade == null ? nightTone(context) : decadeTone(decade);
    return VividCard(
      key: ValueKey('collection.${g.id}'),
      tone: tone,
      radius: 28,
      onTap: () => tapGroup(g, 'decades'),
      art: [
        if (decade != null)
          Positioned(
            left: 10,
            bottom: -10,
            child: GhostText(shortYear(decade), 104, tone.ghost),
          ),
      ],
      children: [
        Positioned(
          left: 20,
          right: 14,
          top: 18,
          child: CardHeading(
            decade == null ? ui(context, g.name) : decadeName(context, decade),
            tone: tone,
            size: 23,
            maxLines: 1,
            detailSize: 13,
            detail: songCount(g),
          ),
        ),
      ],
    );
  }

  // Cards over the lists ---------------------------------------------------

  /// Up to four equal cards in one line.
  Widget topRow(double width, List<Widget> cards, {double height = 240}) {
    final columns = ((width + 20) / (250 + 20)).floor().clamp(1, 4);
    final shown = cards.take(math.max(2, columns)).toList();
    return EvenGrid(
      least: 250,
      most: math.min(4, shown.length),
      row: height,
      children: shown,
    );
  }

  /// Groups for the cards over a list. Kept between visits: finding them reads
  /// the whole library, and each list has its own.
  List<(CatalogGroup, int)> topOf(
    String list,
    String key,
    List<(CatalogGroup, int)> Function() find,
  ) {
    final saved = memory.tops[list];
    if (saved != null && saved.$1 == key) return saved.$2;
    final found = find();
    memory.tops[list] = (key, found);
    return found;
  }

  /// A short card with the picture at its edge, as the quick picks in Home:
  /// the list below starts higher.
  Widget lowCard({
    required Key key,
    required Tone tone,
    required Widget picture,
    required String title,
    required String detail,
    required VoidCallback onTap,
    required VoidCallback onPlay,
    bool round = false,
  }) => MediaCardSizeScope(
    value: 'Large',
    onChanged: (_) {},
    child: CompactMediaCard(
      key: key,
      artwork: picture,
      round: round,
      title: title,
      subtitle: detail,
      actions: const SizedBox.shrink(),
      titleLines: 2,
      tone: tone,
      onTap: onTap,
      onPlay: onPlay,
    ),
  );

  double get lowCardHeight => 104 * letterGrowth(context);

  /// What the person has been listening to, over the list of artists.
  List<Widget> artistTop(List<CatalogGroup> values, String type, double width) {
    if (!wholeList || values.length < 8) return const [];
    final top = topOf(
      type,
      '${memory.statsVersion}|${widget.revision}|$groupsSignature|${stats.length}',
      () {
        // Asked once: it checks the whole index each time.
        final index = this.index;
        final since = DateTime.now().subtract(const Duration(days: 30));
        final count = <String, int>{};
        // Most songs were played before that: their dates are compared as
        // text, and only the near ones are read as dates.
        final day = since
            .subtract(const Duration(days: 2))
            .toUtc()
            .toIso8601String()
            .substring(0, 10);
        for (final MapEntry(key: id, value: row) in stats.entries) {
          final played = row['last_played'] as String? ?? '';
          if (played.compareTo(day) < 0) continue;
          final t = index.byId[id];
          if (t == null) continue;
          final last = index.lastPlayed(t);
          if (last == null || last.isBefore(since)) continue;
          for (final name
              in type == 'albumArtists' ? t.albumArtistNames : t.artistNames) {
            final id = index.artistIdentity(name);
            count[id] = (count[id] ?? 0) + index.plays(t);
          }
        }
        return ([
          for (final g in values)
            if ((count[g.id] ?? 0) > 0) (g, count[g.id]!),
        ]..sort((a, b) => b.$2.compareTo(a.$2))).take(4).toList();
      },
    );
    if (top.length < 2) return const [];
    return [
      SectionTitle(
        uiFormat(context, 'Você tem ouvido', 'You have been listening to'),
        top: 0,
        trailing: widget.onStats == null
            ? null
            : TextButton(
                onPressed: widget.onStats,
                child: UiText(
                  uiFormat(context, 'Ver estatísticas', 'See statistics'),
                ),
              ),
      ),
      topRow(width, height: lowCardHeight, [
        for (final (i, (g, count)) in top.indexed)
          lowCard(
            key: ValueKey('listened.${g.id}'),
            round: true,
            tone: placeTone(g, type, i),
            picture: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipOval(child: groupImage(g, type)),
                ),
              ),
            ),
            title: g.name,
            detail: uiCount(
              context,
              thousands(context, count),
              'reprodução',
              'reproduções',
            ),
            onTap: () => tapGroup(g, type),
            onPlay: () => batch('play', g.tracks),
          ),
      ]),
      SectionTitle(ui(context, 'Todos')),
    ];
  }

  /// The last albums to arrive, over the list of albums.
  List<Widget> albumTop(List<CatalogGroup> values, double width) {
    if (!wholeList || values.length < 8) return const [];
    final top = topOf(
      'albums',
      '${widget.revision}|$groupsSignature',
      () {
        final added = <(CatalogGroup, int)>[];
        for (final g in values) {
          var latest = 0;
          for (final t in g.tracks) {
            latest = math.max(latest, t.addedAt?.millisecondsSinceEpoch ?? 0);
          }
          if (latest > 0) added.add((g, latest));
        }
        added.sort((a, b) => b.$2.compareTo(a.$2));
        return added.take(4).toList();
      },
    );
    if (top.length < 2) return const [];
    return [
      SectionTitle(
        uiFormat(context, 'Chegaram agora', 'Just arrived'),
        top: 0,
        trailing: TextButton(
          onPressed: () => batch('play', [
            for (final (g, _) in top) ...ordered(g.tracks),
          ]),
          child: UiText(uiFormat(context, 'Tocar tudo', 'Play all')),
        ),
      ),
      topRow(width, height: lowCardHeight, [
        for (final (i, (g, at)) in top.indexed)
          lowCard(
            key: ValueKey('arrived.${g.id}'),
            tone: placeTone(g, 'albums', const [0, 3, 2, 7][i]),
            picture: TrackCover(
              track:
                  g.tracks.where((t) => t.hasArtwork).firstOrNull ??
                  g.tracks.first,
              indicators: false,
              rounded: false,
            ),
            title: g.name,
            detail: sinceDay(DateTime.fromMillisecondsSinceEpoch(at)),
            onTap: () => tapGroup(g, 'albums'),
            onPlay: () => batch('play', ordered(g.tracks)),
          ),
      ]),
      SectionTitle(ui(context, 'Todos')),
    ];
  }

  String sinceDay(DateTime at) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day)
        .difference(DateTime(at.year, at.month, at.day))
        .inDays;
    if (days <= 0) return uiFormat(context, 'Hoje', 'Today');
    if (days == 1) return uiFormat(context, 'Ontem', 'Yesterday');
    if (days < 60) return uiFormat(context, 'Há $days dias', '$days days ago');
    return uiFormat(
      context,
      'Há ${days ~/ 30} meses',
      '${days ~/ 30} months ago',
    );
  }

  /// Four ways to start listening, over the list of songs.
  List<Widget> songsTop(double width) {
    if (!wholeList || category != 'songs' || widget.tracks.length < 12) {
      return const [];
    }
    final facts = libraryFacts();
    Widget card(
      Tone tone,
      String title,
      String detail,
      IconData icon,
      String id,
      VoidCallback onTap,
    ) => VividCard(
      key: ValueKey('songs.$id'),
      tone: tone,
      radius: 24,
      onTap: onTap,
      action: Positioned(
        right: 14,
        top: 0,
        bottom: 0,
        child: Center(
          child: PlayDot(
            tooltip: title,
            icon: icon,
            size: 46,
            onPressed: onTap,
          ),
        ),
      ),
      children: [
        Positioned(
          left: 24,
          right: 72,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(21, color: tone.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: tone.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    String songs(int n) =>
        '${thousands(context, n)} ${ui(context, n == 1 ? 'música' : 'músicas')}';
    return [
      topRow(width, height: 72 * letterGrowth(context), [
        card(
          accentTone(context),
          uiFormat(context, 'Tocar tudo', 'Play all'),
          songs(widget.tracks.length),
          Icons.play_arrow,
          'all',
          playAllSongs,
        ),
        card(
          violetTone,
          ui(context, 'Aleatório'),
          uiFormat(context, 'Surpresa da coleção', 'A surprise from it'),
          Icons.shuffle,
          'shuffle',
          () => batch('shuffle', widget.tracks),
        ),
        if (facts.unheard.isNotEmpty)
          card(
            amberTone,
            ui(context, 'Nunca tocadas'),
            songs(facts.unheard.length),
            Icons.play_arrow,
            'unheard',
            () => batch('shuffle', facts.unheard),
          ),
        if (facts.recent.isNotEmpty)
          card(
            tealTone,
            uiFormat(context, 'Chegaram agora', 'Just arrived'),
            uiFormat(
              context,
              '${thousands(context, facts.recent.length)} neste mês',
              '${thousands(context, facts.recent.length)} this month',
            ),
            Icons.play_arrow,
            'recent',
            () => batch('play', facts.recent),
          ),
      ]),
      const SizedBox(height: 24),
    ];
  }

  /// In the order of the list.
  Future<void> playAllSongs() async {
    final values = await widget.store.catalogResult(sqlQuery);
    if (mounted && values.isNotEmpty) await widget.onPlay(values, 0);
  }

  // Lists of songs ---------------------------------------------------------

  bool get choosing => showSelection || selectedIds.isNotEmpty;

  Widget songCheck(Track t, List<Track> values, {bool paged = false}) =>
      Checkbox(
        value: selectedIds.contains(t.id),
        onChanged: (_) => paged
            ? selectPaged(t, checkbox: true)
            : select(t, values, checkbox: true),
      );

  /// Shown only while songs are being chosen.
  Widget selectionLine(List<Track> values, {bool paged = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          uiFormat(
            context,
            '${paged ? pageTotal : values.length} músicas · ${selectedIds.length} selecionadas',
            '${paged ? pageTotal : values.length} tracks · ${selectedIds.length} selected',
          ),
        ),
        OutlinedButton(
          onPressed: paged
              ? selectAllPaged
              : () => change(
                  () => selectedIds = values.map((t) => t.id).toSet(),
                ),
          child: const UiText('Selecionar todas'),
        ),
      ],
    ),
  );

  Widget songLine(
    Track t,
    List<Track> values,
    SongColumns fields, {
    bool paged = false,
    bool last = false,
    String? number,
    bool cover = true,
    String? detail,
    int most = 0,
  }) => dragTrack(
    t,
    paged ? widget.tracks : values,
    SongLine(
      key: ValueKey('song.${t.id}'),
      track: t,
      columns: fields,
      number: number,
      cover: cover,
      detail: detail,
      plays: fields.plays ? plays(t) : 0,
      most: most,
      favorite: index.isFavorite(t),
      selected: selectedIds.contains(t.id),
      playing: widget.resumeTrack?.id == t.id && widget.resumePlaying,
      dense: dense,
      last: last,
      lead: choosing ? songCheck(t, values, paged: paged) : null,
      onArtist: choosing ? null : () => openArtist(t.mainArtists.first),
      onAlbum: choosing || t.album.isEmpty
          ? null
          : () => openTrackCollection(t, true),
      actions: widget.trackActions(t),
      onTap: () => paged ? selectPaged(t) : select(t, values),
    ),
  );

  Widget trackList(List<Track> values, {bool paged = false}) {
    if (values.isEmpty) return empty();
    final line = choosing ? selectionLine(values, paged: paged) : null;
    if (view == 'detailed') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?line,
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(paged ? '$pageSignature:$pageOffset' : 'collection'),
              child: PaperPanel(
                radius: 32,
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: trackDetails(values, paged: paged),
              ),
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final fields = SongColumns(box.maxWidth);
        return CustomScrollView(
          key: ValueKey(paged ? '$pageSignature:$pageOffset' : 'collection'),
          controller: rootScroll,
          slivers: [
            for (final part in songsTop(box.maxWidth))
              SliverToBoxAdapter(child: part),
            if (line != null) SliverToBoxAdapter(child: line),
            if (view == 'compact_card')
              SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: cardSizes.compactWidth,
                  mainAxisExtent: cardHeight,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: values.length,
                itemBuilder: (_, i) => compactTrack(values, i, paged: paged),
              )
            else
              PanelSliver(
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (fields.wide)
                      SliverToBoxAdapter(child: SongHeader(fields)),
                    SliverList.builder(
                      itemCount: values.length,
                      itemBuilder: (_, i) => songLine(
                        values[i],
                        values,
                        fields,
                        paged: paged,
                        last: i == values.length - 1,
                      ),
                    ),
                  ],
                ),
              ),
            dockSpace(),
          ],
        );
      },
    );
  }

  // The page of a group ----------------------------------------------------

  CollectionOverview overviewOf(CatalogGroup group, List<Track> values) {
    final key =
        '$category|${group.id}|${identityHashCode(group)}|${values.length}|${values.firstOrNull?.id}|${memory.statsVersion}|${stats.length}|${widget.revision}';
    final saved = overview;
    if (saved != null && saved.key == key) return saved;
    final result = CollectionOverview(key);
    for (final t in values) {
      if (plays(t) > 0) result.heard++;
      result.time += t.duration;
    }
    result.top = [
      for (final t in values)
        if (plays(t) > 0) t,
    ]..sort((a, b) => plays(b).compareTo(plays(a)));
    if (result.top.length > 6) result.top = result.top.sublist(0, 6);
    if (category != 'albums') result.albums = index.groups('albums', values);
    if (CatalogBrowserState.roundCovers(category)) {
      result.albums = [
        for (final g in result.albums)
          if (creditedTo(g, group.name)) g,
      ];
    }
    if ({'genres', 'years', 'decades'}.contains(category)) {
      result.artists = index.groups('albumArtists', values)
        ..sort((a, b) => b.tracks.length.compareTo(a.tracks.length));
      if (category == 'genres') {
        result.eras = index.sortGroups(
          [
            for (final g in index.groups('decades', values))
              if (int.tryParse(g.id) case final decade?)
                CatalogGroup('${group.id}|$decade', g.name, g.tracks),
          ],
          'title',
          false,
          category: 'decades',
        );
      } else if (int.tryParse(group.id) case final year?) {
        final decade = year ~/ 10 * 10;
        result.eras = index.sortGroups(
          index.groups('years', [
            for (final t in catalogItems)
              if (t.year != null && t.year! ~/ 10 * 10 == decade) t,
          ]),
          'title',
          false,
          category: 'years',
        );
      }
    }
    return overview = result;
  }

  void leaveGroup() => change(() {
    if (groupHistory.isNotEmpty) {
      final previous = groupHistory.removeLast();
      // The order and the filters are those of each list.
      if (previous.$1 != category) chooseCategory(previous.$1);
      category = previous.$1;
      selectedGroup = previous.$2;
      artistTab = previous.$3;
    } else {
      selectedGroup = null;
    }
    // Back in what was asked for in another page, it still goes there.
    if (selectedGroup == null) arrived = false;
    showSelection = false;
    clearSelection();
  });

  /// The step back inside this page; an album opened from another page is
  /// only left for its list when [force]d.
  bool goBack({required bool force}) {
    if (selectedGroup == null) return false;
    if (!force && arrived && groupHistory.isEmpty) return false;
    leaveGroup();
    return true;
  }

  /// What is open, for the page history.
  CatalogPlace get place => (
    category: category,
    group: selectedGroup,
    tab: artistTab,
    history: List.of(groupHistory),
    arrived: arrived,
  );

  void openPlace(CatalogPlace place) => change(() {
    if (place.category != category) chooseCategory(place.category);
    selectedGroup = place.group;
    artistTab = place.tab;
    groupHistory
      ..clear()
      ..addAll(place.history);
    arrived = place.arrived;
  });

  /// Where the arrow goes back to.
  String backLabel() {
    final previous = groupHistory.lastOrNull;
    if (previous?.$2 != null) return groupTitle(previous!.$2!, previous.$1);
    if (widget.home) return ui(context, 'Início');
    if (favoritesPage) return ui(context, 'Favoritos');
    final type = previous?.$1 ?? category;
    return ui(
      context,
      type == 'albumArtists'
          ? 'Artistas'
          : catalogCategories[type] ?? 'Biblioteca',
    );
  }

  String groupTitle(CatalogGroup g, String type) {
    if (type == 'decades') {
      final parts = g.id.split('|');
      final decade = int.tryParse(parts.last);
      if (decade != null) {
        return [
          if (parts.length > 1) parts.first,
          decadeName(context, decade),
        ].join(' · ');
      }
    }
    return ui(context, g.name);
  }

  Widget groupArt(CatalogGroup g, Tone tone, Size room) {
    final tracks = g.tracks;
    if (CatalogBrowserState.roundCovers(category)) {
      final size = math.min(room.height * 1.42, room.width * 1.25);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (room.width - size) / 2,
            top: (room.height - size) / 2,
            width: size,
            height: size,
            child: RingPicture(
              size: size,
              tone: tone,
              share: .5,
              child: groupImage(g, category),
            ),
          ),
        ],
      );
    }
    if (category == 'albums') {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: NowPlayingArtwork(
            style: 'vinyl',
            track: tracks.where((t) => t.hasArtwork).firstOrNull ?? tracks.first,
            open: true,
            reduceMotion: true,
            toward: Alignment.centerRight,
          ),
        ),
      );
    }
    final year = {'years', 'decades'}.contains(category)
        ? int.tryParse(g.id.split('|').last)
        : null;
    if (year != null) {
      final covers = coverSamples(tracks, 1);
      final side = math.min(208.0, room.height * .52);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -8,
            bottom: -room.height * .1,
            child: GhostText(shortYear(year), room.height * .94, tone.ghost),
          ),
          if (covers.isNotEmpty)
            Positioned(
              left: (room.width - side) / 2,
              top: (room.height - side) / 2,
              child: Transform.rotate(
                angle: -7 * math.pi / 180,
                child: ToneCover(covers.first, side),
              ),
            ),
        ],
      );
    }
    final size = math.min(room.width * .92, room.height * 1.15);
    return Center(child: CoverFan(coverSamples(tracks, 3), size));
  }

  Widget detail(List<Track> visible) {
    final original = selectedGroup!;
    final ids = original.tracks.map((t) => t.id).toSet();
    final values = visible.where((t) => ids.contains(t.id)).toList();
    final artist = CatalogBrowserState.roundCovers(category);
    final album = category == 'albums';
    final era = {'genres', 'years', 'decades'}.contains(category);
    final data = overviewOf(original, values);
    final tone = toneOfGroup(original, category);
    final minutes = data.time.inMinutes;
    final time = minutesOf(context, data.time);
    String count(int n, String one, String many) =>
        '${thousands(context, n)} ${ui(context, n == 1 ? one : many)}';
    final names = values.isEmpty
        ? original.tracks.first.albumArtistNames
        : values.first.albumArtistNames;
    final about = <Widget>[
      if (album)
        ...albumAbout(original, names, time, tone)
      else
        Text(
          [
            if (artist) count(data.albums.length, 'álbum', 'álbuns'),
            count(values.length, 'faixa', 'faixas'),
            if (era) count(data.artists.length, 'artista', 'artistas'),
            if (era) count(data.albums.length, 'álbum', 'álbuns'),
            if (!era && minutes > 0) time,
          ].join(' · '),
        ),
    ];
    final hero = PageHero(
      tone: tone,
      kind: switch (category) {
        'albums' => ui(context, 'Álbum'),
        'genres' => ui(context, 'Gênero'),
        'years' => ui(context, 'Ano'),
        'decades' => ui(context, 'Década'),
        'folders' => ui(context, 'Pasta'),
        _ => ui(context, 'Artista'),
      },
      title: groupTitle(original, category),
      titleSize: era ? 104 : album ? 72 : 88,
      about: about,
      actions: heroActions(original, values, artist: artist, album: album),
      art: (context, room) => groupArt(original, tone, room),
      artShare: album ? .5 : .46,
      aside: stats.isEmpty
          ? null
          : HeardCard(heard: data.heard, total: values.length),
    );
    final head = <Widget>[
      Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: ui(context, 'Voltar'),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: leaveGroup,
            icon: const MtIcon(Icons.arrow_back, size: 18),
            label: Text(
              backLabel(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      ItemActionRegion(child: hero),
      if (artist)
        ArtistBiography(
          key: ValueKey('bio:${original.name}'),
          artist: original.name,
          offline: widget.settings.visualBool('offline_only', fallback: false),
          enabled: widget.settings.visualBool('artist_biographies'),
        ),
      if (era && category != 'genres' && data.eras.length > 1)
        yearPills(original, data.eras, tone),
    ];
    return LayoutBuilder(
      builder: (context, box) => CustomScrollView(
        key: ValueKey('detail:$category:${original.id}'),
        slivers: [
          // The pages of the library scroll under the top bar.
          SliverToBoxAdapter(
            child: SizedBox(height: TopInset.of(context) + 12),
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: head,
            ),
          ),
          ...(era
              ? eraContent(original, values, data, box.maxWidth)
              : artist
              ? artistContent(original, values, box.maxWidth)
              : songContent(
                  values,
                  box.maxWidth,
                  title: ui(context, 'Faixas'),
                )),
          if (album) ...moreAlbums(original, names, box.maxWidth),
          if ((artist || album) &&
              widget.downloads.remote is ProviderConnections)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: LastFmInsights(
                  key: ValueKey('insights:${original.id}:$category'),
                  providers: widget.downloads.remote as ProviderConnections,
                  artist: artist
                      ? original.name
                      : names.firstOrNull ?? values.firstOrNull?.artist ?? '',
                  album: album ? original.name : null,
                  catalog: artist ? catalogItems : values,
                  book: artist && widget.tracks.length > 1000
                      ? artistBook
                      : null,
                  onArtist: openArtist,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
          dockSpace(),
        ],
      ),
    );
  }

  List<Widget> heroActions(
    CatalogGroup original,
    List<Track> values, {
    required bool artist,
    required bool album,
  }) {
    final collection = collectionKey(original, category);
    final loved =
        collection != null && favoriteCollection(collection, values);
    return [
      FilledButton.icon(
        onPressed: values.isEmpty
            ? null
            : () => batch('play', album ? ordered(values) : values),
        icon: const MtIcon(Icons.play_arrow, size: 20),
        label: const UiText('Reproduzir'),
      ),
      if (album)
        IconButton(
          tooltip: ui(context, 'Aleatório'),
          onPressed: values.isEmpty ? null : () => batch('shuffle', values),
          icon: const MtIcon(Icons.shuffle, size: 20),
        )
      else
        OutlinedButton.icon(
          onPressed: values.isEmpty ? null : () => batch('shuffle', values),
          icon: const MtIcon(Icons.shuffle, size: 20),
          label: const UiText('Aleatório'),
        ),
      if (!artist && !album)
        IconButton(
          tooltip: ui(context, 'Iniciar mix a partir deste item'),
          onPressed: values.isEmpty ? null : () => batch('mix', values),
          icon: const MtIcon(Icons.graphic_eq, size: 20),
        ),
      if (collection != null)
        IconButton(
          isSelected: loved,
          tooltip: ui(
            context,
            loved ? 'Remover favorito da coleção' : 'Favoritar coleção',
          ),
          icon: MtIcon(
            loved ? Icons.favorite : Icons.favorite_border,
            size: 20,
          ),
          onPressed: () => widget.settings.favoriteCollection(
            collection,
            aliases: collectionAliases(collection, values),
          ),
        ),
      IconButton(
        key: const ValueKey('collection.download'),
        tooltip: ui(context, 'Disponibilizar offline'),
        onPressed: values.isEmpty ? null : () => batch('offline', values),
        icon: const MtIcon(Icons.download, size: 20),
      ),
      PopupMenuButton<String>(
        tooltip: ui(context, 'Ações da coleção'),
        onSelected: (action) async {
          if (album &&
              {
                'album_metadata',
                'album_cover',
                'album_cover_reset',
              }.contains(action)) {
            final keys = original.tracks
                .map(albumKey)
                .toSet();
            final albumTracks =
                widget.tracks
                    .where((t) => keys.contains(albumKey(t)))
                    .toList()
                  ..sort(compareAlbumTracks);
            var changed = false;
            if (action == 'album_metadata') {
              changed = await editAlbumMetadata(
                context,
                widget.store,
                albumTracks,
              );
            } else if (action == 'album_cover') {
              changed = await chooseAlbumCover(
                context,
                widget.store,
                albumTracks,
              );
            } else {
              await widget.store.setCatalogAlbumCover(
                albumTracks.map((t) => t.id).toList(),
                null,
              );
              changed = true;
            }
            if (changed && mounted) {
              await widget.onAction('refresh', albumTracks);
            }
          } else if (action == 'image') {
            if (await customizeArtistImage(
                  context,
                  original.name,
                ) &&
                mounted) {
              change(() {});
            }
          } else if (action == 'merge') {
            if (await mergeCatalogCollection(
                  context,
                  widget.store,
                  values,
                  album: album,
                  albumArtistRole: category == 'albumArtists',
                  originName: original.name,
                ) &&
                mounted) {
              await widget.onAction('refresh', []);
              await refresh();
            }
          } else if (action == 'mix_exclusion') {
            await MixExclusions.shared?.onToggle?.call([
              artist
                  ? MixException.artist(original.name)
                  : MixException.album(values.first),
            ]);
          } else if (action == 'artist_mix' ||
              action == 'artist_radio') {
            await widget.onArtistSelection?.call(
              original.name,
              action == 'artist_radio',
              filtered(),
              'preview',
            );
          } else {
            await batch(action, values);
          }
        },
        itemBuilder: (_) => [
          if (artist && widget.onArtistSelection != null) ...[
            const PopupMenuItem(
              value: 'artist_mix',
              child: UiText('Artist mix'),
            ),
            const PopupMenuItem(
              value: 'artist_radio',
              child: UiText('Artist radio'),
            ),
          ],
          if (!artist)
            const PopupMenuItem(
              value: 'mix',
              child: UiText(
                'Iniciar mix a partir deste item',
              ),
            ),
          if (!artist)
            const PopupMenuItem(
              value: 'radio',
              child: UiText(
                'Iniciar rádio a partir deste item',
              ),
            ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'queue',
            child: UiText('Adicionar à fila'),
          ),
          const PopupMenuItem(
            value: 'playlist',
            child: UiText('Adicionar à playlist'),
          ),
          const PopupMenuItem(
            value: 'offline',
            child: UiText('Disponibilizar offline'),
          ),
          const PopupMenuDivider(),
          if (album) ...[
            const PopupMenuItem(
              value: 'album_cover',
              child: UiText('Escolher capa do álbum'),
            ),
            const PopupMenuItem(
              value: 'album_cover_reset',
              child: UiText('Restaurar capa da fonte'),
            ),
            const PopupMenuItem(
              value: 'album_metadata',
              child: UiText('Revisar metadados do álbum'),
            ),
          ],
          if (artist)
            const PopupMenuItem(
              value: 'image',
              child: UiText('Personalizar imagem do artista'),
            ),
          if (artist || album)
            const PopupMenuItem(
              value: 'merge',
              child: UiText('Mesclar'),
            ),
          if (MixExclusions.shared != null && values.isNotEmpty && (artist || album))
            mixExclusionItem([
              artist
                  ? MixException.artist(original.name)
                  : MixException.album(values.first),
            ]),
          PopupMenuItem(
            value: values.every((t) => t.libraryHidden)
                ? 'unhide'
                : 'hide',
            child: UiText(
              values.every((t) => t.libraryHidden)
                  ? 'Reexibir na biblioteca'
                  : 'Ocultar da biblioteca',
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> albumAbout(
    CatalogGroup original,
    List<String> artists,
    String time,
    Tone tone,
  ) {
    final year = albumReleaseYear(original);
    final genres = original.tracks
        .expand((t) => t.genreNames)
        .where((v) => v.trim().isNotEmpty)
        .toSet()
        .toList();
    final formats = original.tracks
        .map(trackFormat)
        .where((v) => v.isNotEmpty)
        .toSet();
    return [
      Wrap(
        spacing: 12,
        children: [
          for (final name in artists)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => openArtist(name),
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: tone.ink,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        children: [
          if (year != null) ...[
            Text('$year', key: const ValueKey('album.releaseYear')),
            const Text('·'),
          ],
          if (genres.isNotEmpty) ...[
            Text(
              genres.take(3).join(' · '),
              key: const ValueKey('album.genres'),
            ),
            const Text('·'),
          ],
          Text(
            [
              uiCount(context, original.tracks.length, 'faixa', 'faixas'),
              time,
              if (formats.length == 1) formats.first.toUpperCase(),
            ].join(' · '),
          ),
        ],
      ),
    ];
  }

  Widget yearPills(CatalogGroup current, List<CatalogGroup> years, Tone tone) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: LayoutBuilder(
        builder: (context, box) {
          final columns = math.max(
            3,
            math.min(10, (box.maxWidth / 104).floor()),
          );
          const gap = 10.0;
          final width =
              ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final g in years)
                SizedBox(
                  width: width,
                  height: 56 * letterGrowth(context),
                  child: Material(
                    key: ValueKey('year.${g.id}'),
                    color: g.id == current.id
                        ? tone.paper
                        : Theme.of(context).cardColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: g.id == current.id
                          ? BorderSide.none
                          : BorderSide(color: scheme.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: g.id == current.id
                          ? null
                          : () => change(() {
                              category = 'years';
                              selectedGroup = g;
                              artistTab = 'overview';
                              clearSelection();
                            }),
                      child: Center(
                        child: Text(
                          g.name,
                          style: displayStyle(
                            19,
                            color: g.id == current.id
                                ? tone.ink
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The title of the main list of a page, with its choices and, behind the
  /// button, the view and the order.
  Widget listHeading(
    String title, {
    Widget? beside,
    Widget? link,
    bool controls = true,
    double top = 48,
  }) => LayoutBuilder(
    builder: (context, box) {
      final end = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (link != null) Flexible(child: link),
          if (controls && detailControls) ...[
            const SizedBox(width: 8),
            Flexible(child: toolbar(detail: true)),
          ],
          if (controls) ...[
            const SizedBox(width: 8),
            IconButton.outlined(
              key: const ValueKey('detail.controls.toggle'),
              tooltip: ui(context, 'Visualização e ordenação'),
              style: IconButton.styleFrom(minimumSize: const Size.square(40)),
              isSelected: detailControls,
              onPressed: () => change(() => detailControls = !detailControls),
              icon: MtIcon(
                detailControls ? Icons.chevron_right : Icons.tune,
                size: 20,
              ),
            ),
          ],
        ],
      );
      if (box.maxWidth < 720) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(title, beside: beside, top: top, bottom: 10),
            end,
            const SizedBox(height: 16),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            flex: detailControls && controls ? 2 : 3,
            child: SectionTitle(title, beside: beside, top: top),
          ),
          Expanded(
            flex: detailControls && controls ? 4 : 2,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Align(alignment: Alignment.centerRight, child: end),
            ),
          ),
        ],
      );
    },
  );

  Widget linkTo(String label, String tab) => TextButton(
    key: ValueKey('detail.tab.$tab'),
    onPressed: () => change(() {
      artistTab = tab;
      startDetailOrder();
      clearSelection();
    }),
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  Widget topSongs(List<Track> top, {bool artist = true}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        uiFormat(context, 'Mais ouvidas', 'Most played'),
        trailing: PlayPill(onPressed: () => widget.onPlay(List.of(top), 0)),
      ),
      SongPanel(
        tracks: top,
        artist: artist,
        plays: plays,
        favorite: index.isFavorite,
        current: widget.resumePlaying ? widget.resumeTrack?.id : null,
        actions: widget.trackActions,
        onPlay: (i) => widget.onPlay(List.of(top), i),
      ),
    ],
  );

  /// As many as fit in one line, or in [lines].
  Widget tileRows(
    List<CatalogGroup> values,
    String type,
    double width, {
    int lines = 1,
    double least = 180,
    String Function(CatalogGroup)? under,
  }) {
    const gap = 20.0;
    final columns = math.max(2, ((width + gap) / (least + gap)).floor());
    final each = ((width - gap * (columns - 1)) / columns).floorToDouble();
    return Wrap(
      spacing: gap,
      runSpacing: 26,
      children: [
        for (final g in values.take(columns * lines))
          SizedBox(
            width: each,
            child: coverTile(
              g,
              type,
              under: under?.call(g),
              onTap: () => openGroup(g, type: type),
            ),
          ),
      ],
    );
  }

  List<Widget> eraContent(
    CatalogGroup original,
    List<Track> values,
    CollectionOverview data,
    double width,
  ) {
    final tabs = MtSegments<String>(
      value: artistTab,
      keyPrefix: 'detail',
      items: const {
        'overview': 'Visão geral',
        'tracks': 'Músicas',
        'albums': 'Álbuns',
        'artists': 'Artistas',
      },
      onChanged: (value) => change(() {
        artistTab = value;
        startDetailOrder();
        clearSelection();
      }),
    );
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    final tabRow = box(
      Padding(padding: const EdgeInsets.only(top: 24), child: tabs),
    );
    if (artistTab == 'tracks') {
      return [
        tabRow,
        ...songContent(values, width, title: ui(context, 'Músicas'), top: 28),
      ];
    }
    if (artistTab == 'albums' || artistTab == 'artists') {
      final albums = artistTab == 'albums';
      return [
        tabRow,
        box(listHeading(ui(context, albums ? 'Álbuns' : 'Artistas'), top: 28)),
        albums
            ? collectionSliver(data.albums, 'albums')
            : collectionSliver(data.artists, 'albumArtists'),
      ];
    }
    String all(int n, {bool feminine = false}) => uiFormat(
      context,
      'Ver ${feminine ? 'as' : 'os'} ${thousands(context, n)}',
      'See all ${thousands(context, n)}',
    );
    final genre = category == 'genres';
    final name = groupTitle(original, category);
    final albums = data.albums.length < 7
        ? index.sortGroups(data.albums, 'plays', true)
        : pickedAlbums(data.albums);
    final artists = <Widget>[
      if (data.artists.isNotEmpty)
        box(
          SectionTitle(
            genre
                ? uiFormat(context, 'Artistas do gênero', 'Artists')
                : category == 'years'
                ? uiFormat(context, 'Artistas do ano', 'Artists of the year')
                : uiFormat(
                    context,
                    'Artistas da década',
                    'Artists of the decade',
                  ),
            trailing: data.artists.length > 6
                ? linkTo(all(data.artists.length), 'artists')
                : null,
          ),
        ),
      if (data.artists.isNotEmpty)
        box(tileRows(data.artists, 'albumArtists', width, least: 156)),
    ];
    final records = <Widget>[
      if (data.albums.isNotEmpty) ...[
        box(
          listHeading(
            genre
                ? ui(context, 'Álbuns')
                : uiFormat(context, 'Álbuns de $name', 'Albums of $name'),
            controls: false,
            beside: data.albums.length < 7
                ? null
                : MtSegments<String>(
              value: albumPick,
              keyPrefix: 'detail.albums',
              items: {
                'plays': uiFormat(context, 'Mais ouvidos', 'Most played'),
                'recent': uiFormat(context, 'Mais recentes', 'Newest'),
                'never': uiFormat(context, 'Nunca tocados', 'Never played'),
              },
              onChanged: (value) => change(() => albumPick = value),
            ),
            link: data.albums.length < 7
                ? null
                : linkTo(all(data.albums.length), 'albums'),
          ),
        ),
        box(
          albums.isEmpty
              ? Text(
                  uiFormat(
                    context,
                    'Você já ouviu todos os álbuns daqui.',
                    'You have played every album here.',
                  ),
                )
              : tileRows(
                  albums,
                  'albums',
                  width,
                  lines: 2,
                  under: (g) => g.tracks.first.albumArtistNames.join('; '),
                ),
        ),
      ],
    ];
    return [
      tabRow,
      if (!genre) ...records,
      if (data.top.isNotEmpty) box(topSongs(data.top)),
      ...artists,
      if (genre) ...records,
      if (genre && data.eras.length > 1) ...[
        box(
          SectionTitle(
            uiFormat(context, '$name pelas décadas', '$name by decade'),
          ),
        ),
        box(
          EvenGrid(
            least: 180,
            row: 170,
            most: 6,
            children: [for (final g in data.eras) eraCard(g)],
          ),
        ),
      ],
    ];
  }

  /// The albums of a genre or a year in the order chosen over them.
  List<CatalogGroup> pickedAlbums(List<CatalogGroup> albums) {
    int heard(CatalogGroup g) => g.tracks.fold(0, (sum, t) => sum + plays(t));
    if (albumPick == 'never') {
      return [
        for (final g in albums)
          if (heard(g) == 0) g,
      ];
    }
    return index.sortGroups(
      albums,
      albumPick == 'recent' ? 'year' : 'plays',
      true,
    );
  }

  /// Whether an album is of [artist], and not only with a song of theirs.
  bool creditedTo(CatalogGroup album, String artist) {
    final own = searchKey(artist);
    return album.tracks.any(
      (t) => t.albumArtistNames.any((n) => searchKey(n) == own),
    );
  }

  /// Albums of other artists with a song of this one, whatever page this one
  /// was opened from. Kept, since it reads the whole library.
  List<CatalogGroup> appearancesOf(CatalogGroup artist) {
    final own = searchKey(artist.name);
    final key = '$own|${widget.revision}|${filters.visibility}';
    if (appearances case final saved? when saved.$1 == key) return saved.$2;
    final Iterable<Track> songs;
    if (widget.tracks.length > 1000) {
      final book = readyArtistBook;
      if (book == null) {
        // It is being made, and brings them.
        unawaited(
          artistBook().then(
            (_) {
              if (mounted) change(() {});
            },
            onError: (Object _) {},
          ),
        );
        return const [];
      }
      songs = book.performed(artist.name).where(
        (t) =>
            filters.visibility == 'all' ||
            t.libraryHidden == (filters.visibility == 'hidden'),
      );
    } else {
      songs = catalogItems.where(
        (t) => t.artistNames.any((n) => searchKey(n) == own),
      );
    }
    final found = [
      for (final g in index.groups('albums', songs.toList()))
        if (!creditedTo(g, artist.name)) g,
    ];
    appearances = (key, found);
    return found;
  }

  List<Widget> artistContent(
    CatalogGroup original,
    List<Track> values,
    double width,
  ) {
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    if (artistTab != 'albums') {
      final tracks = artistTab == 'participations'
          ? [
              for (final t in values)
                if ((t.albumArtist.isNotEmpty || t.albumArtists.isNotEmpty) &&
                    !t.albumArtistNames.any(
                      (n) => searchKey(n) == searchKey(original.name),
                    ))
                  t,
            ]
          : values;
      return songContent(
        tracks,
        width,
        title: ui(context, 'Músicas'),
        link: linkTo(
          uiFormat(context, 'Ver discografia', 'See the discography'),
          'albums',
        ),
      );
    }
    final offlineOnly = widget.settings.visualBool(
      'offline_only',
      fallback: false,
    );
    final appearances = filters.favorites || unheardAlbums
        ? const <CatalogGroup>[]
        : appearancesOf(original);
    final albums = [
      for (final g in index.groups('albums', values))
        if (creditedTo(g, original.name))
        if ((!filters.favorites ||
                favoriteCollection('album:${g.id}', g.tracks)) &&
            (!unheardAlbums || g.tracks.any((t) => plays(t) == 0)))
          g,
    ];
    final choice = filters.favorites
        ? 'favorites'
        : unheardAlbums
        ? 'unheard'
        : 'all';
    final large =
        widget.settings.visualChoice('albums_view', '') != 'compact_card' &&
        widget.settings.visualBool('albums_grid');
    return [
      box(
        ArtistFeaturedTracks(
          compact: true,
          artist: original.name,
          tracks: eligibleArtistTracks(
            values,
            offline,
            offlineOnly: offlineOnly,
          ),
          stats: stats,
          offline: offlineOnly,
          favorite: index.isFavorite,
          current: widget.resumePlaying ? widget.resumeTrack?.id : null,
          load: (artist, tracks, limit, refresh) async {
            final remote = widget.downloads.remote;
            if (remote is ProviderConnections) {
              return InsightArtistTemplates(
                widget.store,
                remote.lastfm,
                community: remote.community,
              ).rankedArtist(
                artist,
                tracks,
                limit,
                offline: offlineOnly,
                refresh: refresh,
              );
            }
            return rankArtistTracks(
              artist: artist,
              eligible: tracks,
              stats: stats,
              limit: limit,
            );
          },
          actions: widget.trackActions,
          onPlay: (tracks, i) => widget.onAction('ranked_play', [
            ...tracks.skip(i),
            ...tracks.take(i),
          ]),
          onShuffle: (tracks) => widget.onAction('shuffle', tracks),
        ),
      ),
      box(
        listHeading(
          ui(context, 'Discografia'),
          beside: MtSegments<String>(
            value: choice,
            keyPrefix: 'artist.albums',
            items: {
              'all': 'Todos',
              'unheard': uiFormat(context, 'Por ouvir', 'To hear'),
              'favorites': 'Favoritos',
            },
            onChanged: (value) => change(() {
              unheardAlbums = value == 'unheard';
              filters.favorites = value == 'favorites';
            }),
          ),
          link: linkTo(
            uiFormat(
              context,
              'Ver as ${values.length} faixas',
              'See the ${values.length} tracks',
            ),
            'tracks',
          ),
        ),
      ),
      if (albums.isEmpty)
        box(
          Text(
            uiFormat(
              context,
              'Nenhum álbum nesta escolha.',
              'No album in this choice.',
            ),
          ),
        )
      else if (large)
        discography(albums, width)
      else
        collectionSliver(albums, 'albums'),
      if (appearances.isNotEmpty) ...[
        box(
          KeyedSubtree(
            key: const ValueKey('artist.appearances'),
            child: SectionTitle(
              uiFormat(context, 'Participa em', 'Appears on'),
            ),
          ),
        ),
        box(
          tileRows(
            index.sortGroups(appearances, 'year', true),
            'albums',
            width,
          ),
        ),
      ],
    ];
  }

  /// Big covers with how much of each album was heard.
  Widget discography(List<CatalogGroup> albums, double width) {
    final sorted = index.sortGroups(
      albums,
      activeSort,
      activeDescending,
      category: 'albums',
    );
    final least = 290 * (cardSizes.gridWidth / 196).clamp(.6, 1.7);
    final columns = math.max(2, ((width + 20) / (least + 20)).floor());
    return SliverGrid.builder(
      gridDelegate: CoverGridDelegate(
        maxCrossAxisExtent: (width + 20) / columns - 20 + .01,
        textExtent: tileText,
        crossAxisSpacing: 20,
        mainAxisSpacing: 28,
      ),
      itemCount: sorted.length,
      itemBuilder: (_, i) {
        final g = sorted[i];
        final year = albumReleaseYear(g);
        return coverTile(
          g,
          'albums',
          under: year == null ? '' : '$year',
          badge: heardBadge(g),
          onTap: () => openGroup(g, type: 'albums'),
        );
      },
    );
  }

  Widget? heardBadge(CatalogGroup g) {
    if (stats.isEmpty) return null;
    final left = g.tracks.where((t) => plays(t) == 0).length;
    return left == 0
        ? TonePill(
            uiFormat(context, 'Ouvido', 'Heard'),
            const Tone(mtInk, mtPaper, mtInk),
          )
        : TonePill(
            left == g.tracks.length
                ? uiFormat(context, 'Falta ouvir', 'To hear')
                : left == 1
                ? uiFormat(context, 'Falta 1', '1 left')
                : uiFormat(context, 'Faltam $left', '$left left'),
            amberTone,
          );
  }

  List<Widget> songContent(
    List<Track> values,
    double width, {
    required String title,
    Widget? link,
    double top = 40,
  }) {
    final album = category == 'albums';
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    final discs = <int?, List<Track>>{};
    if (album) {
      for (final track in values) {
        discs.putIfAbsent(effectiveDiscNumber(track), () => []).add(track);
      }
    }
    final several =
        discs.length > 1 || discs.isNotEmpty && (discs.keys.first ?? 1) != 1;
    final numbers = discs.keys.toList()
      ..sort((a, b) => (a ?? 0x7fffffff).compareTo(b ?? 0x7fffffff));
    final queue = several
        ? [for (final disc in numbers) ...discs[disc]!]
        : values;
    return [
      box(listHeading(title, link: link, top: top)),
      if (choosing) box(selectionLine(queue)),
      if (!several)
        songSliver(values, queue, width)
      else
        for (final number in numbers) ...[
          box(
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
              child: Text(
                number == null
                    ? ui(context, 'Disco não informado')
                    : '${ui(context, 'Disco')} $number',
                key: ValueKey('album.disc.${number ?? 'unknown'}'),
                style: displayStyle(
                  22,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
          songSliver(discs[number]!, queue, width),
          box(const SizedBox(height: 12)),
        ],
    ];
  }

  Widget songSliver(List<Track> values, List<Track> queue, double width) {
    if (view == 'detailed') {
      return SliverToBoxAdapter(
        child: PaperPanel(
          radius: 32,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          child: trackDetails(values, queue: queue),
        ),
      );
    }
    if (view == 'compact_card') {
      return SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardSizes.compactWidth,
          mainAxisExtent: cardHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) => compactTrack(values, i, queue: queue),
      );
    }
    final album = category == 'albums';
    // One artist in the whole album goes without saying.
    final oneArtist =
        album && values.map((t) => t.mainArtist).toSet().length < 2;
    final fields = album
        ? SongColumns(
            width,
            artist: !oneArtist,
            album: false,
            year: false,
            genre: false,
            plays: stats.isNotEmpty && width >= 560,
          )
        : SongColumns(
            width,
            artist: !CatalogBrowserState.roundCovers(category),
            year: category != 'years',
            genre: false,
            plays: stats.isNotEmpty && width >= 1000,
          );
    final most = values.fold(0, (most, t) => math.max(most, plays(t)));
    return PanelSliver(
      sliver: SliverMainAxisGroup(
        slivers: [
          if (!album && fields.wide)
            SliverToBoxAdapter(child: SongHeader(fields)),
          SliverList.builder(
            itemCount: values.length,
            itemBuilder: (_, i) => songLine(
              values[i],
              queue,
              fields,
              last: i == values.length - 1,
              // The cover is already at the top of the page.
              cover: !album,
              number: album
                  ? '${values[i].trackNumber ?? i + 1}'
                  : null,
              detail: album && oneArtist
                  ? guestLine(context, values[i])
                  : null,
              most: most,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> moreAlbums(
    CatalogGroup original,
    List<String> artists,
    double width,
  ) {
    if (artists.isEmpty) return const [];
    final names = artists.map(searchKey).toSet();
    final albums = [
      for (final g in index.groups('albums', [
        for (final t in catalogItems)
          if (t.albumArtistNames.any((n) => names.contains(searchKey(n)))) t,
      ]))
        if (g.id != original.id) g,
    ];
    if (albums.isEmpty) return const [];
    final sorted = index.sortGroups(albums, 'year', false);
    return [
      SliverToBoxAdapter(
        child: CardCarousel(
          width: width,
          least: 190,
          most: 290,
          height: null,
          below: tileText,
          heading: (arrows) => SectionTitle(
            uiFormat(
              context,
              'Mais de ${artists.first}',
              'More from ${artists.first}',
            ),
            trailing: arrows,
          ),
          cards: [
            for (final g in sorted.take(30))
              coverTile(
                g,
                'albums',
                under: '${albumReleaseYear(g) ?? ''}',
                onTap: () => openGroup(g, type: 'albums'),
              ),
          ],
        ),
      ),
    ];
  }

  // Favorites --------------------------------------------------------------

  String favoriteCount(int n) => uiFormat(
    context,
    '$n ${n == 1 ? 'favorito' : 'favoritos'}',
    '$n ${n == 1 ? 'favorite' : 'favorites'}',
  );

  Widget favoriteOverview() {
    headingInside = true;
    final songs = favoriteData.tracks,
        albums = favoriteData.albums,
        artists = favoriteData.artists;
    final time = songs.fold(Duration.zero, (sum, t) => sum + t.duration);
    final minutes = time.inMinutes;
    String all(int n, {bool feminine = false}) => uiFormat(
      context,
      'Ver ${feminine ? 'as' : 'os'} ${thousands(context, n)}',
      'See all ${thousands(context, n)}',
    );
    Widget? link(int n, String tab, {bool feminine = false}) => n < 7
        ? null
        : TextButton(
      key: ValueKey('favorites.see.$tab'),
      onPressed: () => chooseFavoriteTab(tab),
      child: Text(all(n, feminine: feminine)),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final parts = [
          if (songs.isNotEmpty) 'songs',
          if (albums.isNotEmpty) 'albums',
          if (artists.isNotEmpty) 'artists',
        ];
        final columns = width >= 1000
            ? parts.length > 2 ? 4 : 2
            : width >= 620 && parts.length > 1
            ? 2
            : 1;
        final spans = [
          for (final part in parts)
            columns == 4 || columns == 2 && parts.length != 2
                ? (part == 'songs' ? 2 : 1)
                : 1,
        ];
        Widget card(String part) => switch (part) {
          'songs' => VividCard(
            key: const ValueKey('favorites.card.songs'),
            tone: roseTone,
            onTap: () => chooseFavoriteTab('songs'),
            art: [
              Positioned(
                right: -24,
                bottom: -46,
                child: MtIcon(
                  Icons.favorite,
                  size: 290,
                  color: roseTone.ghost,
                ),
              ),
            ],
            action: Positioned(
              left: 32,
              bottom: 26,
              child: Theme(
                data: inkTheme(context, roseTone),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () => widget.onPlay(songs, 0),
                      icon: MtIcon(
                        Icons.play_arrow,
                        size: 18,
                        color: roseTone.paper,
                      ),
                      label: const UiText('Reproduzir tudo'),
                    ),
                    IconButton(
                      tooltip: ui(context, 'Aleatório'),
                      onPressed: () => batch('shuffle', songs),
                      icon: const MtIcon(Icons.shuffle, size: 20),
                    ),
                  ],
                ),
              ),
            ),
            children: [
              Positioned(
                left: 32,
                right: 24,
                top: 26,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(
                      uiFormat(context, 'Músicas favoritas', 'Favorite songs'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: roseTone.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    BigNumber(
                      thousands(context, songs.length),
                      104,
                      roseTone.ink,
                    ),
                    if (minutes > 0)
                      Text(
                        uiFormat(
                          context,
                          '${thousands(context, minutes)} min de música',
                          '${thousands(context, minutes)} min of music',
                        ),
                        style: TextStyle(fontSize: 15, color: roseTone.ink),
                      ),
                  ],
                ),
              ),
            ],
          ),
          'albums' => VividCard(
            key: const ValueKey('favorites.card.albums'),
            tone: accentTone(context),
            onTap: () => chooseFavoriteTab('albums'),
            art: [
              Positioned(
                right: -6,
                bottom: 10,
                child: CoverFan([
                  for (final g in albums.take(3))
                    g.tracks.where((t) => t.hasArtwork).firstOrNull ??
                        g.tracks.first,
                ], 250),
              ),
            ],
            children: [
              Positioned(
                left: 28,
                right: 20,
                top: 26,
                child: CardHeading(
                  ui(context, 'Álbuns'),
                  tone: accentTone(context),
                  size: 36,
                  maxLines: 1,
                  detail: favoriteCount(albums.length),
                ),
              ),
            ],
          ),
          _ => VividCard(
            key: const ValueKey('favorites.card.artists'),
            tone: tealTone,
            onTap: () => chooseFavoriteTab('artists'),
            art: [
              for (final (i, g) in artists.take(3).indexed)
                Positioned(
                  right: 24.0 + 74 * i,
                  bottom: 34,
                  child: ClipOval(
                    child: SizedBox.square(
                      dimension: 116,
                      child: groupImage(g, 'artists'),
                    ),
                  ),
                ),
            ],
            children: [
              Positioned(
                left: 28,
                right: 20,
                top: 26,
                child: CardHeading(
                  ui(context, 'Artistas'),
                  tone: tealTone,
                  size: 36,
                  maxLines: 1,
                  detail: favoriteCount(artists.length),
                ),
              ),
            ],
          ),
        };
        // Three columns of five in a wide window.
        final shown = songs
            .take(width >= SongPanel.wideEnough + 40 ? 15 : 10)
            .toList();
        return ListView(
          key: const ValueKey('favorites.all'),
          padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
          children: [
            ...scrolledHeading(),
            VividGrid(
              columns: columns,
              row: 300,
              places: flowPlaces(columns, spans),
              children: [for (final part in parts) card(part)],
            ),
            if (songs.isNotEmpty) ...[
              SectionTitle(
                ui(context, 'Músicas'),
                trailing: link(songs.length, 'songs', feminine: true),
              ),
              if (choosing) selectionLine(songs),
              SongPanel(
                tracks: shown,
                most: 3,
                numbered: false,
                favorite: (_) => true,
                current: widget.resumePlaying ? widget.resumeTrack?.id : null,
                lead: choosing ? (t) => songCheck(t, songs) : null,
                selected: selectedIds,
                actions: (t) => actions([t]),
                onPlay: (i) => select(shown[i], songs),
              ),
            ],
            if (albums.isNotEmpty) ...[
              SectionTitle(
                ui(context, 'Álbuns'),
                trailing: link(albums.length, 'albums'),
              ),
              tileRows(
                albums,
                'albums',
                width,
                lines: 2,
                under: (g) => g.tracks.first.albumArtistNames.join('; '),
              ),
            ],
            if (artists.isNotEmpty) ...[
              SectionTitle(
                ui(context, 'Artistas'),
                trailing: link(artists.length, 'artists'),
              ),
              tileRows(artists, 'artists', width, least: 156, lines: 2),
            ],
          ],
        );
      },
    );
  }
}

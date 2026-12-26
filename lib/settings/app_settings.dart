import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../library/catalog.dart' show artistNameKey;
import '../library/home_catalog.dart' show homeSectionLabels;
import 'sidebar_layout.dart';

class AppSettings extends ChangeNotifier {
  AppSettings(this.preferences) {
    final theme = preferences.getString('theme');
    mode = ThemeMode.values.firstWhere(
      (value) => value.name == theme,
      orElse: () => ThemeMode.dark,
    );
    final saved = _migrated(preferences.getInt('accent'));
    accent = accents.containsKey(saved) ? saved! : accents.keys.first;
    _addBarItems40();
  }

  /// A bar organized in 3.x gains the sleep timer and mini player once.
  void _addBarItems40() {
    final items = preferences.getStringList('visual.bar_items');
    if (items == null || preferences.getBool('visual.bar_items_40') == true) {
      return;
    }
    preferences.setStringList('visual.bar_items', {
      ...items,
      'sleep',
      'mini',
    }.toList());
    preferences.setBool('visual.bar_items_40', true);
  }

  static const accents = <int, String>{
    0xFFFF5B4A: 'Coral',
    0xFF2F7BFF: 'Azul',
    0xFF5573FD: 'Índigo',
    0xFF1FC46A: 'Verde',
    0xFF8B5CF6: 'Violeta',
    0xFFFF4F8B: 'Rosa',
    0xFFFF8A1F: 'Âmbar',
    0xFF12C2B0: 'Turquesa',
  };

  /// Accents of 3.x, moved to the brighter tones of the 4.0 design.
  static const previousAccents = <int, int>{
    0xFFFF7668: 0xFFFF5B4A,
    0xFF448AFF: 0xFF2F7BFF,
    0xFF43A047: 0xFF1FC46A,
    0xFF9575CD: 0xFF8B5CF6,
    0xFFEC407A: 0xFFFF4F8B,
    0xFFFFB300: 0xFFFF8A1F,
  };
  static int? _migrated(int? saved) => previousAccents[saved] ?? saved;
  final SharedPreferences preferences;

  /// Google Fonts bundled with the app (assets/fonts), in the order of the
  /// font selector.
  static const bundledFonts = [
    'Bricolage Grotesque',
    'Inter',
    'DM Sans',
    'Figtree',
    'Geist',
    'Instrument Sans',
    'Manrope',
    'Onest',
    'Outfit',
    'Plus Jakarta Sans',
    'Rubik',
    'Sora',
    'Space Grotesk',
    'Ubuntu Sans',
    'Urbanist',
    'Funnel Display',
    'Syne',
    'Unbounded',
  ];

  /// Display faces: offered for titles only, they do not read well small.
  static const titleOnlyFonts = {'Funnel Display', 'Syne', 'Unbounded'};

  /// Bundled families plus standard Windows families; Flutter supplies fallback
  /// glyphs if a system family is unavailable on a different platform.
  static final fontFamilies = <String, String>{
    for (final family in bundledFonts) family: family,
    'Segoe UI': 'Segoe UI',
    'Arial': 'Arial',
    'Verdana': 'Verdana',
    'Georgia': 'Georgia',
    'Times New Roman': 'Times New Roman',
    'Consolas': 'Consolas',
  };

  /// Families offered for texts, menus and fields.
  static Map<String, String> get textFontFamilies => {
    for (final entry in fontFamilies.entries)
      if (!titleOnlyFonts.contains(entry.key)) entry.key: entry.value,
  };
  String get primaryFont =>
      _fontFamily('primary_font_family', 'Bricolage Grotesque');
  String get secondaryFont {
    final value = _fontFamily('secondary_font_family', 'Inter');
    return titleOnlyFonts.contains(value) ? 'Inter' : value;
  }

  String _fontFamily(String key, String fallback) {
    final value = visualChoice(key, fallback);
    return fontFamilies.containsKey(value) ? value : fallback;
  }

  bool get intelligentQueueEnabled => visualBool('smart_play', fallback: false);
  String get intelligentQueueMode {
    final mode = visualChoice('continuous_mode', 'related');
    // Keep the intent of the former end-of-queue double-shot setting.
    if (mode == 'double') return 'artist';
    return {'related', 'artist', 'era', 'shuffle'}.contains(mode)
        ? mode
        : 'related';
  }

  bool get smartFlowEnabled => visualBool('smart_flow', fallback: false);
  String get smartFlowMode {
    final mode = visualChoice('smart_flow_mode', 'shuffle');
    return {'shuffle', 'double', 'artist', 'era'}.contains(mode)
        ? mode
        : 'shuffle';
  }

  String get iconPack {
    final value = visualChoice('icon_pack', 'current');
    return {'current', 'solar', 'phosphor'}.contains(value) ? value : 'current';
  }

  String get iconStyle => visualChoice('icon_style', 'filled') == 'outlined'
      ? 'outlined'
      : 'filled';

  late ThemeMode mode;
  late int accent;
  int? systemAccent;
  void refreshFromPreferences() {
    mode = ThemeMode.values.firstWhere(
      (v) => v.name == preferences.getString('theme'),
      orElse: () => ThemeMode.dark,
    );
    final saved = _migrated(preferences.getInt('accent'));
    accent = accents.containsKey(saved) ? saved! : accents.keys.first;
    notifyListeners();
  }

  /// Where the accent comes from: 'manual' (the swatches), 'system' (the
  /// Windows accent) or 'cover' (the album art playing). 'system' stays in
  /// visual.system_accent, as in 4.0, so a downgrade keeps it.
  String get accentSource {
    if (visualChoice('accent_source', 'manual') == 'cover') return 'cover';
    return visualBool('system_accent', fallback: false) ? 'system' : 'manual';
  }

  Future<void> setAccentSource(String value) async {
    if (!{'manual', 'system', 'cover'}.contains(value)) return;
    await updateVisual('accent_source', value);
    await updateVisual('system_accent', value == 'system');
  }

  /// Accent taken from the cover playing; null when there is none or the
  /// cover has no usable color.
  int? coverAccent;
  void receiveCoverAccent(int? value) {
    if (coverAccent == value) return;
    coverAccent = value;
    if (usesCoverColor) notifyListeners();
  }

  /// The accent, the page background or *Now playing* follow the cover.
  bool get usesCoverColor =>
      accentSource == 'cover' ||
      visualBool('now_playing_fill') ||
      visualChoice('background', 'solid') == 'cover';

  int get effectiveAccent => switch (accentSource) {
    'system' => systemAccent ?? accent,
    'cover' => coverAccent ?? accent,
    _ => accent,
  };
  void receiveSystemAccent(int? value) {
    final valid = value != null && value >= 0xff000000 && value <= 0xffffffff
        ? value
        : null;
    if (systemAccent == valid) return;
    systemAccent = valid;
    notifyListeners();
  }

  bool saving = false;
  String? error;
  final _pending = <String, Object>{};
  final _versions = <String, int>{};
  int _nextWrite = 0;
  Future<void> _writeTail = Future.value();
  List<String> visualList(String key, List<String> fallback) =>
      (_pending['visual.$key'] as List<String>?) ??
      preferences.getStringList('visual.$key') ??
      fallback;

  String get language =>
      preferences.getString('visual.language') == 'pt' ? 'pt' : 'en';
  Future<void> setLanguage(String value) async {
    if (!{'pt', 'en'}.contains(value)) return;
    await persist('visual.language', value);
  }

  String get nowPlayingStyle {
    final value = preferences.getString('visual.style');
    if (value == 'gallery') return 'cover_only';
    if (value == 'focus') return 'lyrics_only';
    return {
          'classic',
          'vinyl',
          'minimal',
          'cover_only',
          'lyrics_only',
        }.contains(value)
        ? value!
        : 'vinyl';
  }

  bool visualBool(String key, {bool fallback = true}) =>
      (_pending['visual.$key'] as bool?) ??
      preferences.getBool('visual.$key') ??
      fallback;
  String visualChoice(String key, String fallback) =>
      (_pending['visual.$key'] as String?) ??
      preferences.getString('visual.$key') ??
      fallback;
  double visualNumber(String key, double fallback) =>
      (_pending['visual.$key'] as double?) ??
      preferences.getDouble('visual.$key') ??
      fallback;
  String get crossfadeSetting {
    final value = visualChoice('crossfade_setting', '');
    if (const {'off', 'auto', 'manual'}.contains(value)) return value;
    return visualNumber('crossfade_seconds', 0) > 0 ? 'manual' : 'off';
  }

  int get crossfadeDuration =>
      visualNumber('crossfade_seconds', 4).round().clamp(1, 12);

  /// Favorite albums, artists and playlists. Every card asks for them: the
  /// set is made again only when what is saved changes. Not to be changed.
  Set<String> get collectionFavorites {
    final saved = preferences.get('collections.favorites');
    if (_favoriteSet == null || !identical(saved, _favoriteList)) {
      _favoriteList = saved;
      _favoriteSet = {
        ...?preferences.getStringList('collections.favorites'),
      };
      _favoriteArtists = null;
    }
    return _favoriteSet!;
  }

  Object? _favoriteList;
  Set<String>? _favoriteSet;
  Map<String, List<String>>? _favoriteArtists;

  /// The marks of each favorite artist, by [artistNameKey].
  Map<String, List<String>> get favoriteArtists {
    final all = collectionFavorites;
    return _favoriteArtists ??= () {
      final result = <String, List<String>>{};
      for (final mark in all) {
        if (!mark.startsWith('artist:')) continue;
        (result[artistNameKey(mark.substring(7))] ??= []).add(mark);
      }
      return result;
    }();
  }

  int lyricsOffset(String trackId) =>
      preferences.getInt('lyrics.offset.$trackId') ?? 0;

  Future<void> updateVisual(String key, Object value) async {
    if (key == 'style') {
      await persist('visual.now_playing_content', '');
      await persist('visual.fullscreen_lyrics', false);
    }
    await persist('visual.$key', value);
    // A bar organized in 4.0 already knows the 4.0 items.
    if (key == 'bar_items') await persist('visual.bar_items_40', true);
  }

  int artistSelectionSize({bool radio = false}) => visualNumber(
    radio ? 'artist_radio_size' : 'artist_mix_size',
    40,
  ).round().clamp(1, 500);
  Future<void> setArtistSelectionSize(int value, {bool radio = false}) {
    if (value < 1 || value > 500) throw RangeError.range(value, 1, 500);
    return updateVisual(
      radio ? 'artist_radio_size' : 'artist_mix_size',
      value.toDouble(),
    );
  }

  /// The menu: which pages it has, in what order and in what groups.
  MenuLayout get menu => MenuLayout.read(
    order: _visualLines('sidebar_order'),
    items: _visualLines('sidebar_items'),
    groups: _visualLines(navGroupsKey),
    extra: visualChoice(newPagesKey, '').split('\n'),
  );

  List<(String, bool)> get tabs =>
      readLibraryTabs(visualChoice(libraryTabsKey, ''), menu);

  List<String>? _visualLines(String key) =>
      (_pending['visual.$key'] as List<String>?) ??
      preferences.getStringList('visual.$key');

  Future<void> setMenu(MenuLayout menu) async {
    final value = menu.saved;
    await updateVisual('sidebar_order', value.order);
    await updateVisual('sidebar_items', value.items);
    if (value.groups case final groups?) {
      await updateVisual(navGroupsKey, groups);
    }
    await updateVisual(newPagesKey, value.extra.join('\n'));
  }

  Future<void> migrateHomeLayout() async {
    if (preferences.getBool('visual.library_3') != true) {
      for (final key in ['sidebar_items', 'sidebar_order']) {
        final saved = preferences.getStringList('visual.$key');
        if (saved != null) {
          final items = List<String>.of(saved);
          final at = items.indexOf('library');
          items.insertAll(
            at < 0 ? items.length : at + 1,
            ['songs', 'years', 'genres'].where((id) => !items.contains(id)),
          );
          await updateVisual(key, items);
        }
      }
      await updateVisual('library_3', true);
    }
    // The newest year comes first since 5.2.0, also for who had changed the
    // order before; from then on, the choice of the person stays.
    if (visualChoice('years_newest', '').isEmpty) {
      await resetVisualKeys({'descending_years', 'descending_decades'});
      await updateVisual('years_newest', '1');
    }
    if (preferences.getBool('visual.discover_4_2') != true) {
      for (final key in ['sidebar_items', 'sidebar_order']) {
        final saved = preferences.getStringList('visual.$key');
        if (saved != null && !saved.contains('discover')) {
          final at = saved.indexOf('library');
          await updateVisual(
            key,
            List<String>.of(saved)
              ..insert(at < 0 ? saved.length : at, 'discover'),
          );
        }
      }
      await updateVisual('discover_4_2', true);
    }
    // The sections with a look of their own in 5.0 lose, once, the style
    // chosen for the look they had before.
    if (preferences.getBool('visual.home_looks_5') != true) {
      final saved = preferences.getString('visual.home_modes');
      if (saved != null) {
        try {
          final modes = Map<String, dynamic>.of(
            jsonDecode(saved) as Map<String, dynamic>,
          );
          final favorites = modes.remove('favorites');
          if (favorites != null) {
            modes.putIfAbsent('favorite_albums', () => favorites);
          }
          for (final key in const [
            'favorite_tracks',
            'most_played_artists',
            'discover_albums',
            'discover_artists',
          ]) {
            modes.remove(key);
          }
          await updateVisual('home_modes', jsonEncode(modes));
        } catch (_) {
          // Not readable: Home already falls back to its own look.
        }
      }
      // The lyrics open as narrow as they are now designed; a new width
      // chosen by hand is kept.
      await preferences.remove('visual.lyrics_panel_width');
      await updateVisual('home_looks_5', true);
    }
    if (preferences.getBool('visual.artist_radio_1_2') != true) {
      final types = preferences.getStringList('visual.home_mix_types');
      if (types != null && !types.contains('artist_radio')) {
        await updateVisual('home_mix_types', [...types, 'artist_radio']);
      }
      await updateVisual('artist_radio_1_2', true);
    }
    if (preferences.getBool('visual.home_layout_0_7_3') == true) return;
    final previous = preferences.getStringList('visual.home_sections');
    if (previous != null) {
      await persist('visual.home_sections_before_0_7_3', previous);
    }
    await updateVisual('home_sections', homeSectionLabels.keys.toList());
    await updateVisual('home_layout_0_7_3', true);
  }

  Future<void> setLyricsOffset(String trackId, int milliseconds) =>
      persist('lyrics.offset.$trackId', milliseconds);
  Future<void> favoriteCollection(
    String key, {
    Iterable<String> aliases = const [],
  }) async {
    final values = {...collectionFavorites};
    if (values.contains(key) || aliases.any(values.contains)) {
      values.remove(key);
      values.removeAll(aliases);
    } else {
      values.add(key);
    }
    await persist('collections.favorites', values.toList());
  }

  /// Marks or unmarks several collections at once, each with its other names.
  Future<void> setCollectionFavorites(
    Map<String, Iterable<String>> collections,
    bool favorite,
  ) async {
    final values = {...collectionFavorites};
    for (final MapEntry(:key, value: aliases) in collections.entries) {
      if (!favorite) {
        values.remove(key);
        values.removeAll(aliases);
      } else if (!aliases.any(values.contains)) {
        values.add(key);
      }
    }
    await persist('collections.favorites', values.toList());
  }

  Future<bool> write(String key, Object value) => switch (value) {
    bool value => preferences.setBool(key, value),
    String value => preferences.setString(key, value),
    double value => preferences.setDouble(key, value),
    int value => preferences.setInt(key, value),
    List<String> value => preferences.setStringList(key, value),
    _ => throw ArgumentError('Tipo de preferência inválido'),
  };

  Future<void> persist(String key, Object value) async {
    final previous = preferences.get(key);
    final version = ++_nextWrite;
    _versions[key] = version;
    _pending[key] = value;
    saving = true;
    error = null;
    notifyListeners();
    try {
      final job = _writeTail.then((_) async {
        if (!await write(key, value)) throw StateError('Preferência não salva');
      });
      _writeTail = job.catchError((Object _) {});
      await job;
    } catch (_) {
      if (_versions[key] == version) {
        if (previous != null) {
          await write(key, previous);
        } else {
          await preferences.remove(key);
        }
      }
      error = 'Não foi possível salvar a configuração. Tente novamente.';
    } finally {
      if (_versions[key] == version) {
        _pending.remove(key);
        _versions.remove(key);
      }
      saving = _pending.isNotEmpty;
      notifyListeners();
    }
  }

  Future<void> resetAppearance() async {
    await update(theme: ThemeMode.dark, color: accents.keys.first);
    await resetVisualKeys({
      'system_accent',
      'accent_source',
      'make_it_pop',
      'primary_font_family',
      'secondary_font_family',
      'font_title',
      'font_body',
      'font_secondary',
      'font_navigation',
    });
  }

  Future<void> resetAppearanceGroup() async {
    await resetAppearance();
    await resetVisualKeys({
      'icon_pack',
      'icon_style',
      'icon_scale',
      'background',
      'background_intensity',
    });
  }

  Future<void> resetNowPlaying() => resetVisualKeys({
    'style',
    'now_playing_content',
    'now_playing_fill',
    'fullscreen_lyrics',
    'cover_shape',
    'cover_position',
    'cover_scale',
    'now_title_scale',
    'now_detail_scale',
    'background',
    'background_intensity',
    'show_queue',
    'additional_info',
  });
  Future<void> resetGeneral() async {
    await resetVisualKeys({
      'system_accent',
      'accent_source',
      'make_it_pop',
      'animations',
      'reduce_motion',
      'icon_pack',
      'icon_style',
    });
    await update(theme: ThemeMode.dark, color: accents.keys.first);
    await setLanguage('en');
    await setWindowBehavior('windows.close_to_tray', true);
    await setWindowBehavior('windows.minimize_to_tray', false);
  }

  Future<void> resetInterface() => resetVisualKeys({
    'style',
    'now_playing_content',
    'now_playing_fill',
    'fullscreen_lyrics',
    'cover_shape',
    'cover_position',
    'cover_scale',
    'now_title_scale',
    'now_detail_scale',
    'show_queue',
    'additional_info',
    'sidebar_order',
    'sidebar_items',
    'nav_groups',
    'menu_new_pages',
    'library_tabs',
    'lyrics_font',
    'lyrics_spacing',
    'lyrics_auto_scroll',
    'bar_fields',
    'bar_items',
    'bar_item_order',
    'bar_icon_spacing',
    'bar_size',
    'bar_blocks',
    'bar_shown',
    'bar_style',
    'dock_blur',
    'top_blur',
    'animations',
    'reduce_motion',
    'home_section_spacing',
  });
  Future<void> resetVisualKeys(Set<String> keys) async {
    await _writeTail;
    for (final key in keys) {
      if (!await preferences.remove('visual.$key')) {
        error = 'Não foi possível restaurar todas as preferências.';
        break;
      }
    }
    notifyListeners();
  }

  Future<void> resetVisual() async {
    if (saving) return;
    saving = true;
    error = null;
    notifyListeners();
    try {
      for (final key
          in preferences
              .getKeys()
              .where(
                (key) =>
                    key.startsWith('visual.') &&
                    !key.startsWith('visual.eq_') &&
                    key != 'visual.language',
              )
              .toList()) {
        if (!await preferences.remove(key)) throw StateError('Não salvo');
      }
    } catch (_) {
      error = 'Não foi possível restaurar todas as preferências.';
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  bool get closeToTray => preferences.getBool('windows.close_to_tray') ?? true;
  bool get minimizeToTray =>
      preferences.getBool('windows.minimize_to_tray') ?? false;
  Future<void> setWindowBehavior(String key, bool value) => persist(key, value);

  Future<void> update({ThemeMode? theme, int? color}) async {
    if (saving) return;
    final previousMode = mode;
    final previousAccent = accent;
    mode = theme ?? mode;
    accent = color ?? accent;
    saving = true;
    error = null;
    notifyListeners();
    try {
      final success = theme != null
          ? await preferences.setString('theme', mode.name)
          : await preferences.setInt('accent', accent);
      if (!success) throw StateError('Preferência não salva');
    } catch (_) {
      mode = previousMode;
      accent = previousAccent;
      error = 'Não foi possível salvar a aparência. Tente novamente.';
    } finally {
      saving = false;
      notifyListeners();
    }
  }
}

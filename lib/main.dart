import 'application/playback_diagnostics.dart';
import 'platform/background_mode.dart';
import 'platform/ui_watch.dart';
import 'presentation/keyboard_navigation.dart';
import 'presentation/palette.dart';
import 'presentation/design_tokens.dart';
import 'presentation/design_preview.dart';
import 'presentation/design_icon.dart';
import 'presentation/icon_licenses.dart';

import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'dart:io';

import 'presentation/startup_gate.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:window_manager/window_manager.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'presentation/app_shell.dart';
import 'settings/app_settings.dart';
import 'presentation/ui_language.dart';
import 'persistence/library_store.dart';
import 'persistence/app_data.dart';
import 'sources/microsoft_auth.dart';
import 'platform/incoming_files.dart';
import 'platform/mini_window.dart';
import 'platform/windows_integration.dart';
import 'presentation/text_sizes.dart';
import 'presentation/welcome_page.dart';

import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerIconLicenses();
  // Live images are separate from this LRU budget; size-aware decoding keeps
  // thumbnails small while the expanded player can request a larger variant.
  PaintingBinding.instance.imageCache
    ..maximumSize = 400
    ..maximumSizeBytes = 64 * 1024 * 1024;
  if (arguments.contains('--design-preview')) {
    PathProviderPlatform.instance = DesignPreviewPaths(
      path.join(Directory.systemTemp.path, 'music_time_design_review_1_3'),
    );
    SharedPreferences.setPrefix('flutter.music_time.design_review.');
  }
  // Select the validation namespace before StartupGate reads the language.
  if (arguments.contains('--validation-profile')) {
    SharedPreferences.setPrefix('flutter.music_time.validation.');
  }
  runApp(
    StartupGate(
      initialize: (progress) => initializeMusicTime(arguments, progress),
    ),
  );
}

Future<Widget> initializeMusicTime(
  List<String> arguments,
  ValueChanged<String> progress,
) async {
  progress('Preparando o motor de áudio…');
  MediaKit.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux) {
    await windowManager.ensureInitialized();
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.waitUntilReadyToShow();
    await windowManager.setMinimumSize(windowMinimumSize);
  }
  final validation = arguments.contains('--validation-profile');
  final designPreview = arguments.contains('--design-preview');
  progress('Carregando preferências…');
  final preferences = await SharedPreferences.getInstance();
  if (!validation && preferences.getBool('language_v6_migrated') != true) {
    await preferences.setString('visual.language', 'en');
    await preferences.setBool('language_v6_migrated', true);
  }
  final directory = designPreview
      ? Directory(
          path.join(Directory.systemTemp.path, 'music_time_design_review_1_3'),
        )
      : validation
      ? Directory(
          path.join(Directory.systemTemp.path, 'music_time_validation_profile'),
        )
      : await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  PlaybackDiagnostics.shared.attach(directory);
  if (designPreview) {
    PathProviderPlatform.instance = DesignPreviewPaths(directory.path);
  }
  final startupClock = Stopwatch()..start();
  Future<void> log(String event) async {
    try {
      await File(
        path.join(directory.path, 'startup_diagnostics.log'),
      ).writeAsString(
        '${DateTime.now().toUtc().toIso8601String()} $event ${startupClock.elapsedMilliseconds}ms\n',
        mode: FileMode.append,
      );
    } catch (_) {
      /* Diagnostics must not block opening the app. */
    }
  }

  await log('database_open_start');
  late final LibraryStore store;
  try {
    store = await LibraryStore.open(
      path.join(directory.path, 'music_time.db'),
      onProgress: progress,
    );
    await log('database_open_complete');
  } catch (error) {
    await log('database_open_failed:${error.runtimeType}');
    rethrow;
  }
  // 4.0: genres separated by comma are now indexed one by one. The index is
  // derived data, so rebuilding it once keeps the database format unchanged.
  if (!validation && preferences.getBool('genre_split_v1') != true) {
    try {
      progress('Atualizando gêneros…');
      await store.rebuildCatalogIndex();
      await preferences.setBool('genre_split_v1', true);
      // The same rebuild already writes the 4.1 sort keys.
      await preferences.setBool('natural_sort_v1', true);
      await preferences.setBool('album_artist_v1', true);
    } catch (error) {
      await log('genre_reindex_failed:${error.runtimeType}');
    }
  }
  // 4.1: sort keys compare numbers by value ("Track 2" before "Track 10").
  // They are derived data, so the index is rebuilt once.
  if (!validation && preferences.getBool('natural_sort_v1') != true) {
    try {
      progress('Atualizando a ordenação…');
      await store.rebuildCatalogIndex();
      await preferences.setBool('natural_sort_v1', true);
      await preferences.setBool('album_artist_v1', true);
    } catch (error) {
      await log('sort_reindex_failed:${error.runtimeType}');
    }
  }
  // 5.0.1: the artist of the album comes first in the order and in the filter
  // by artist, and a name is no longer cut at "&" or "/".
  if (!validation && preferences.getBool('album_artist_v1') != true) {
    try {
      progress('Atualizando artistas…');
      await store.rebuildCatalogIndex();
      await preferences.setBool('album_artist_v1', true);
    } catch (error) {
      await log('artist_reindex_failed:${error.runtimeType}');
    }
  }
  if (arguments.contains('--migrate-library-only')) {
    await log('database_migration_complete');
    await store.close();
    exit(0);
  }
  // Explicit, offline maintenance entry point. Never run this automatically on
  // normal startup; the UI provides the same resumable operation in Settings.
  if (arguments.contains('--optimize-artwork-only')) {
    try {
      await log('artwork_optimization_start');
      var lastReported = 0;
      Future<void> maintenanceLog = Future.value();
      await store.artwork.optimize(
        onProgress: (state) {
          progress(
            state.compacting ? 'Compactando banco…' : 'Otimizando capas…',
          );
          if (state.processed - lastReported >= 1000 || state.compacting) {
            lastReported = state.processed;
            // No paths, provider metadata or credentials in maintenance logs.
            final event = state.compacting
                ? 'artwork_compaction_start'
                : 'artwork_converted_${state.processed}';
            maintenanceLog = maintenanceLog.then((_) => log(event));
          }
        },
      );
      await maintenanceLog;
      final bytes = await File(store.database.path).length();
      await log('artwork_optimization_complete_bytes_$bytes');
      await store.close();
      exit(0);
    } catch (error) {
      await log('artwork_optimization_failed:${error.runtimeType}');
      await store.close();
      exit(1);
    }
  }
  String? startupNotice;
  final maintenanceRequested = await AppData.requestFile(directory).exists();
  var maintenanceSucceeded = false;
  try {
    startupNotice = await AppData.applyPending(
      directory,
      store,
      preferences,
      designPreview
          ? const SystemVault(prefix: 'music_time.design_review.')
          : validation
          ? const SystemVault(prefix: 'music_time.validation.')
          : const SystemVault(),
    );
    maintenanceSucceeded = startupNotice != null;
  } catch (_) {
    startupNotice = 'A operação não terminou. Confira o backup e o espaço em disco e tente de novo em Configurações → Sistema.';
  }
  if (validation && maintenanceRequested) {
    await File(path.join(directory.path, 'maintenance-validation-result.txt'))
        .writeAsString(maintenanceSucceeded ? 'ok' : 'failed', flush: true);
  }
  if (validation) await preferences.setBool('windows.close_to_tray', false);
  if (designPreview) {
    await prepareDesignPreview(directory, store, preferences);
  }
  WindowsIntegration.startHidden =
      arguments.contains('--tray') &&
      (Platform.isWindows || Platform.isLinux) &&
      !designPreview;
  // Opened with a song: it plays as soon as the library is ready.
  IncomingFiles.instance.open([
    for (final argument in arguments)
      if (!argument.startsWith('--') &&
          FileSystemEntity.typeSync(argument) != FileSystemEntityType.notFound)
        path.absolute(argument),
  ]);
  final settings = AppSettings(preferences);
  if (!validation) await settings.migrateHomeLayout();
  progress('Abrindo sua biblioteca…');
  final app = MusicTimeApp(
    settings: settings,
    store: store,
    welcome: validation || designPreview || !WelcomeGate.pending(settings)
        ? null
        : (returning: await store.hasTracks()),
    startupNotice: startupNotice,
    nativeIntegration:
        (Platform.isWindows || Platform.isLinux) && !designPreview,
    designPreview: designPreview,
    validation: validation,
    smokeAudio: validation
        ? arguments
              .where((value) => value.startsWith('--smoke-audio='))
              .map((value) => value.substring('--smoke-audio='.length))
              .firstOrNull
        : null,
  );
  if (Platform.isWindows &&
      !validation &&
      arguments.any((value) => value.startsWith('--restart-after='))) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  return app;
}

class MusicTimeApp extends StatelessWidget {
  const MusicTimeApp({
    super.key,
    required this.settings,
    required this.store,
    this.nativeIntegration = false,
    this.validation = false,
    this.designPreview = false,
    this.smokeAudio,
    this.startupNotice,
    this.welcome,
  });

  /// Asks how the app looks before opening it, once for each design; it says
  /// whether there is already a library. Null never asks.
  final ({bool returning})? welcome;
  final AppSettings settings;
  final LibraryStore store;
  final bool nativeIntegration, validation;
  final bool designPreview;
  final String? smokeAudio, startupNotice;

  Widget shell() => AppShell(
    settings: settings,
    store: store,
    nativeIntegration: nativeIntegration,
    validation: validation,
    designPreview: designPreview,
    smokeAudio: smokeAudio,
    startupNotice: startupNotice,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) => PaletteScope(settings: settings, child: MaterialApp(
      title: 'Music Time',
      locale: settings.language == 'en'
          ? const Locale('en')
          : const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR'), Locale('en')],
      localizationsDelegates: const [
        UiLanguageDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      debugShowCheckedModeBanner: false,
      themeMode: settings.mode,
      themeAnimationDuration:
          settings.visualBool('reduce_motion', fallback: false) ||
              !settings.visualBool('animations')
          ? Duration.zero
          : const Duration(milliseconds: 200),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextSizes.of(settings, MediaQuery.textScalerOf(context)),
          disableAnimations:
              MediaQuery.disableAnimationsOf(context) ||
              settings.visualBool('reduce_motion', fallback: false) ||
              !settings.visualBool('animations'),
        ),
        child: MtIconTheme(
          pack: settings.iconPack,
          style: settings.iconStyle,
          scale: settings.visualNumber('icon_scale', 1).clamp(.8, 1.3).toDouble(),
          child: ValueListenableBuilder(
            valueListenable: BackgroundMode.instance.blank,
            builder: (context, blank, page) =>
                Offstage(offstage: blank, child: page),
            // The two bars share one copy of what is behind them.
            child: TouchGuard(
              child: KeyboardRing(child: BackdropGroup(child: child!)),
            ),
          ),
        ),
      ),
      theme: musicTimeTheme(
        Brightness.light,
        Color(settings.effectiveAccent),
        settings,
      ),
      darkTheme: musicTimeTheme(
        Brightness.dark,
        Color(settings.effectiveAccent),
        settings,
      ),
      home: welcome == null ? shell() : WelcomeGate(
        settings: settings,
        returning: welcome!.returning,
        windowButtons: nativeIntegration,
        child: shell(),
      ),
    )),
  );
}

/// Paper and coral is the only design of 4.0. The old colors remain in code
/// until the next cleanup removes them.
bool _paperDesign = true;

/// Built themes by everything they depend on. The app rebuilds with every
/// saved preference and the player bar with every playback change; building a
/// ThemeData each time is costly, so equal inputs reuse the same object.
final _themes = <String, ThemeData>{};

ThemeData musicTimeTheme(
  Brightness brightness,
  Color accent, [
  AppSettings? settings,
]) {
  // Titles drawn outside the text theme follow the chosen primary font.
  MtDesign.headingFont = settings?.primaryFont ?? MtDesign.brandFont;
  final key = [
    brightness.name,
    accent.toARGB32(),
    _paperDesign,
    settings == null,
    settings?.primaryFont,
    settings?.secondaryFont,
  ].join('|');
  final cached = _themes[key];
  if (cached != null) return cached;
  if (_themes.length > 24) _themes.remove(_themes.keys.first);
  return _themes[key] = _buildTheme(brightness, accent, settings);
}

ThemeData _buildTheme(
  Brightness brightness,
  Color accent,
  AppSettings? settings,
) {
  final dark = brightness == Brightness.dark;
  // "Paper and coral" palette (design 4.0). Turning it off in Settings brings
  // back the colors of 3.x without touching any data.
  final paper = _paperDesign;
  // Exact tokens of the 4.0 prototype (Paper and coral).
  final primary = paper
      ? accent
      : (dark ? accent : Color.lerp(accent, Colors.black, .24)!);
  final surface = paper
      ? (dark ? const Color(0xff121617) : const Color(0xfff4f0e8))
      : (dark ? const Color(0xff111516) : const Color(0xfff7f7f5));
  final card = paper
      ? (dark ? const Color(0xff222829) : Colors.white)
      : (dark ? const Color(0xff16191a) : Colors.white);
  final panel = paper
      ? (dark ? const Color(0xff1a1f20) : const Color(0xfffbf8f2))
      : card;
  final panelHigh = paper
      ? (dark ? const Color(0xff262c2e) : const Color(0xffece6da))
      : (dark ? const Color(0xff292f30) : const Color(0xffe5e9e7));
  final tonal = paper
      ? (dark
            ? Color.lerp(const Color(0xff121617), accent, .26)!
            : Color.lerp(Colors.white, accent, .22)!)
      : primary.withValues(alpha: .14);
  final border = paper
      ? (dark ? const Color(0xff333b3c) : const Color(0xffd6cfbf))
      : (dark
            ? const Color(0xff717878).withValues(alpha: .25)
            : const Color(0xffd9dedd));
  final controlBorder = paper
      ? (dark ? const Color(0xff6e7777) : const Color(0xff9c9480))
      : (dark ? const Color(0xff6f7776) : const Color(0xff9aa3a1));
  final onSurface = paper
      ? (dark ? const Color(0xfff2f4f3) : const Color(0xff16140f))
      : (dark ? const Color(0xfff2f4f3) : const Color(0xff111516));
  final onSurfaceVariant = paper
      ? (dark ? const Color(0xffb5bbba) : const Color(0xff5a5548))
      : (dark ? const Color(0xffb5bbba) : const Color(0xff505857));
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: primary,
        // Dark ink or white, whichever reads better over the accent.
        onPrimary: onAccentColor(primary),
        primaryContainer: paper ? tonal : primary.withValues(alpha: .16),
        onPrimaryContainer: paper ? onSurface : primary,
        secondaryContainer: tonal,
        onSecondaryContainer: paper ? onSurface : primary,
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        outline: controlBorder,
        outlineVariant: border,
        surfaceContainerLow: panel,
        surfaceContainerHigh: paper
            ? panelHigh
            : (dark ? const Color(0xff16191a) : Colors.white),
        surfaceContainer: paper ? panel : card,
        surfaceContainerHighest: panelHigh,
      );
  return ThemeData(
    useMaterial3: true,
    textTheme: TextTheme(
      headlineLarge: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.bold,
        fontSize: 32,
      ),
      titleMedium: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.bold,
        fontSize: 16,
      ),
      titleSmall: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.bold,
        fontSize: 14,
      ),
      titleLarge: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.w600,
        fontSize: 20,
      ),
      headlineSmall: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.bold,
        fontSize: 32,
      ),
      headlineMedium: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.bold,
        fontSize: 32,
      ),
      bodyLarge: TextStyle(
        fontSize: 14,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
      ),
    ),
    fontFamily: settings?.secondaryFont ?? 'Inter',
    visualDensity: VisualDensity.compact,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    // Cards sit on the page in white (light) or #222829 (dark), as in the
    // prototype; Material 3 would otherwise use the page colour itself.
    cardColor: card,
    canvasColor: surface,
    dividerColor: border,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x2e000000),
      titleTextStyle: TextStyle(
        fontFamily: settings?.primaryFont ?? 'Bricolage Grotesque',
        fontWeight: FontWeight.w600,
        fontSize: 26,
        color: scheme.onSurface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(34),
        side: BorderSide(color: border),
      ),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      collapsedShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide(color: primary, width: 2),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: paper ? card : (dark ? const Color(0xff1d2223) : Colors.white),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: border),
      ),
      menuPadding: const EdgeInsets.symmetric(vertical: 12),
    ),
    // Above the playback bar.
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      insetPadding: EdgeInsets.fromLTRB(16, 5, 16, 112),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: border,
      linearMinHeight: 4,
      borderRadius: BorderRadius.circular(2),
    ),
    // Outlined segmented control of the 4.0 design.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        side: WidgetStatePropertyAll(BorderSide(color: controlBorder)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.secondaryContainer
              : Colors.transparent,
        ),
        foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: settings?.secondaryFont ?? 'Inter',
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MtDesign.cardRadius),
        side: BorderSide(color: border),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style:
          IconButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            iconSize: 20,
            visualDensity: VisualDensity.standard,
            minimumSize: const Size(36, 36),
            padding: const EdgeInsets.all(8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ).copyWith(
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? scheme.onSurface.withValues(alpha: .38)
                  : states.contains(WidgetState.selected)
                  ? readableAccent(primary, surface, minimum: 3)
                  : scheme.onSurfaceVariant,
            ),
          ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.standard,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        textStyle: TextStyle(
          fontFamily: settings?.secondaryFont ?? 'Inter',
          fontSize: 14,
          // Dark letters over the accent look thinner than light ones.
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.standard,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: controlBorder),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      minVerticalPadding: 4,
      selectedColor: readableAccent(primary, scheme.secondaryContainer),
      selectedTileColor: scheme.secondaryContainer,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : controlBorder,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? primary
            : scheme.surfaceContainerHighest,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? primary
            : controlBorder,
      ),
    ),
    sliderTheme: SliderThemeData(
      // The empty part must be visible over the page and the player bar.
      inactiveTrackColor: onSurface.withValues(alpha: dark ? .24 : .16),
      trackHeight: 6,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: card,
      selectedColor: onSurface,
      side: BorderSide(color: border),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: settings?.secondaryFont ?? 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? onSurface.withValues(alpha: .38)
              : states.contains(WidgetState.selected)
              ? surface
              : onSurface,
        ),
      ),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: readableAccent(primary, surface),
        visualDensity: VisualDensity.standard,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
      ),
    ),
  );
}

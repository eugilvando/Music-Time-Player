import 'dart:async';
import 'support/flutter_sdk.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/sync_all.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'lastfm_free_mode_test.dart' show MemoryVault;
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/mood_playlist.dart' show moods;
import 'package:music_time/presentation/made_for_you.dart';
import 'package:music_time/presentation/settings_dialog.dart';
import 'package:music_time/presentation/sync_all_panel.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (name, width, dark) in [('light', 1180.0, false), ('dark', 1180.0, true), ('narrow', 480.0, true)]) {
    testWidgets('sync $name', (tester) async {
      for (final font in {
        'Material Symbols Rounded': 'MaterialSymbolsRounded',
        'Inter': 'Inter',
        'Bricolage Grotesque': 'BricolageGrotesque',
        'Roboto': 'Inter',
      }.entries) {
        await tester.runAsync(() async {
          final bytes = await File('assets/fonts/${font.value}.ttf').readAsBytes();
          await (FontLoader(font.key)
                ..addFont(Future.value(ByteData.sublistView(bytes))))
              .load();
        });
      }
      await tester.runAsync(() async {
        final bytes = await File(materialIconFontPath()).readAsBytes();
        await (FontLoader('MaterialIcons')
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings(await SharedPreferences.getInstance());
      final gate = Completer<void>();
      final sync = SyncAll(
        tasks: () async => [
          (name: 'Nacionais', run: () async {}, cancel: () {}, error: () => 'Pasta indisponível', done: () => 0, follow: ValueNotifier(0)),
          (name: 'OneDrive - Internacionais', run: () => gate.future, cancel: () {}, error: () => null, done: () => 1240, follow: ValueNotifier(0)),
        ],
        version: () async => 1, songs: () => 0, reload: () async {},
      );
      final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
      final providers = ProviderConnections(settings.preferences, store, vault: MemoryVault());
      final boundary = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: boundary, child: MaterialApp(
        debugShowCheckedModeBanner: false, locale: const Locale('pt'),
        localizationsDelegates: const [UiLanguageDelegate()],
        theme: musicTimeTheme(dark ? Brightness.dark : Brightness.light, const Color(0xffff5b4a)),
        home: Scaffold(body: SettingsPage(settings: settings, providers: providers, onAddFiles: () {}, trackCount: 30895, initialCategory: SettingsCategory.library,
          syncAll: SyncAllPanel(sync: sync, canStart: () => true, last: () => DateTime(2027, 1, 1, 22, 45)))),
      )));
      Future<void> shot(String what) async {
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(() async {
          final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final file = File('build/screenshots-4.0/525-sync-$what-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes.buffer.asUint8List());
        });
      }
      await shot('idle');
      await tester.tap(find.byKey(const ValueKey('sync.all.start')));
      await tester.pump(); await tester.pump();
      await shot('running');
      gate.complete();
      await tester.pump(); await tester.pump();
      await shot('done');
      await tester.pumpWidget(const SizedBox());
      providers.dispose();
      sync.dispose();
    }, skip: Platform.environment['MUSIC_TIME_SCREENSHOTS'] != '1');
    testWidgets('moods $name', (tester) async {
      for (final font in {
        'Material Symbols Rounded': 'MaterialSymbolsRounded',
        'Inter': 'Inter',
        'Bricolage Grotesque': 'BricolageGrotesque',
        'Roboto': 'Inter',
      }.entries) {
        await tester.runAsync(() async {
          final bytes = await File('assets/fonts/${font.value}.ttf').readAsBytes();
          await (FontLoader(font.key)
                ..addFont(Future.value(ByteData.sublistView(bytes))))
              .load();
        });
      }
      await tester.runAsync(() async {
        final bytes = await File(materialIconFontPath()).readAsBytes();
        await (FontLoader('MaterialIcons')
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      });


      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      addTearDown(tester.view.reset);
      final covers = <Uint8List>[];
      await tester.runAsync(() async {
        for (var i = 0; i < 6; i++) {
          final r = ui.PictureRecorder(); final c = Canvas(r);
          c.drawRect(const Rect.fromLTWH(0, 0, 200, 200), Paint()..color = HSVColor.fromAHSV(1, i * 60.0, .55, .8).toColor());
          c.drawCircle(Offset(60.0 + i * 15, 110), 50, Paint()..color = HSVColor.fromAHSV(1, i * 60.0 + 40, .7, .5).toColor());
          final image = await r.endRecording().toImage(200, 200);
          covers.add((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        }
      });
      final tracks = [for (var i = 0; i < 17; i++) Track(id: 't$i', title: 'Song $i', artist: 'Artist $i', album: 'Album $i', cover: covers[i % 6])];
      final boundary = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: boundary, child: MaterialApp(
        debugShowCheckedModeBanner: false, locale: const Locale('pt'),
        localizationsDelegates: const [UiLanguageDelegate()],
        theme: musicTimeTheme(dark ? Brightness.dark : Brightness.light, const Color(0xffff5b4a)),
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: MadeForYou(width: width - 40, mixes: {
          'Mix de favoritos': tracks, 'Mix · Rock': tracks, 'Descobertas da biblioteca': tracks,
          for (final m in moods.keys) 'Humor · $m': [...tracks.skip(m.length), ...tracks.take(m.length)],
        }, onPlay: (_, _) {}))),
      )));
      Future<void> shot(String what) async {
        for (var i = 0; i < 6; i++) { await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60))); await tester.pump(const Duration(milliseconds: 80)); }
        await tester.runAsync(() async {
          final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final file = File('build/screenshots-4.0/525-made-$what-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes.buffer.asUint8List());
        });
      }
      await shot('all');
      await tester.tap(find.byKey(const ValueKey('discover.made.filter.moods')));
      await tester.pump();
      await shot('one');
      await tester.tap(find.byKey(const ValueKey('discover.made.next')));
      await tester.pump();
      await shot('two');
    }, skip: Platform.environment['MUSIC_TIME_SCREENSHOTS'] != '1');
  }
}

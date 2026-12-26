import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/app_update.dart';
import 'package:music_time/application/update_check.dart';
import 'package:music_time/main.dart';
import 'package:music_time/presentation/about_page.dart';
import 'package:music_time/presentation/library_maintenance.dart';
import 'package:music_time/presentation/page_wait.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/update_notice.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update_test.dart' show published;

void main() {
  for (final dark in [false, true]) {
    testWidgets('shots $dark', (tester) async {
      await tester.runAsync(() async {
        for (final (family, file) in [
          ('Inter', 'Inter.ttf'),
          ('Bricolage Grotesque', 'BricolageGrotesque.ttf'),
          ('MaterialSymbolsRounded', 'MaterialSymbolsRounded.ttf'),
        ]) {
          await (FontLoader(family)..addFont(
                File('assets/fonts/$file').readAsBytes().then(
                  (b) => ByteData.sublistView(b),
                ),
              ))
              .load();
        }
      });
      PackageInfo.setMockInitialValues(
        appName: 'Music Time', packageName: 'music_time', version: '5.2.1', buildNumber: '92', buildSignature: '');
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final watch = UpdateWatch(prefs, platform: 'windows', version: () async => '5.2.1', search: (_) async => published());
      final update = AppUpdate(watch, folder: () async => Directory.systemTemp);
      await update.offer(published());
      tester.view..physicalSize = const Size(1200, 1900)..devicePixelRatio = 1;
      final key = GlobalKey();
      Future<void> shot(String name, Widget child) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: musicTimeTheme(dark ? Brightness.dark : Brightness.light, const Color(0xffff5b4a), settings),
              locale: const Locale('pt'),
              supportedLocales: const [Locale('en'), Locale('pt')],
              localizationsDelegates: const [UiLanguageDelegate(), ...GlobalMaterialLocalizations.delegates],
              home: Scaffold(body: Padding(padding: const EdgeInsets.all(24), child: child)),
            ),
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
          await tester.pump(const Duration(milliseconds: 350));
        }
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('build/shots/$name-$dark.png').writeAsBytes(data!.buffer.asUint8List());
        });
      }

      Widget notice(UpdateStep step) => Builder(builder: (context) {
        final own = AppUpdate(watch, folder: () async => Directory.systemTemp)
          ..step = step..shown = true..received = 3100;
        return Padding(padding: const EdgeInsets.only(bottom: 14), child: UpdateNotice(update: own, onInstall: () {}, onPage: (_) {}));
      });
      await tester.runAsync(watch.check);
      await shot('notices', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final step in UpdateStep.values) notice(step),
        SizedBox(width: 440, child: Align(child: SizedBox(width: 440, child: notice(UpdateStep.ready)))),
        const Row(children: [RightTag('Tudo certo')]),
      ]));
      await shot('about', SingleChildScrollView(child: MusicTimeAbout(updates: watch, update: update)));
      await shot('rows', const Stack(children: [Positioned.fill(child: PageWait.rows()), Positioned(left: 0, right: 0, top: 0, height: 4, child: TopWaitLine())]));
      await shot('blocks', const PageWait.blocks());
      await shot('cards', const PageWait.cards());
    });
  }
}

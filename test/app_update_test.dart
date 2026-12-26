import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/application/app_update.dart';
import 'package:music_time/application/update_check.dart';
import 'package:music_time/presentation/about_page.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/update_notice.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

final bytes = List.generate(5000, (i) => i * 7 % 256);
const downloads = '$publicRepository/releases/download/v9.0.0';

Map<String, Object?> asset(String name, {Map<String, Object?> also = const {}}) =>
    {
      'name': name,
      'state': 'uploaded',
      'size': bytes.length,
      'digest': 'sha256:${sha256.convert(bytes)}',
      'browser_download_url': '$downloads/$name',
      ...also,
    };

AppRelease published({
  String platform = 'windows',
  String name = 'MusicTime-Setup-9.0.0.exe',
  Map<String, Object?> also = const {},
}) => selectRelease([
  {
    'tag_name': 'v9.0.0',
    'draft': false,
    'prerelease': false,
    'html_url': '$publicRepository/releases/tag/v9.0.0',
    'body': '# Music Time\n\n## New\n\n- *One* thing\n- `Another` one\n\nText',
    'assets': [asset(name, also: also)],
  },
], platform)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only a file of the repository with its checksum is taken', () {
    final release = published();
    expect(release.package!.name, 'MusicTime-Setup-9.0.0.exe');
    expect(release.package!.size, bytes.length);
    expect(release.changes, ['One thing', 'Another one']);
    for (final also in <Map<String, Object?>>[
      {'digest': null},
      {'digest': 'md5:00'},
      {'size': 0},
      {'size': 1 << 40},
      {'browser_download_url': 'http://github.com/eugilvando/x.exe'},
      {'browser_download_url': 'https://example.com/MusicTime.exe'},
      {'browser_download_url': 'https://github.com/other/app/releases/download/a'},
    ]) {
      final other = published(also: also);
      expect(other.package, isNull, reason: '$also');
      expect(other.version, '9.0.0');
    }
  });

  group('update', () {
    late Directory place;
    late UpdateWatch watch;
    late List<String> started;
    var stopped = 0;
    setUp(() async {
      place = await Directory.systemTemp.createTemp('update_test_');
      started = [];
      stopped = 0;
    });
    tearDown(() async {
      if (await place.exists()) await place.delete(recursive: true);
    });

    Future<AppUpdate> make({
      List<int>? body,
      Map<String, Object> saved = const {},
      String version = '5.2.1',
      Stream<List<int>>? stream,
      bool blocked = false,
    }) async {
      SharedPreferences.setMockInitialValues(saved);
      watch = UpdateWatch(
        await SharedPreferences.getInstance(),
        platform: 'windows',
        version: () async => version,
        search: (_) async => published(),
      );
      final update = AppUpdate(
        watch,
        folder: () async => Directory('${place.path}/updates'),
        client: () => MockClient.streaming(
          (request, _) async => http.StreamedResponse(
            stream ?? Stream.fromIterable([(body ?? bytes)]),
            200,
          ),
        ),
        start: (file, {required reopen}) async {
          if (blocked) throw const ProcessException('setup', []);
          started.add('${file.uri.pathSegments.last} $reopen');
          return () => stopped++;
        },
      );
      addTearDown(update.dispose);
      addTearDown(watch.dispose);
      return update;
    }

    test('downloads, checks, and installs only when asked', () async {
      final update = await make();
      await update.offer(published());
      expect(update.step, UpdateStep.offered);
      expect(update.shown, isTrue);
      expect(started, isEmpty);
      await update.download();
      expect(update.step, UpdateStep.ready);
      expect(update.received, bytes.length);
      expect(started, isEmpty);
      update.whenClosed();
      expect(update.step, UpdateStep.scheduled);
      update.notWhenClosed();
      expect(await update.begin(reopen: true), isTrue);
      expect(started, ['MusicTime-Setup-9.0.0.exe true']);
      expect(watch.preferences!.getString(AppUpdate.installingKey), '9.0.0');
      // The person gave up on closing.
      await update.stay();
      expect(stopped, 1);
      expect(watch.preferences!.getString(AppUpdate.installingKey), isNull);
    });

    test('what is not the published file is thrown away', () async {
      for (final wrong in [
        List.of(bytes)..[100] = bytes[100] ^ 1,
        bytes.take(4000).toList(),
        [...bytes, 1],
      ]) {
        final update = await make(body: wrong);
        await update.offer(published());
        await update.download();
        expect(update.step, UpdateStep.failed);
        expect(await Directory('${place.path}/updates').exists(), isFalse);
        expect(await update.begin(reopen: true), isFalse);
        expect(started, isEmpty);
      }
    });

    test('a file changed after the download is not started', () async {
      final update = await make();
      await update.offer(published());
      await update.download();
      await File(
        '${place.path}/updates/MusicTime-Setup-9.0.0.exe',
      ).writeAsString('something else');
      expect(await update.begin(reopen: true), isFalse);
      expect(update.step, UpdateStep.failed);
      expect(started, isEmpty);
    });

    test('an installer that Windows does not open leaves the app as it was', () async {
      final update = await make(blocked: true);
      await update.offer(published());
      await update.download();
      expect(await update.begin(reopen: true), isFalse);
      expect(update.step, UpdateStep.failed);
      expect(watch.preferences!.getString(AppUpdate.installingKey), isNull);
    });

    test('can be cancelled halfway and asked again', () async {
      final pieces = StreamController<List<int>>();
      final update = await make(stream: pieces.stream);
      await update.offer(published());
      final job = update.download();
      pieces.add(bytes.take(1000).toList());
      while (update.received == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      update.cancel();
      expect(update.step, UpdateStep.none);
      pieces.add(bytes.skip(1000).toList());
      await job;
      expect(update.step, UpdateStep.none);
      expect(started, isEmpty);
      unawaited(pieces.close());
    });

    test('by itself only downloads, and tells when it is ready', () async {
      final update = await make(saved: {AppUpdate.downloadKey: true});
      expect(update.downloadsAlone, isTrue);
      await update.offer(published());
      expect(update.step, UpdateStep.ready);
      expect(update.shown, isTrue);
      expect(started, isEmpty);
    });

    test('the next time tells how it ended', () async {
      final fine = await make(
        saved: {AppUpdate.installingKey: '9.0.0'},
        version: '9.0.0',
      );
      await fine.restore();
      expect(fine.step, UpdateStep.done);
      expect(fine.version, '9.0.0');
      final bad = await make(saved: {AppUpdate.installingKey: '9.0.0'});
      await bad.restore();
      expect(bad.step, UpdateStep.failed);
      final none = await make();
      await none.restore();
      expect(none.shown, isFalse);
    });

    test('at every opening is asked once for each', () async {
      await make();
      await watch.setPeriod('open');
      expect(watch.period, 'open');
      expect(watch.due, isTrue);
      await watch.check();
      expect(watch.due, isFalse);
    });

    for (final language in ['pt', 'en']) {
      testWidgets('every notice fits, in $language', (tester) async {
        PackageInfo.setMockInitialValues(
          appName: 'Music Time',
          packageName: 'music_time',
          version: '5.2.1',
          buildNumber: '92',
          buildSignature: '',
        );
        final update = (await tester.runAsync(make))!;
        await tester.runAsync(() => update.offer(published()));
        addTearDown(tester.view.reset);
        for (final (width, scale) in [(1280.0, 1.0), (420.0, 1.0), (420.0, 1.8)]) {
          tester.view
            ..physicalSize = Size(width, 2600)
            ..devicePixelRatio = 1;
          for (final step in UpdateStep.values) {
            update
              ..step = step
              ..shown = true
              ..received = 1200;
            await tester.pumpWidget(
              MaterialApp(
                key: ValueKey('$width $scale $step'),
                locale: Locale(language),
                supportedLocales: const [Locale('en'), Locale('pt')],
                localizationsDelegates: const [
                  UiLanguageDelegate(),
                  ...GlobalMaterialLocalizations.delegates,
                ],
                builder: (context, page) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: page!,
                ),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: [
                        UpdateNotice(
                          update: update,
                          onInstall: () {},
                          onPage: (_) {},
                        ),
                        MusicTimeAbout(updates: watch, update: update),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 400));
            expect(
              find.byKey(const ValueKey('updates.notice')),
              step == UpdateStep.none ? findsNothing : findsOneWidget,
            );
            expect(tester.takeException(), isNull, reason: '$width $step');
          }
        }
        update.step = UpdateStep.offered;
        update.hide();
        await tester.pump();
        expect(find.byKey(const ValueKey('updates.notice')), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}

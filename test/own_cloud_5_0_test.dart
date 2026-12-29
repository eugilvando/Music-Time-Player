import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/persistence/backup_archive.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/additional_source_settings.dart';
import 'package:music_time/presentation/own_cloud_switch.dart';
import 'package:music_time/presentation/sources_dialog.dart';
import 'package:music_time/presentation/support_card.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/sources/additional_sources.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:music_time/presentation/about_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'provider_auth_test.dart' show MemoryVault;

const microsoftId = '00000000-0000-0000-0000-000000000001';
const googleId = 'desktop.apps.googleusercontent.com';

String googleRow({String id = 'drive-1', String client = googleId}) =>
    jsonEncode([
      SourceConnection(
        id: id,
        type: 'google',
        label: 'Drive',
        clientId: client,
        folder: 'folder-1',
      ).toJson(),
    ]);

class _LoopbackHttp extends HttpOverrides {}

/// Answers the sign-in page as the person would.
Future<bool> acceptGoogle(Uri uri) async {
  final browser = HttpOverrides.runWithHttpOverrides(
    () => HttpClient(),
    _LoopbackHttp(),
  );
  try {
    final answer = await (await browser.getUrl(
      Uri.parse(uri.queryParameters['redirect_uri']!).replace(
        queryParameters: {
          'state': uri.queryParameters['state']!,
          'code': 'code',
        },
      ),
    )).close();
    await answer.drain<void>();
  } finally {
    browser.close(force: true);
  }
  return true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(ProviderConnections, SharedPreferences, MemoryVault, LibraryStore)>
  open(Map<String, Object> saved, [Map<String, String> secrets = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    final store = await LibraryStore.open(':memory:');
    final vault = MemoryVault()..values.addAll(secrets);
    final providers = ProviderConnections(
      prefs,
      store,
      vault: vault,
      client: MockClient((_) async => http.Response('', 503)),
    );
    return (providers, prefs, vault, store);
  }

  Future<void> page(WidgetTester tester, ProviderConnections providers) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ProviderSettingsPage(
                providers: providers,
                onImported: () {},
                onlyMicrosoft: true,
                shrinkWrap: true,
                onAddFolder: () {},
              ),
              OwnCloudSwitch(providers: providers),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool switched(WidgetTester tester) => tester
      .widget<SwitchListTile>(find.byKey(const ValueKey('sources.own_cloud')))
      .value;

  Future<void> menu(WidgetTester tester, {required bool cloud}) async {
    await tester.tap(find.byTooltip('Adicionar fonte'));
    await tester.pumpAndSettle();
    Finder option(String value) => find.byWidgetPredicate(
      (w) => w is PopupMenuItem<String> && w.value == value,
    );
    expect(option('local'), findsOneWidget);
    expect(option('webdav'), findsOneWidget);
    expect(option('jellyfin'), findsOneWidget);
    expect(option('onedrive'), cloud ? findsOneWidget : findsNothing);
    expect(option('google'), cloud ? findsOneWidget : findsNothing);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
  }

  testWidgets('new installation: the menu has no cloud until it is turned on', (
    tester,
  ) async {
    final (providers, prefs, _, store) = (await tester.runAsync(
      () => open({}),
    ))!;
    await page(tester, providers);
    expect(switched(tester), isFalse);
    await menu(tester, cloud: false);
    await tester.tap(find.byKey(const ValueKey('sources.own_cloud')));
    await tester.pumpAndSettle();
    expect(switched(tester), isTrue);
    expect(find.byKey(const ValueKey('sources.own_cloud.guide')), findsOne);
    await menu(tester, cloud: true);
    // Only the choice was saved.
    expect(prefs.getKeys(), {ownCloudPreference});
    await tester.pumpWidget(const SizedBox());
    providers.dispose();
    await tester.runAsync(store.close);
  });

  testWidgets('only the ID saved: on by itself, and the ID is not touched', (
    tester,
  ) async {
    final (providers, prefs, _, store) = (await tester.runAsync(
      () => open({'microsoft.client_id': microsoftId}),
    ))!;
    await page(tester, providers);
    expect(switched(tester), isTrue);
    await menu(tester, cloud: true);
    expect(prefs.getKeys(), {'microsoft.client_id'});
    expect(prefs.getString('microsoft.client_id'), microsoftId);
    await tester.pumpWidget(const SizedBox());
    providers.dispose();
    await tester.runAsync(store.close);
  });

  testWidgets('accounts already here: on by itself; off only changes the menu', (
    tester,
  ) async {
    final session = jsonEncode({
      'client_id': microsoftId,
      'access_token': 'fixture',
      'drive_id': 'A',
      'expires_at': '2099-01-01T00:00:00Z',
    });
    final google = jsonEncode({
      'access_token': 'google-token',
      'refresh_token': 'refresh',
      'expires_at': '2099-01-01T00:00:00Z',
      'client_secret': 'the-secret',
    });
    final saved = <String, Object>{
      'microsoft.client_id': microsoftId,
      'microsoft.label': 'Minha conta',
      'microsoft.folder_selected': true,
      'microsoft.folder_id': 'music',
      'microsoft.folder_name': 'Música',
      'microsoft.folder_path': '/drive/root:/Música',
      'additional_sources': googleRow(),
    };
    final secrets = {
      'microsoft.session': session,
      'source.drive-1.session': google,
    };
    final (providers, prefs, vault, store) = (await tester.runAsync(
      () => open(saved, secrets),
    ))!;
    await tester.runAsync(providers.refreshStatus);
    await page(tester, providers);
    expect(switched(tester), isTrue);
    await tester.tap(find.byKey(const ValueKey('sources.own_cloud')));
    await tester.pumpAndSettle();
    expect(switched(tester), isFalse);
    expect(find.byKey(const ValueKey('sources.own_cloud.kept')), findsOne);
    await menu(tester, cloud: false);
    // Still in the list, connected and with everything where it was.
    expect(find.text('Minha conta'), findsOneWidget);
    expect(find.byKey(const ValueKey('source.card.drive-1')), findsOneWidget);
    expect(providers.microsoftConnected, isTrue);
    final drive = providers.additional.connections.single;
    expect(drive.connected, isTrue);
    expect(drive.folder, 'folder-1');
    expect(
      await tester.runAsync(() => providers.additional.googleToken(drive)),
      'google-token',
    );
    for (final entry in saved.entries) {
      expect(prefs.get(entry.key), entry.value, reason: entry.key);
    }
    expect(vault.values, secrets);
    await tester.tap(find.byKey(const ValueKey('source.card.drive-1')));
    await tester.pumpAndSettle();
    expect(find.text('Reconnect'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    providers.dispose();
    await tester.runAsync(store.close);
  });

  test('a Google source alone, even disconnected, keeps the menu', () async {
    final (providers, prefs, _, store) = await open({
      'additional_sources': googleRow(client: ''),
    });
    expect(providers.ownCloud, isTrue);
    final source = providers.additional.connections.single;
    await providers.additional.disconnect(source);
    expect(providers.ownCloud, isTrue);
    // Removing it to add it again does not hide the option.
    await providers.additional.remove(source);
    expect(providers.ownCloud, isTrue);
    expect(jsonDecode(prefs.getString('additional_sources')!), isEmpty);
    providers.dispose();
    await store.close();
  });

  test('restoring a backup with a cloud source turns it on', () async {
    for (final config in <Map<String, Object>>[
      {'additional_sources': googleRow()},
      {'microsoft.client_id': microsoftId},
      {
        'microsoft.client_id': microsoftId,
        'microsoft.sources': <String>['abcdefghijklmnop'],
      },
    ]) {
      final (from, prefs, vault, store) = await open(config);
      final bytes = await BackupArchive.create(store, prefs, vault, {
        'preferences',
        'providers',
      });
      from.dispose();
      await store.close();
      final archive = await BackupArchive.read(bytes);
      // Older versions refuse a backup with a setting they do not know.
      expect(archive['providers'], isNot(contains(ownCloudPreference)));
      // Here it had been turned off on purpose.
      final (to, target, targetVault, targetStore) = await open({
        ownCloudPreference: false,
      });
      expect(to.ownCloud, isFalse);
      await BackupArchive.restore(targetStore, target, targetVault, archive, {
        'preferences',
        'providers',
      });
      expect(to.ownCloud, isTrue, reason: '$config');
      for (final entry in config.entries) {
        expect(target.get(entry.key), entry.value);
      }
      to.dispose();
      await targetStore.close();
    }
  });

  test('restoring a backup without cloud leaves the choice alone', () async {
    final (from, prefs, vault, store) = await open({'theme': 'dark'});
    final archive = await BackupArchive.read(
      await BackupArchive.create(store, prefs, vault, {
        'preferences',
        'providers',
      }),
    );
    from.dispose();
    await prefs.setBool(ownCloudPreference, false);
    await BackupArchive.restore(store, prefs, vault, archive, {
      'preferences',
      'providers',
    });
    expect(prefs.getBool(ownCloudPreference), isFalse);
    await store.close();
  });

  test('Google: an empty secret uses the one in the vault', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = await LibraryStore.open(':memory:');
    final vault = MemoryVault();
    final sent = <String?>[];
    final sources = AdditionalSources(
      prefs,
      store,
      vault,
      MockClient((request) async {
        sent.add(Uri.splitQueryString(request.body)['client_secret']);
        return http.Response(
          jsonEncode({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_in': 3600,
          }),
          200,
        );
      }),
      browser: acceptGoogle,
    );
    SourceConnection drive(String id, [String client = googleId]) =>
        SourceConnection(id: id, type: 'google', label: id, clientId: client);
    final first = drive('one');
    await sources.add(first, clientSecret: 'secret-one');
    // Reconnecting, connected or not.
    await sources.add(first, reconnect: true);
    await sources.disconnect(first);
    final left = jsonDecode(vault.values['source.one.session']!) as Map;
    expect(left.keys, ['client_secret'], reason: 'the account is gone');
    await expectLater(sources.googleToken(first), throwsA(anything));
    await sources.add(first, reconnect: true);
    // Another account with the same registration.
    expect(sources.googleClientId, googleId);
    await sources.add(drive('two'));
    // A registration that is not the saved one never gets its secret.
    await sources.add(drive('three', 'other.apps.googleusercontent.com'));
    // A new one typed replaces it.
    await sources.add(first, clientSecret: 'secret-new', reconnect: true);
    await sources.add(first, reconnect: true);
    expect(sent, [
      'secret-one', 'secret-one', 'secret-one', 'secret-one', //
      null, 'secret-new', 'secret-new',
    ]);
    expect(prefs.getString('additional_sources'), isNot(contains('secret-')));
    await sources.remove(first);
    expect(vault.values.keys, isNot(contains('source.one.session')));
    sources.dispose();
    await store.close();
  });

  testWidgets('Google: the window reuses the ID and never shows the secret', (
    tester,
  ) async {
    final (providers, _, _, store) = (await tester.runAsync(
      () => open(
        {'additional_sources': googleRow()},
        {
          'source.drive-1.session': jsonEncode({
            'refresh_token': 'refresh',
            'client_secret': 'the-secret',
          }),
        },
      ),
    ))!;
    const hint =
        'Já há um segredo salvo para este ID. Deixe vazio para usá-lo.';
    for (final connection in [
      null,
      providers.additional.connections.single,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => addAdditionalSource(
                context,
                providers.additional,
                'google',
                () {},
                connection: connection,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text(googleId), findsOneWidget);
      expect(find.text(hint), findsOneWidget);
      for (final field in tester.widgetList<EditableText>(
        find.byType(EditableText),
      )) {
        expect(field.controller.text, isNot(contains('the-secret')));
      }
      if (connection == null) {
        await tester.enterText(find.text(googleId), 'other');
        await tester.pumpAndSettle();
        expect(find.text(hint), findsNothing);
      }
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
    providers.dispose();
    await tester.runAsync(store.close);
  });

  testWidgets('support card: hidden without a link, opens PayPal with one', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Music Time',
      packageName: 'music_time',
      version: '5.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    Future<void> about(String link) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: MusicTimeAbout(support: link)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final card = find.byKey(const ValueKey('about.support'));
    for (final link in [
      '',
      '  ',
      'http://www.paypal.com/donate',
      'https://example.com/paypal.com',
      'https://paypal.com.example.com/donate',
    ]) {
      await about(link);
      expect(card, findsNothing, reason: link);
    }
    // Only an address for this test: it is never opened.
    const example = 'https://www.paypal.com/donate/?hosted_button_id=EXAMPLE';
    await about(example);
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.byType(TextField)),
      findsNothing,
    );
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SupportCard(
            link: example,
            browser: (uri) async {
              opened.add(uri);
              return opened.length == 1;
            },
          ),
        ),
      ),
    );
    final button = find.byKey(const ValueKey('about.support.open'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(example)]);
    expect(find.text('Não foi possível abrir o navegador.'), findsNothing);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Não foi possível abrir o navegador.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each language has its own page of PayPal', (tester) async {
    expect(supportPage(supportPortuguese), isNotNull);
    expect(supportPage(supportEnglish), isNotNull);
    for (final (language, address) in const [
      ('pt', supportPortuguese),
      ('en', supportEnglish),
    ]) {
      final opened = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(language),
          locale: Locale(language),
          supportedLocales: const [Locale('pt'), Locale('en')],
          localizationsDelegates: const [
            UiLanguageDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: SupportCard(
              browser: (uri) async {
                opened.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('about.support.open')));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse(address)]);
    }
  });
}

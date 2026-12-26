import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/presentation/appearance_previews.dart';
import 'package:music_time/presentation/design_icon.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/home_favorite_playlists.dart';
import 'package:music_time/presentation/icon_catalog.dart';
import 'package:music_time/presentation/now_playing_artwork.dart';
import 'package:music_time/presentation/page_background.dart';
import 'package:music_time/presentation/player_bar.dart';
import 'package:music_time/presentation/settings_controls.dart';
import 'package:music_time/presentation/settings_dialog.dart';
import 'package:music_time/presentation/text_sizes.dart';
import 'package:music_time/presentation/top_nav.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/equalizer_presets.dart';
import 'package:music_time/settings/parametric_eq.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppSettings> settingsWith([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return AppSettings(await SharedPreferences.getInstance());
}

void main() {
  test('text sizes scale each kind of text by its own setting', () async {
    final settings = await settingsWith({
      'visual.font_title': 33.0,
      'visual.font_body': 14.0,
      'visual.font_secondary': 9.6,
    });
    addTearDown(settings.dispose);
    final sizes = TextSizes.of(settings, TextScaler.noScaling);
    expect(sizes.scale(40), 60);
    expect(sizes.scale(14), 14);
    expect(sizes.scale(12), closeTo(9.6, .001));
    // Rebuilding with a scaler already applied does not add up.
    expect(TextSizes.of(settings, sizes), sizes);
    // Out of range values from old versions are brought back.
    await settings.updateVisual('font_title', 40.0);
    expect(TextSizes.of(settings, TextScaler.noScaling).scale(20), 30);
  });

  test('the preamp makes room for the loudest point, not for the sum', () {
    final rock = equalizerPresets['Rock']!;
    final room = filterHeadroom(bandFilters(rock));
    expect(room, lessThan(-4));
    expect(room, greaterThan(-5));
    expect(filterHeadroom(bandFilters(const [0, 0, 0, 0, 0])), 0);
    for (final profile in speakerProfiles.values) {
      expect(profile.effectivePreamp, greaterThan(-7), reason: profile.name);
      expect(parametricFor('speaker:${profile.name}', {}), profile);
    }
    expect(AppData.validPreferenceType('visual.eq_preamp', -6.0), isTrue);
    expect(AppData.validPreferenceType('visual.eq_preamp', -20.0), isFalse);
    String outputs(Object preamp) =>
        '{"a":{"name":"Caixas","preset":"manual","enabled":true,"preamp":$preamp}}';
    expect(
      AppData.validPreferenceType('visual.eq_output_profiles', outputs(4.5)),
      isTrue,
    );
    expect(
      AppData.validPreferenceType('visual.eq_output_profiles', outputs(40)),
      isFalse,
    );
  });

  test('favorite playlists keep the drawn order until it is renewed', () {
    final ids = List.generate(30, (i) => i);
    final first = FavoriteShuffle.order(ids, (id) => id, 'a');
    expect(FavoriteShuffle.order(ids.reversed, (id) => id, 'a'), first);
    expect(FavoriteShuffle.order(ids, (id) => id, 'b'), isNot(first));
    expect(first.toSet(), ids.toSet());
    final key = FavoriteShuffle.key();
    expect(FavoriteShuffle.key(), key);
    expect(FavoriteShuffle.key(DateTime(2001)), isNot(key));
    FavoriteShuffle.renew();
    expect(FavoriteShuffle.key(), isNot(key));
  });

  test('line icons look the same in both styles', () {
    for (final icon in lineOnly) {
      expect(iconCatalog, contains(icon));
      for (final pack in ['solar', 'phosphor']) {
        expect(
          MtIcon.assetFor(icon, pack),
          MtIcon.assetFor(icon, pack, outlined: true),
        );
      }
    }
    for (final icon in iconCatalog.keys) {
      expect(MtIcon.symbols, contains(icon), reason: '$icon');
    }
  });

  test('every bar style is readable in both themes', () async {
    for (final accent in AppSettings.accents.keys) {
      final settings = await settingsWith({'accent': accent});
      await settings.update(color: accent);
      for (final brightness in Brightness.values) {
        final page = musicTimeTheme(brightness, Color(accent), settings);
        for (final style in barStyles.keys) {
          final look = BarLook.resolve(settings, style, page);
          final ink = look.ink ?? page.colorScheme.onSurface;
          expect(
            contrastRatio(ink, look.color.withValues(alpha: 1)),
            greaterThan(style == 'accent' ? 4.3 : 4.5),
            reason: '$style $brightness ${accent.toRadixString(16)}',
          );
        }
      }
      settings.dispose();
    }
    for (final key in ['top_blur', 'dock_blur']) {
      expect(AppData.validPreferenceType('visual.$key', false), isTrue);
    }
    expect(AppData.validPreferenceType('visual.bar_style', 'card'), isTrue);
  });

  testWidgets('the slider of a setting saves when released', (tester) async {
    final saved = <double>[];
    final dragged = <double>[];
    var value = 1.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => SettingSlider(
              label: 'Tamanho',
              value: value,
              min: 0,
              max: 2,
              initial: 1,
              format: (v) => v.toStringAsFixed(2),
              onDrag: dragged.add,
              onChanged: (v) {
                saved.add(v);
                update(() => value = v);
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('1.00'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(dragged.length, greaterThan(0));
    expect(saved, hasLength(1));
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(value, 1);
  });

  testWidgets('settings show the new sections and apply them', (tester) async {
    final settings = await settingsWith();
    addTearDown(settings.dispose);
    await tester.binding.setSurfaceSize(const Size(1300, 3600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> open(SettingsCategory category) async {
      await tester.pumpWidget(
        MusicTimeSettingsHost(
          settings: settings,
          child: SettingsPage(
            key: ValueKey(category),
            settings: settings,
            onAddFiles: () {},
            trackCount: 0,
            initialCategory: category,
          ),
        ),
      );
      // The first time a category comes in pieces.
      for (var i = 0; i < 15; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    }

    await open(SettingsCategory.interface);
    await tester.tap(find.byKey(const ValueKey('bar_style.accent')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(settings.visualChoice('bar_style', ''), 'accent');
    expect(find.byType(BarStylePreview), findsNWidgets(barStyles.length));
    expect(find.byType(NowPlayingPreview), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('style.classic')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('cover_shape.square')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('style.vinyl')));
    await tester.pump(const Duration(milliseconds: 300));
    // The record is always round.
    expect(find.byKey(const ValueKey('cover_shape.square')), findsNothing);
    expect(find.byKey(const ValueKey('cover_position.right')), findsOneWidget);
    expect(find.text('Barra do topo transparente'), findsOneWidget);

    await open(SettingsCategory.appearance);
    await tester.tap(find.byKey(const ValueKey('background.cover')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(settings.visualChoice('background', ''), 'cover');
    expect(settings.usesCoverColor, isTrue);
    expect(
      find.byKey(const ValueKey('background.intensity')),
      findsOneWidget,
    );
    // The sizes of the texts stay folded until they are asked for.
    expect(find.text('100%'), findsOneWidget);
    final sizes = find.byKey(const ValueKey('settings.fonts.sizes'));
    await tester.ensureVisible(sizes);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Tamanhos'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsNWidgets(5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the vinyl leaves the sleeve and comes back when paused', (
    tester,
  ) async {
    Future<(Offset, Offset)> show(bool open, Alignment toward) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 700,
              height: 500,
              child: NowPlayingArtwork(
                style: 'vinyl',
                open: open,
                toward: toward,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (
        tester.getCenter(find.byKey(const ValueKey('vinyl.sleeve'))),
        tester.getCenter(find.byKey(const ValueKey('vinyl.record'))),
      );
    }

    final (sleeve, record) = await show(true, Alignment.centerRight);
    expect(record.dx - sleeve.dx, greaterThan(150));
    // Paused: the sleeve stays where it is and the record goes back in, with
    // only its edge outside (5.0.1).
    final (closed, under) = await show(false, Alignment.centerRight);
    expect(closed.dx, closeTo(sleeve.dx, 1));
    expect(under.dx, greaterThan(closed.dx + 20));
    expect(under.dx, lessThan(record.dx - 50));
    // With the texts on the left everything is mirrored.
    final (left, out) = await show(true, Alignment.centerLeft);
    expect(out.dx, lessThan(left.dx - 150));
    final (middle, _) = await show(false, Alignment.center);
    // The sleeve and the edge of the record are centered together.
    expect(middle.dx, inInclusiveRange(330, 400));
  });

  testWidgets('the page background follows the choice', (tester) async {
    final settings = await settingsWith({'visual.background': 'cover'});
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      MaterialApp(home: PageBackground(settings: settings)),
    );
    expect(find.byType(ToneBackground), findsOneWidget);
    await settings.updateVisual('background', 'solid');
    await tester.pumpWidget(
      MaterialApp(
        home: PageBackground(key: UniqueKey(), settings: settings),
      ),
    );
    expect(find.byType(ToneBackground), findsNothing);
  });

  testWidgets('the colors of the cover are one small picture', (tester) async {
    await tester.runAsync(() async {
      final image = await smallPicture(
        (canvas, size) => paintTones(
          canvas,
          size,
          const Color(0xffff5c45),
          .2,
          const Color(0xfffaf6ee),
        ),
        16 / 9,
      );
      expect(image.width / image.height, closeTo(16 / 9, .02));
      expect(image.width * image.height, lessThan(200000));
      final pixels = (await image.toByteData())!;
      // Opaque, warmer at the top left than in the middle of the bottom left.
      expect(pixels.getUint8(3), 255);
      expect(pixels.getUint8(2), lessThan(0xee - 10));
      image.dispose();
    });
    // A change of color goes from one picture to the other and lets go of it.
    Future<void> show(Color color) async {
      await tester.pumpWidget(
        MaterialApp(home: ToneBackground(color: color, strength: .2)),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump();
    }

    await show(Colors.red);
    await show(Colors.blue);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('the intensity changes the blurred cover on screen', (
    tester,
  ) async {
    final picture = (await tester.runAsync(
      () => smallPicture(
        (canvas, size) => canvas.drawPaint(Paint()..color = Colors.red),
        1,
      ),
    ))!;
    Future<int> green(double opacity) async {
      await tester.pumpWidget(
        ColoredBox(
          color: Colors.white,
          child: RepaintBoundary(
            key: const ValueKey('area'),
            child: ColoredBox(
              color: Colors.white,
              child: SoftPicture(
                picture: ('cover', picture),
                opacity: opacity,
                duration: Duration.zero,
              ),
            ),
          ),
        ),
      );
      final area = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('area')),
      );
      final pixel = await tester.runAsync(() async {
        final image = await area.toImage(pixelRatio: .1);
        final bytes = (await image.toByteData())!;
        image.dispose();
        return bytes.getUint8(1);
      });
      return pixel!;
    }

    final soft = await green(.1), strong = await green(.45);
    expect(strong, lessThan(soft - 15));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the top bar is glass only with the blur on', (tester) async {
    for (final blur in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            height: 72,
            child: TopBarGlass(
              enabled: true,
              blur: blur,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      expect(
        find.byType(BackdropFilter),
        blur ? findsOneWidget : findsNothing,
      );
    }
  });
}

class MusicTimeSettingsHost extends StatelessWidget {
  const MusicTimeSettingsHost({
    super.key,
    required this.settings,
    required this.child,
  });
  final AppSettings settings;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      theme: musicTimeTheme(
        Brightness.dark,
        Color(settings.effectiveAccent),
        settings,
      ),
      home: Scaffold(body: child),
    ),
  );
}

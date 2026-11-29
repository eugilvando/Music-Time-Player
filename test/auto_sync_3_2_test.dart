import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/auto_sync.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('runs when due and waits for the interval', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var now = DateTime(2026, 1, 1), runs = 0;
    Duration? every;
    final sync = AutoSync(
      preferences: preferences,
      interval: () => every,
      canRun: () => true,
      tasks: () async => [
        () async => throw StateError('offline'),
        () async => runs++,
      ],
      now: () => now,
    );
    expect(await sync.tick(), 0);
    every = const Duration(hours: 6);
    expect(await sync.tick(), 2);
    expect(runs, 1);
    now = now.add(const Duration(hours: 5));
    expect(await sync.tick(), 0);
    now = now.add(const Duration(hours: 2));
    expect(await sync.tick(), 2);
    // A clock set back does not postpone synchronization.
    now = DateTime(2025);
    expect(await sync.tick(), 2);
    expect(AppData.preferenceAllowed(AutoSync.lastKey), isFalse);
  });

  test('does not start or continue during playback', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var playing = true, runs = 0;
    final sync = AutoSync(
      preferences: preferences,
      interval: () => const Duration(hours: 1),
      canRun: () => !playing,
      tasks: () async => [
        () async {
          runs++;
          playing = true;
        },
        () async => runs++,
      ],
    );
    expect(await sync.tick(), 0);
    playing = false;
    expect(await sync.tick(), 1);
    expect(runs, 1);
    expect(preferences.getString(AutoSync.lastKey), isNull);
  });
}

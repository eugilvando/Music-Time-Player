import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('backup accepts every preference added in 4.0', () async {
    SharedPreferences.setMockInitialValues({
      'visual.bar_items': <String>['play', 'sleep', 'mini'],
      'visual.bar_items_40': true,
      'visual.home_mix_types': <String>['genre_radio', 'favorites'],
      'visual.home_mix_types_40': true,
      'visual.home_numbers': false,
      'visual.home_offline_only': true,
      'visual.home_quick_picks': true,
      'visual.fullscreen_lyrics': false,
      'visual.icon_scale': 1.1,
      'visual.nav_groups': <String>['Biblioteca|library,songs,albums'],
      'visual.home_sections': <String>['continue', 'mixes', 'numbers'],
      'visual.recent_searches': <String>['Pearl Jam'],
      'visual.bar_size': 'large',
      'visual.now_playing_content': 'side',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final backup = await AppData.backup(store, prefs);
    expect(() => AppData.parse(backup), returnsNormally);
  });
}

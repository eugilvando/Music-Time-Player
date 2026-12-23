import 'dart:async';

import 'package:music_time/presentation/home_mix_picker.dart';

/// The order of "Made for you" is drawn: the tests keep it still.
Future<void> testExecutable(FutureOr<void> Function() run) async {
  MixOrder.fixed = true;
  await run();
}

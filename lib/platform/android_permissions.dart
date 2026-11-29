import 'dart:io';

import 'package:flutter/services.dart';

/// Android only lets the application list music files after the user agrees.
Future<bool> requestAudioAccess() async {
  if (!Platform.isAndroid) return true;
  try {
    return await const MethodChannel(
          'music_time/permissions',
        ).invokeMethod<bool>('requestAudio') ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

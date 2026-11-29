import 'dart:io';

/// Tests switch the phone interface on without an Android device.
bool? debugMobileLayout;

bool get useMobileLayout => debugMobileLayout ?? Platform.isAndroid;

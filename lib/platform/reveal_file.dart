import 'dart:ffi';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';

/// Opens the folder of [file] in the system's file manager with the file
/// selected. False when neither the file nor its folder could be shown.
Future<bool> revealFile(String file) async {
  if (!await File(file).exists()) return false;
  try {
    if (Platform.isWindows && _revealOnWindows(file)) return true;
    if (Platform.isMacOS) {
      return (await Process.run('open', ['-R', file])).exitCode == 0;
    }
    if (Platform.isLinux && await _revealOnLinux(file)) return true;
  } catch (_) {
    // The folder alone is still useful.
  }
  return launchUrl(Uri.directory(path.dirname(file)));
}

/// The shell takes the path itself, so names with commas or quotes need no
/// escaping as they would in a command line.
bool _revealOnWindows(String file) {
  final shell = DynamicLibrary.open('shell32.dll');
  final ole = DynamicLibrary.open('ole32.dll');
  final start = ole
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32),
        int Function(Pointer<Void>, int)
      >('CoInitializeEx');
  final finish = ole.lookupFunction<Void Function(), void Function()>(
    'CoUninitialize',
  );
  final find = shell
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf16>),
        Pointer<Void> Function(Pointer<Utf16>)
      >('ILCreateFromPathW');
  final free = shell
      .lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
        'ILFree',
      );
  final open = shell
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Uint32),
        int Function(Pointer<Void>, int, Pointer<Void>, int)
      >('SHOpenFolderAndSelectItems');
  const apartmentThreaded = 2;
  final started = start(nullptr, apartmentThreaded);
  final name = path.normalize(file).toNativeUtf16();
  final item = find(name);
  try {
    return item != nullptr && open(item, 0, nullptr, 0) >= 0;
  } finally {
    if (item != nullptr) free(item);
    calloc.free(name);
    if (started >= 0) finish();
  }
}

Future<bool> _revealOnLinux(String file) async {
  final bus = DBusClient.session();
  try {
    await bus.callMethod(
      destination: 'org.freedesktop.FileManager1',
      path: DBusObjectPath('/org/freedesktop/FileManager1'),
      interface: 'org.freedesktop.FileManager1',
      name: 'ShowItems',
      values: [
        DBusArray.string([Uri.file(file).toString()]),
        const DBusString(''),
      ],
    );
    return true;
  } finally {
    await bus.close();
  }
}

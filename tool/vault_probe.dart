import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:music_time/sources/microsoft_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  Future<void> ask(String name, Future<void> Function() write, Future<String?> Function() read) async {
    try {
      await write().timeout(const Duration(seconds: 15));
      stdout.writeln('PROBE $name wrote, read back: ${await read().timeout(const Duration(seconds: 15))}');
    } catch (error) {
      stdout.writeln('PROBE $name failed: ${'$error'.replaceAll('\n', ' ')}');
    }
  }
  const old = FlutterSecureStorage();
  await ask('5.2.4', () => old.write(key: 'probe.old', value: 'a'), () => old.read(key: 'probe.old'));
  const vault = SystemVault(prefix: 'probe.new.');
  await ask('5.2.5', () => vault.write('x', 'b'), () => vault.read('x'));
  await stdout.flush();
  exit(0);
}

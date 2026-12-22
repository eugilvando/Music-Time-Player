import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Gives back to Windows what the native libraries (audio, database,
/// pictures) already freed: their heaps keep those pages reserved for the
/// next use. Nothing in use is touched, unlike emptying the working set,
/// which only moves the numbers.
Future<void> releaseNativeMemory() async {
  if (!Platform.isWindows) return;
  await Isolate.run(_release, debugName: 'memory');
}

void _release() {
  final kernel = DynamicLibrary.open('kernel32.dll');
  final optimize = kernel
      .lookupFunction<
        Int32 Function(IntPtr, Int32, Pointer<Uint32>, IntPtr),
        int Function(int, int, Pointer<Uint32>, int)
      >('HeapSetInformation');
  final heaps = kernel
      .lookupFunction<
        Uint32 Function(Uint32, Pointer<IntPtr>),
        int Function(int, Pointer<IntPtr>)
      >('GetProcessHeaps');
  final compact = kernel
      .lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>(
        'HeapCompact',
      );
  using((arena) {
    // HEAP_OPTIMIZE_RESOURCES_INFORMATION { Version = 1, Flags = 0 }.
    final request = arena<Uint32>(2);
    request[0] = 1;
    request[1] = 0;
    const heapOptimizeResources = 3;
    optimize(0, heapOptimizeResources, request, 8);
    final list = arena<IntPtr>(256);
    final count = heaps(256, list);
    for (var i = 0; i < count && i < 256; i++) {
      compact(list[i], 0);
    }
  });
}

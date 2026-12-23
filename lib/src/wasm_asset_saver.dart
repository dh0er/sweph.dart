import 'dart:typed_data';

import 'package:universal_ffi/ffi.dart';
import 'abstract_asset_saver.dart';

typedef WriteFileNative =
    Int32 Function(
      Pointer<Uint8> path,
      Pointer<Uint8> contents,
      Size len,
      Int32 forceOverwrite,
    );

typedef WriteFile =
    int Function(
      Pointer<Uint8> path,
      Pointer<Uint8> contents,
      int len,
      int forceOverwrite,
    );

class SwephAssetSaver extends AbstractAssetSaver<DynamicLibrary, Allocator> {
  static SwephAssetSaver? _instance;

  DynamicLibrary library;
  late WriteFile writeFile;
  final Set<String> _savedFiles = {};

  /// The stack pointer while no call is running.
  late final int _stackPointer;

  SwephAssetSaver._(super.epheFilesPath, this.library) {
    writeFile = library
        .lookup<NativeFunction<WriteFileNative>>('write_file')
        .asFunction<WriteFile>();
    _stackPointer = library
        .lookup<NativeFunction<Int32 Function()>>(
          'emscripten_stack_get_current',
        )
        .asFunction<int Function()>()();
  }

  static Future<SwephAssetSaver> init(
    DynamicLibrary library,
    String epheFilesPath,
  ) async {
    _instance ??= SwephAssetSaver._(epheFilesPath, library);

    return _instance!;
  }

  // typedef for int write_file(const char* path, char* contents, size_t len, int forceOverwrite)

  @override
  bool hasEpheFile(String destFile) => _savedFiles.contains(destFile);

  @override
  void saveEpheFileSync(String destFile, Uint8List contents) {
    if (hasEpheFile(destFile)) {
      return;
    }
    final destPath = '$epheFilesPath/$destFile';
    final destPathPtr = _copyToWasm(Uint8List.fromList(destPath.codeUnits));
    try {
      // The module owns the contents from here on.
      final dataPtr = _copyToWasm(contents);
      if (writeFile.call(destPathPtr, dataPtr, contents.length, 0) == 0) {
        throw Exception('Could not store ephemeris file $destPath');
      }
      _savedFiles.add(destFile);
    } finally {
      library.module.free(destPathPtr.address);
    }
  }

  @override
  void restoreStack() {
    library
        .lookup<NativeFunction<Void Function(Int32)>>(
          '_emscripten_stack_restore',
        )
        .asFunction<void Function(int)>()(_stackPointer);
  }

  Pointer<Uint8> _copyToWasm(Uint8List data) {
    final size = data.length;
    final dataPtr = library.module.malloc(size + 1);
    if (dataPtr <= 0) {
      throw Exception('Out of wasm memory ($size bytes)');
    }
    final memoryView = library.module.heap.asUint8List();
    memoryView.setAll(dataPtr, data);
    memoryView[dataPtr + size] = 0;
    return Pointer<Uint8>.fromAddress(dataPtr);
  }
}

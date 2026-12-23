// Notice that in this file, we import dart:ffi and not proxy_ffi.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart';
import 'package:universal_ffi/ffi.dart';

import 'abstract_asset_saver.dart';

class SwephAssetSaver extends AbstractAssetSaver<DynamicLibrary, Allocator> {
  static SwephAssetSaver? _instance;
  bool _directoryCreated = false;

  SwephAssetSaver._(super.epheFilesPath);

  void _ensureDirectoryExists() {
    if (_directoryCreated) return;
    final epheDir = Directory(epheFilesPath);
    if (!epheDir.existsSync()) {
      epheDir.createSync(recursive: true);
    }
    _directoryCreated = true;
  }

  static Future<SwephAssetSaver> init(
    DynamicLibrary library,
    String epheFilesPath,
  ) async {
    _instance ??= SwephAssetSaver._(epheFilesPath);
    return _instance!;
  }

  @override
  bool hasEpheFile(String destFile) {
    // An empty file is the trace of a power loss while it was written.
    final file = File('$epheFilesPath/$destFile');
    return file.existsSync() && file.lengthSync() > 0;
  }

  @override
  void saveEpheFileSync(String destFile, Uint8List contents) {
    _ensureDirectoryExists();
    if (hasEpheFile(destFile)) {
      return;
    }
    // Renamed when complete: an app that is killed while writing must not
    // leave a cut-off file behind, which would never be written again.
    final partFile = File('$epheFilesPath/$destFile.$pid.part');
    try {
      partFile.writeAsBytesSync(contents);
      partFile.renameSync('$epheFilesPath/$destFile');
    } catch (_) {
      // A full disk: every try would leave another part file.
      try {
        partFile.deleteSync();
      } on FileSystemException {
        // It was not even created.
      }
      rethrow;
    }
  }

  @override
  void copyEpheDir(String epheFilesDir, bool forceOverwrite) {
    final srcDir = Directory(epheFilesDir);
    if (!srcDir.existsSync()) {
      return;
    }

    _ensureDirectoryExists();
    for (final file in srcDir.listSync()) {
      if (file is! File) {
        continue;
      }
      copyEpheFile(file.path, forceOverwrite);
    }
  }

  @override
  void copyEpheFile(String filePath, bool forceOverwrite) {
    final file = File(filePath);
    if (!file.existsSync()) {
      return;
    }

    _ensureDirectoryExists();
    final filename = basename(filePath);
    final destFile = File('$epheFilesPath/$filename');
    if (destFile.existsSync() && !forceOverwrite) {
      return;
    }

    destFile.writeAsBytesSync(file.readAsBytesSync());
  }
}

import 'dart:typed_data';

import 'package:path/path.dart';

import '../sweph.dart' show AssetLoader;

abstract class AbstractAssetSaver<DynamicLibrary, Allocator> {
  final String _epheFilesPath;

  AbstractAssetSaver(this._epheFilesPath);

  String get epheFilesPath => _epheFilesPath;

  /// Loads and saves the [epheAssets] that are not there yet.
  Future<void> saveEpheAssets(
    List<String> epheAssets,
    AssetLoader assetLoader,
  ) async {
    await Future.wait([
      for (final asset in epheAssets)
        if (!hasEpheFile(basename(asset))) _saveEpheAsset(asset, assetLoader),
    ]);
  }

  Future<void> _saveEpheAsset(String asset, AssetLoader assetLoader) async {
    saveEpheFileSync(basename(asset), await assetLoader.load(asset));
  }

  /// Whether [destFile] was saved before.
  bool hasEpheFile(String destFile);

  /// Saves [contents] as [destFile]; an existing file stays as it is.
  void saveEpheFileSync(String destFile, Uint8List contents);

  Future<void> saveEpheFile(String destFile, Uint8List contents) async =>
      saveEpheFileSync(destFile, contents);

  /// Gives back the stack of calls that ended inside the library (a wasm
  /// trap). Native code has no such calls.
  void restoreStack() {}

  void copyEpheDir(String epheFilesDir, bool forceOverwrite) {}
  void copyEpheFile(String filePath, bool forceOverwrite) {}
}

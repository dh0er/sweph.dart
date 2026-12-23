import 'dart:io';
import 'dart:typed_data';

import 'package:sweph/sweph.dart';
import 'package:test/test.dart';
import 'package:universal_ffi/ffi.dart';

class _Loader with AssetLoader {
  final loaded = <String>[];

  @override
  Future<Uint8List> load(String assetPath) async {
    loaded.add(assetPath);
    return Uint8List.fromList([1, 2, 3]);
  }
}

void main() {
  test('stores ephemeris files once and completely', () async {
    final root = Directory.systemTemp.createTempSync('sweph_test');
    addTearDown(() => root.deleteSync(recursive: true));
    final dir = '${root.path}/ephe';
    final saver = await SwephAssetSaver.init(DynamicLibrary.process(), dir);
    final loader = _Loader();
    const assets = ['ephe/a.se1', 'ephe/b.se1'];

    expect(saver.hasEpheFile('a.se1'), isFalse);
    await saver.saveEpheAssets(assets, loader);
    expect(loader.loaded, assets);
    expect(File('$dir/a.se1').readAsBytesSync(), [1, 2, 3]);
    // No part files are left.
    expect(Directory(dir).listSync(), hasLength(2));

    // What is there is not even loaded again.
    await saver.saveEpheAssets(assets, loader);
    expect(loader.loaded, assets);

    // An empty file (power loss) is replaced.
    File('$dir/b.se1').writeAsBytesSync(const []);
    await saver.saveEpheAssets(assets, loader);
    expect(loader.loaded, [...assets, 'ephe/b.se1']);
    expect(File('$dir/b.se1').lengthSync(), 3);

    // A file that cannot be saved is reported and leaves nothing behind.
    Directory('$dir/c.se1').createSync();
    expect(
      () => saver.saveEpheFileSync('c.se1', Uint8List.fromList([1])),
      throwsA(isA<FileSystemException>()),
    );
    expect(Directory(dir).listSync(), hasLength(3));
  });
}

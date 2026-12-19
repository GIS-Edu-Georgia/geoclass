import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'area_store.dart';

/// The app's support folder: private to the app, kept until it is uninstalled. None under `flutter test`, whose
/// widget tests run on a fake clock that real file access would never finish on; the store's own tests pass one.
AreaStore? defaultAreaStore() =>
    Platform.environment['FLUTTER_TEST'] == 'true' ? null : FileAreaStore(getApplicationSupportDirectory());

class FileAreaStore implements AreaStore {
  final Future<Directory> _root;
  FileAreaStore(this._root);

  Future<File> _file(String path) async => File('${(await _root).path}/$path');

  @override
  Future<Uint8List?> read(String path) async {
    final f = await _file(path);
    return await f.exists() ? await f.readAsBytes() : null;
  }

  @override
  Future<bool> exists(String path) async => (await _file(path)).exists();

  @override
  Future<void> write(String path, Uint8List bytes) async {
    final f = await _file(path);
    await f.parent.create(recursive: true);
    // Written whole first, then put in place: a file cut short (the app closed meanwhile) is never read.
    // Its own name, so two loaders writing the same file don't write into one another's.
    final part = File('${f.path}.${DateTime.now().microsecondsSinceEpoch}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(f.path);
  }

  @override
  Future<void> delete(String path) async {
    final f = await _file(path);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<String>> list(String dir) async {
    final d = Directory('${(await _root).path}/$dir');
    if (!await d.exists()) return const [];
    return [await for (final e in d.list()) e.uri.pathSegments.lastWhere((s) => s.isNotEmpty)];
  }

  @override
  Future<void> deleteDir(String dir) async {
    final d = Directory('${(await _root).path}/$dir');
    if (await d.exists()) await d.delete(recursive: true);
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/terrain/area_store.dart';
import 'package:geoclass/terrain/dem_loader.dart';
import 'package:geoclass/terrain/elevation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The phone's folder, in memory.
class MemoryStore implements AreaStore {
  final files = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String path) async => files[path];
  @override
  Future<void> write(String path, Uint8List bytes) async => files[path] = bytes;
  @override
  Future<bool> exists(String path) async => files.containsKey(path);
  @override
  Future<void> delete(String path) async => files.remove(path);
  @override
  Future<List<String>> list(String dir) async => {
    for (final k in files.keys)
      if (k.startsWith('$dir/')) k.substring(dir.length + 1).split('/').first,
  }.toList();
  @override
  Future<void> deleteDir(String dir) async => files.removeWhere((k, _) => k.startsWith('$dir/'));
}

void main() {
  const dir = 'test/fixtures/watershed';
  final metaJson = jsonDecode(File('$dir/area.json').readAsStringSync()) as Map<String, dynamic>;
  final id = metaJson['id'] as String;
  final dem = File('$dir/dem.u16').readAsBytesSync();
  final flow = File('$dir/flow.u8').readAsBytesSync();

  Map<String, dynamic> summary(int version) => {
    'id': id,
    'version': version,
    'ka': 'ნიმუში',
    'en': 'Sample',
    'bbox': metaJson['bbox'],
    'min': 1,
    'max': 2,
  };

  /// The server; [online] false: no connection at all. Counts the requests by path.
  final asked = <String, int>{};
  var online = true;
  var catalogVersion = 1;
  String? catalogBody;
  http.Client server() => MockClient((req) async {
    if (!online) throw http.ClientException('offline');
    asked[req.url.path] = (asked[req.url.path] ?? 0) + 1;
    return switch (req.url.path) {
      '/areas/catalog.json' when catalogBody != null => http.Response(catalogBody!, 200),
      '/areas/catalog.json' => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'areas': [summary(catalogVersion)],
          }),
        ),
        200,
      ),
      final p when p == '/areas/$id/1/area.json' => http.Response.bytes(utf8.encode(jsonEncode(metaJson)), 200),
      final p when p == '/areas/$id/1/dem.u16.gz' => http.Response.bytes(dem, 200),
      final p when p == '/areas/$id/1/watershed.json' => http.Response.bytes(
        utf8.encode(jsonEncode({'sha256': sha256.convert(flow).toString(), 'stream_cells': 200})),
        200,
      ),
      final p when p == '/areas/$id/1/flow.u8.gz' => http.Response.bytes(flow, 200),
      _ => http.Response('', 404),
    };
  });

  setUp(() {
    asked.clear();
    online = true;
    catalogVersion = 1;
    catalogBody = null;
  });

  DemLoader loader(AreaStore store) => DemLoader(base: 'https://x.test', client: server(), store: store);

  test('an area loaded once opens again without internet, flow directions too', () async {
    final store = MemoryStore();
    final first = await loader(store).load(id, 1);
    await loader(store).loadFlow(id, 1);
    online = false;
    final again = await loader(store).load(id, 1);
    expect(again.width, first.width);
    expect(again.cellHeight(5, 5), first.cellHeight(5, 5));
    expect((await loader(store).loadFlow(id, 1)).streamCells, 200);
  });

  test('a saved area is read from the phone, not asked for again', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    asked.clear();
    await loader(store).load(id, 1);
    expect(asked, isEmpty);
  });

  test('a damaged saved grid is loaded again and replaced', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    final path = 'areas/$id/1/dem.u16';
    store.files[path] = Uint8List.fromList([...store.files[path]!]..[10] ^= 0xff);
    asked.clear();
    await loader(store).load(id, 1);
    expect(asked['/areas/$id/1/dem.u16.gz'], 1);
    expect(store.files[path], dem);
  });

  test('without internet the saved list of areas is shown; never saved: the usual error', () async {
    final store = MemoryStore();
    online = false;
    await expectLater(loader(store).catalog(), throwsA(isA<DemError>().having((e) => e.key, 'key', 'dem_offline')));
    online = true;
    expect((await loader(store).catalog()).single.id, id);
    online = false;
    expect((await loader(store).catalog()).single.id, id);
  });

  test('a newer version keeps the one before it (older sessions use it), and older ones go', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    store.files['areas/$id/0/dem.u16'] = Uint8List(1);
    catalogVersion = 2;
    await loader(store).catalog();
    expect(store.files.keys.where((k) => k.startsWith('areas/$id/1/')), isNotEmpty);
    // A session made with version 1 still opens it without internet.
    online = false;
    expect((await loader(store).load(id, 1)).width, metaJson['width']);
    expect(store.files.keys.where((k) => k.startsWith('areas/$id/0/')), isEmpty);
    online = true;
    store.files['areas/$id/2/dem.u16'] = Uint8List(1);
    catalogVersion = 3;
    await loader(store).catalog();
    expect(store.files.keys.where((k) => k.startsWith('areas/$id/1/')), isEmpty);
    expect(store.files.keys, contains('areas/$id/2/dem.u16'));
  });

  test('a version newer than the list (the list was cached) stays; odd folder names are left alone', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    store.files['areas/$id/5/dem.u16'] = Uint8List(1);
    store.files['areas/$id/01/x'] = Uint8List(1);
    await loader(store).catalog();
    expect(store.files.keys, containsAll(['areas/$id/5/dem.u16', 'areas/$id/1/dem.u16', 'areas/$id/01/x']));
  });

  test('a file being written right now is not taken for one cut short', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    final now = DateTime.now().microsecondsSinceEpoch;
    store.files['areas/$id/1/flow.u8.$now.part'] = Uint8List(1);
    store.files['areas/catalog.json.$now.part'] = Uint8List(1);
    store.files['areas/catalog.json.123.part'] = Uint8List(1);
    await loader(store).catalog();
    expect(store.files.keys, containsAll(['areas/$id/1/flow.u8.$now.part', 'areas/catalog.json.$now.part']));
    expect(store.files.keys, isNot(contains('areas/catalog.json.123.part')));
  });

  test('the size to download counts only the files still missing', () async {
    final store = MemoryStore();
    final l = loader(store);
    final areas = await l.catalog();
    final w = metaJson['width'] as int, h = metaJson['height'] as int;
    expect(await l.sizeToSave(areas), w * h * 3);
    await l.load(id, 1);
    expect(await l.sizeToSave(areas), w * h, reason: 'the grid is in; only the flow directions are left');
    await l.loadFlow(id, 1);
    expect(await l.sizeToSave(areas), 0);
  });

  test('saving all stops before an area too', () async {
    final store = MemoryStore();
    final l = loader(store);
    final areas = await l.catalog();
    asked.clear();
    expect(await l.saveAll(areas, stopped: () => true), isFalse);
    expect(asked, isEmpty);
  });

  test('an area no longer in the list goes, and so do files cut short', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    store.files['areas/gone/1/dem.u16'] = Uint8List(1);
    store.files['areas/$id/1/dem.u16.123.part'] = Uint8List(1);
    await loader(store).catalog();
    expect(store.files.keys.where((k) => k.startsWith('areas/gone/')), isEmpty);
    expect(store.files.keys.where((k) => k.endsWith('.part')), isEmpty);
    expect(store.files.keys, contains('areas/$id/1/dem.u16'));
    expect(store.files.keys, contains('areas/catalog.json'));
  });

  test('saving all areas fetches each with its flow directions and reports progress', () async {
    final store = MemoryStore();
    final l = loader(store);
    final areas = await l.catalog();
    expect(await l.saved(areas), isEmpty);
    final progress = <int>[];
    await l.saveAll(areas, onProgress: progress.add);
    expect(progress, [0, 1]);
    expect(await l.saved(areas), {'$id/1'});
    expect(store.files.keys, containsAll(['areas/$id/1/dem.u16', 'areas/$id/1/flow.u8']));
  });

  test('saving all can be stopped: it stops before the next file', () async {
    final store = MemoryStore();
    final l = loader(store);
    final areas = await l.catalog();
    final finished = await l.saveAll(
      areas,
      onProgress: (_) {},
      // Stops once the grid is in, before the flow directions.
      stopped: () => store.files.containsKey('areas/$id/1/dem.u16'),
    );
    expect(finished, isFalse);
    expect(store.files.keys, isNot(contains('areas/$id/1/flow.u8')));
    expect(await l.saved(areas), isEmpty);
    expect(await l.saveAll(areas), isTrue);
    expect(await l.saved(areas), {'$id/1'});
  });

  test('a store that fails (a full disk) changes nothing: the area loads from the server', () async {
    final grid = await DemLoader(base: 'https://x.test', client: server(), store: _BrokenStore()).load(id, 1);
    expect(grid.width, metaJson['width']);
  });

  test('the files land in a folder and come back, and old versions go', () async {
    final tmp = Directory.systemTemp.createTempSync('geoclass-areas-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = FileAreaStore(Future.value(tmp));
    await store.write('areas/a/1/dem.u16', Uint8List.fromList([1, 2, 3]));
    await store.write('areas/a/2/dem.u16', Uint8List.fromList([4]));
    expect(await store.read('areas/a/1/dem.u16'), [1, 2, 3]);
    expect(await store.read('areas/a/9/dem.u16'), isNull);
    expect((await store.list('areas'))..sort(), ['a']);
    expect((await store.list('areas/a'))..sort(), ['1', '2']);
    expect(await store.list('areas/none'), isEmpty);
    await store.deleteDir('areas/a/1');
    expect(await store.read('areas/a/1/dem.u16'), isNull);
    expect(await store.read('areas/a/2/dem.u16'), [4]);
    await store.delete('areas/a/2/dem.u16');
    expect(await store.read('areas/a/2/dem.u16'), isNull);
  });

  test('a kept area.json that is wrong is fetched again with its grid, not left broken', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    final meta = jsonDecode(utf8.decode(store.files['areas/$id/1/area.json']!)) as Map<String, dynamic>;
    final grid0 = meta['grid'] as Map<String, dynamic>;
    store.files['areas/$id/1/area.json'] = utf8.encode(
      jsonEncode({
        ...meta,
        'grid': {...grid0, 'sha256': '0' * 64},
      }),
    );
    final grid = await loader(store).load(id, 1);
    expect(grid.width, (metaJson['grid'] as Map)['width'] ?? metaJson['width']);
    expect(utf8.decode(store.files['areas/$id/1/area.json']!), jsonEncode(metaJson));
  });

  test('a kept watershed.json that is wrong is fetched again with the flow', () async {
    final store = MemoryStore();
    final l = loader(store);
    await l.loadFlow(id, 1);
    store.files['areas/$id/1/watershed.json'] = utf8.encode(jsonEncode({'sha256': '0' * 64, 'stream_cells': 200}));
    expect((await loader(store).loadFlow(id, 1)).streamCells, 200);
  });

  test('"saved" means every file a game needs, not just the grid', () async {
    final store = MemoryStore();
    final l = loader(store);
    final areas = await l.catalog();
    await l.load(id, 1);
    expect(await l.saved(areas), isEmpty, reason: 'no flow directions yet: the watershed game would need internet');
    await l.loadFlow(id, 1);
    expect(await l.saved(areas), {'$id/1'});
  });

  test('a list the server did not send (a Wi-Fi sign-in page) falls back to the kept one', () async {
    final store = MemoryStore();
    await loader(store).catalog();
    catalogBody = '<html>sign in</html>';
    expect((await loader(store).catalog()).single.id, id);
  });

  test('an area id the app would never ask for removes nothing', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    catalogBody = jsonEncode({
      'areas': [
        {...summary(1), 'id': '..'},
      ],
    });
    // The list itself is refused; the kept files stay.
    await loader(store).catalog().catchError((Object _) => <AreaSummary>[]);
    expect(store.files.keys, contains('areas/$id/1/dem.u16'));
  });
}

class _BrokenStore implements AreaStore {
  @override
  Future<Uint8List?> read(String path) => throw const FileSystemException('broken');
  @override
  Future<void> write(String path, Uint8List bytes) => throw const FileSystemException('full');
  @override
  Future<bool> exists(String path) => throw const FileSystemException('broken');
  @override
  Future<void> delete(String path) => throw const FileSystemException('broken');
  @override
  Future<List<String>> list(String dir) => throw const FileSystemException('broken');
  @override
  Future<void> deleteDir(String dir) => throw const FileSystemException('broken');
}

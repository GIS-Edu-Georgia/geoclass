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
  Future<void> keepOnly(String id, int version) async =>
      files.removeWhere((k, _) => k.startsWith('areas/$id/') && !k.startsWith('areas/$id/$version/'));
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

  test('a newer version in the list removes the older saved one', () async {
    final store = MemoryStore();
    await loader(store).load(id, 1);
    catalogVersion = 2;
    await loader(store).catalog();
    expect(store.files.keys.where((k) => k.startsWith('areas/$id/1/')), isEmpty);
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
    await store.keepOnly('a', 2);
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
  Future<void> keepOnly(String id, int version) => throw const FileSystemException('broken');
}

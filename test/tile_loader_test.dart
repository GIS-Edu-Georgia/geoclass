import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/tile_loader.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemoryCache implements MapCachingProvider {
  final tiles = <String, CachedMapTile>{};
  final bool broken;
  _MemoryCache({this.broken = false});

  @override
  bool get isSupported => true;

  @override
  Future<CachedMapTile?> getTile(String url) async {
    if (broken) throw CachedMapTileReadFailure(url: url, description: 'broken');
    return tiles[url];
  }

  @override
  Future<void> putTile({required String url, required CachedMapTileMetadata metadata, Uint8List? bytes}) async {
    if (broken) throw const FileSystemException('full');
    tiles[url] = (bytes: bytes ?? tiles[url]!.bytes, metadata: metadata);
  }

  void age(String url) {
    final t = tiles[url]!;
    tiles[url] = (
      bytes: t.bytes,
      metadata: CachedMapTileMetadata(staleAt: DateTime.utc(2020), lastModified: null, etag: t.metadata.etag),
    );
  }
}

Future<Uint8List> _png(int size) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF336699), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(size, size);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

const _url = 'https://tile.openstreetmap.org/7/79/47.png';
const _fresh = {'etag': '"a"', 'cache-control': 'max-age=3600', 'age': '0'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List png;
  late List<http.Request> asked;
  setUpAll(() async => png = await _png(8));
  setUp(() => asked = []);

  http.Client server(http.Response Function(http.Request) answer) => MockClient((r) async {
    asked.add(r);
    return answer(r);
  });

  test('a fresh copy is used without a request; the request says which app it is', () async {
    final loader = TileLoader(server((_) => http.Response.bytes(png, 200, headers: _fresh)), cache: _MemoryCache());
    expect(await loader.load(_url), isNotNull);
    expect(asked.single.headers['User-Agent'], contains('ge.qgis.geoclass'));
    expect(asked.single.headers.containsKey('If-None-Match'), isFalse);
    expect(await loader.load(_url), isNotNull);
    expect(asked, hasLength(1));
  });

  test('an old copy is checked by its etag, and "not changed" makes it fresh again', () async {
    final cache = _MemoryCache();
    final loader = TileLoader(
      server(
        (r) => r.headers['If-None-Match'] == '"a"'
            ? http.Response('', 304, headers: _fresh)
            : http.Response.bytes(png, 200, headers: _fresh),
      ),
      cache: cache,
    );
    await loader.load(_url);
    cache.age(_url);
    expect((await loader.load(_url))!.width, 8);
    expect(asked, hasLength(2));
    expect(cache.tiles[_url]!.metadata.isStale, isFalse);
    await loader.load(_url);
    expect(asked, hasLength(2));
  });

  test('a changed tile replaces the old copy', () async {
    final cache = _MemoryCache();
    await TileLoader(server((_) => http.Response.bytes(png, 200, headers: _fresh)), cache: cache).load(_url);
    cache.age(_url);
    final bigger = await _png(16);
    final image = await TileLoader(
      server((_) => http.Response.bytes(bigger, 200, headers: _fresh)),
      cache: cache,
    ).load(_url);
    expect(image!.width, 16);
    expect(cache.tiles[_url]!.bytes, bigger);
  });

  test('without an answer an old copy stays in use; with no copy there is nothing', () async {
    final cache = _MemoryCache();
    await TileLoader(server((_) => http.Response.bytes(png, 200, headers: _fresh)), cache: cache).load(_url);
    cache.age(_url);
    final offline = TileLoader(MockClient((_) async => throw http.ClientException('offline')), cache: cache);
    expect((await offline.load(_url))!.width, 8);
    expect(await TileLoader(server((_) => http.Response('', 503)), cache: cache).load(_url), isNotNull);
    expect(await offline.load('$_url?other'), isNull);
  });

  test('a refusal is not kept, and a broken cache does not stop the picture', () async {
    final cache = _MemoryCache();
    expect(await TileLoader(server((_) => http.Response('no', 403)), cache: cache).load(_url), isNull);
    expect(cache.tiles, isEmpty);
    final broken = TileLoader(
      server((_) => http.Response.bytes(png, 200, headers: _fresh)),
      cache: _MemoryCache(broken: true),
    );
    expect(await broken.load(_url), isNotNull);
  });

  test('works on the files of the real cache of the maps', () async {
    final dir = await Directory.systemTemp.createTemp('tiles');
    final cache = BuiltInMapCachingProvider.getOrCreateInstance(cacheDirectory: dir.path);
    // Old at once: the second load must ask, and only with the etag.
    const old = {'etag': '"a"', 'cache-control': 'max-age=0', 'age': '1'};
    final loader = TileLoader(
      server(
        (r) => r.headers.containsKey('If-None-Match')
            ? http.Response('', 304, headers: _fresh)
            : http.Response.bytes(png, 200, headers: old),
      ),
      cache: cache,
    );
    Future<void> until(Future<bool> Function() done) async {
      // The cache writes in an isolate of its own, which is slow to start while the whole suite runs.
      // A file read while it is still being written is a failure to read, and not yet done.
      Future<bool> ready() async {
        try {
          return await done();
        } on CachedMapTileReadFailure {
          return false;
        }
      }

      for (var i = 0; i < 600; i++) {
        if (await ready()) return;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      fail('the cache never finished writing');
    }

    await loader.load(_url);
    await until(() async => await cache.getTile(_url) != null);
    expect((await loader.load(_url))!.width, 8);
    expect(asked.last.headers['If-None-Match'], '"a"');
    await until(() async => !(await cache.getTile(_url))!.metadata.isStale);
    expect((await loader.load(_url))!.width, 8);
    expect(asked, hasLength(2));
    await cache.destroy(deleteCache: true);
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the puzzle asks once for the tiles of its board, and not again for the same board', () async {
    final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
    final board = buildBoard(units, const PuzzleSpec(kind: 'regions', look: 'map', base: 'topo', seed: 1));
    final cache = _MemoryCache();
    final client = server((_) => http.Response.bytes(png, 200, headers: _fresh));
    expect((await puzzleArt(board, client: client, cache: cache)).$2, isTrue);
    final first = asked.length;
    expect(first, inInclusiveRange(4, 40));
    expect(asked.map((r) => r.url).toSet(), hasLength(first));
    expect((await puzzleArt(board, client: client, cache: cache)).$2, isTrue);
    expect(asked, hasLength(first));
  });

  test('a server that never answers: the puzzle goes on in plain colours, an old copy is used', () async {
    final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
    final board = buildBoard(units, const PuzzleSpec(kind: 'regions', look: 'map', base: 'topo', seed: 1));
    const wait = Duration(milliseconds: 200);
    final mute = MockClient((r) {
      asked.add(r);
      return Completer<http.Response>().future;
    });
    final clock = Stopwatch()..start();
    expect((await puzzleArt(board, client: mute, cache: _MemoryCache(), wait: wait)).$2, isFalse);
    expect(clock.elapsed, lessThan(wait * 10));
    expect(asked, hasLength(6)); // not the whole board

    final cache = _MemoryCache();
    await TileLoader(server((_) => http.Response.bytes(png, 200, headers: _fresh)), cache: cache).load(_url);
    cache.age(_url);
    expect((await TileLoader(mute, cache: cache, wait: wait).load(_url))!.width, 8);
  });

  test('a slow server that does answer is waited for', () async {
    final slow = MockClient((r) async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      return http.Response.bytes(png, 200, headers: _fresh);
    });
    expect(await TileLoader(slow, cache: _MemoryCache(), wait: const Duration(seconds: 1)).load(_url), isNotNull);
  });

  test('a map view shows its old copy when the server fails, and asks again the next time', () async {
    final cache = _MemoryCache();
    await TileLoader(server((_) => http.Response.bytes(png, 200, headers: _fresh)), cache: cache).load(_url);
    cache.age(_url);
    http.Client? now;
    final client = OldCopyClient(
      MockClient(
        (r) async => http.Response.fromStream(await now!.send(http.Request('GET', r.url)..headers.addAll(r.headers))),
      ),
      wait: const Duration(milliseconds: 200),
    );
    // The tile as the map view loads it: its width, or null when the view would stay empty.
    Future<int?> shown(String url) {
      imageCache
        ..clear()
        ..clearLiveImages();
      final done = Completer<int?>();
      NetworkTileProvider(httpClient: client, cachingProvider: cache)
          .getImageWithCancelLoadingSupport(
            const TileCoordinates(79, 47, 7),
            TileLayer(urlTemplate: url, userAgentPackageName: 'test'),
            Completer<void>().future,
          )
          .resolve(ImageConfiguration.empty)
          .addListener(
            ImageStreamListener((image, _) => done.complete(image.image.width), onError: (_, _) => done.complete(null)),
          );
      return done.future;
    }

    for (final failing in [
      MockClient((_) async => throw http.ClientException('offline')),
      MockClient((_) => Completer<http.Response>().future),
      MockClient((_) async => http.Response('', 500)),
    ]) {
      now = failing;
      expect(await shown(_url), 8);
      expect(cache.tiles[_url]!.metadata.isStale, isTrue);
      expect(cache.tiles[_url]!.metadata.etag, '"a"');
    }
    now = MockClient((_) async => throw http.ClientException('offline'));
    expect(await shown('$_url?other'), isNull);
    final bigger = await _png(16);
    now = server((_) => http.Response.bytes(bigger, 200, headers: _fresh));
    expect(await shown(_url), 16);
    expect(asked.last.headers['If-None-Match'], '"a"');
  });
}

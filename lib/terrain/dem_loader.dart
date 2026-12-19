import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../api.dart';
import '../connection.dart';
import 'area_store.dart';
import 'elevation.dart';
import 'watershed.dart';

/// Why an area could not be loaded. [key] is a translation key.
class DemError implements Exception {
  final String key;
  final String detail;
  DemError(this.key, [this.detail = '']);
  @override
  String toString() => detail.isEmpty ? key : '$key: $detail';
}

/// Loads the terrain areas served at /areas/* (worker/src/areas.ts).
///
/// The grid is sent gzip-compressed with Content-Encoding: gzip; the browser, and dart:io on Android,
/// undo that, so the bytes received are the raw grid. Its size and sha256 are checked against area.json
/// before use. Loaded grids are kept for the life of the loader. Each checked file is also kept on the device
/// ([AreaStore]) and read from there the next time, so an area loaded once opens without internet; on the web the
/// service worker keeps the files instead.
class DemLoader {
  final http.Client _client;
  final String _base;
  final Duration timeout;

  /// Null: nothing kept (the web). Its failures, such as a full disk, are ignored: the server is asked instead.
  final AreaStore? _store;
  final _grids = <String, Future<ElevationGrid>>{};
  final _flows = <String, Future<FlowGrid>>{};

  DemLoader({http.Client? client, String? base, this.timeout = const Duration(seconds: 30), AreaStore? store})
    : _client = client ?? http.Client(),
      _base = base ?? publicUrl,
      _store = store ?? defaultAreaStore();

  static const _catalogPath = 'areas/catalog.json';

  /// The list of areas: from the server when it can be reached, and kept; otherwise (no connection, or a page that
  /// is not the list, such as a Wi-Fi sign-in page) the kept one. Then the kept files are tidied ([_prune]).
  Future<List<AreaSummary>> catalog() async {
    final Uint8List body;
    final List<AreaSummary> areas;
    try {
      body = await _get(_catalogPath);
      areas = _parseCatalog(body);
    } on DemError {
      final kept = await _read(_catalogPath);
      if (kept == null) rethrow;
      return _parseCatalog(kept);
    }
    await _write(_catalogPath, body);
    await _quietly(() => _prune({for (final a in areas) a.id: a.version}));
    return areas;
  }

  /// Keeps, of each area in the list, its version, any newer one (the list may be a cached copy) and the newest
  /// one before it (a session made earlier may use it); removes areas no longer listed and files cut short by a
  /// write that never finished. Folders the app didn't make are left alone.
  Future<void> _prune(Map<String, int> latest) async {
    final store = _store!;
    for (final name in await store.list('areas')) {
      if (_leftover(name)) {
        await store.delete('areas/$name');
      } else if (_idPattern.hasMatch(name) && !latest.containsKey(name)) {
        await store.deleteDir('areas/$name');
      }
    }
    for (final MapEntry(key: id, value: current) in latest.entries) {
      // Only folders named as the app names versions ("01" is not version 1).
      final versions = [for (final name in await store.list('areas/$id')) ?_versionNamed(name)]..sort();
      final older = versions.where((v) => v < current);
      for (final v in versions) {
        if (v < current && v != older.last) {
          await store.deleteDir('areas/$id/$v');
        } else {
          for (final f in await store.list('areas/$id/$v')) {
            if (_leftover(f)) await store.delete('areas/$id/$v/$f');
          }
        }
      }
    }
  }

  static int? _versionNamed(String name) {
    final v = int.tryParse(name);
    return v != null && '$v' == name ? v : null;
  }

  static final _idPattern = RegExp(r'^[a-z0-9-]{1,40}$');

  /// A `<file>.<microseconds>.part` written more than ten minutes ago: a write that never finished. A newer one
  /// may be another loader's, still writing.
  static bool _leftover(String name) {
    final m = RegExp(r'\.(\d+)\.part$').firstMatch(name);
    if (m == null) return false;
    final at = int.tryParse(m.group(1)!) ?? 0;
    return DateTime.now().microsecondsSinceEpoch - at > const Duration(minutes: 10).inMicroseconds;
  }

  static List<AreaSummary> _parseCatalog(Uint8List body) {
    try {
      final j = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
      return [for (final a in j['areas'] as List) AreaSummary.fromJson(a as Map<String, dynamic>)];
    } on Object catch (e) {
      throw DemError('dem_bad_data', '$e');
    }
  }

  /// The areas of [areas] kept on the device with every file their games need, as `id/version`.
  Future<Set<String>> saved(List<AreaSummary> areas) async => {
    for (final a in areas)
      if (await _allKept('areas/${a.id}/${a.version}')) '${a.id}/${a.version}',
  };

  Future<bool> _allKept(String dir) async {
    Future<bool> has(String name) async => await _quietly(() => _store!.exists('$dir/$name')) ?? false;
    if (!await has('area.json') || !await has('dem.u16')) return false;
    return await has(_noFlow) || (await has('watershed.json') && await has('flow.u8'));
  }

  /// Kept in place of the flow files for an area the server has none for.
  static const _noFlow = 'no-flow';

  /// Bytes still to keep [areas] whole on the device: each missing grid (2 bytes a cell) and flow directions (1
  /// byte), from the areas' descriptions, which are fetched and kept for this. The download itself is compressed,
  /// so smaller. Null if a description can't be read.
  Future<int?> sizeToSave(List<AreaSummary> areas) async {
    final saved = await this.saved(areas);
    var bytes = 0;
    for (final a in areas) {
      if (saved.contains('${a.id}/${a.version}')) continue;
      final dir = 'areas/${a.id}/${a.version}';
      Future<bool> has(String name) async => await _quietly(() => _store!.exists('$dir/$name')) ?? false;
      try {
        final meta = await _meta(a.id, a.version);
        final cells = meta.width * meta.height;
        if (!await has('dem.u16')) bytes += cells * 2;
        if (!await has(_noFlow) && !await has('flow.u8')) bytes += cells;
      } on DemError {
        return null;
      }
    }
    return bytes;
  }

  Future<AreaMeta> _meta(String id, int version) =>
      _verified('areas/$id/$version/area.json', 'areas/$id/$version/area.json', (b) => _readMeta(id, version, b));

  static AreaMeta _readMeta(String id, int version, Uint8List b) {
    final AreaMeta meta;
    try {
      meta = AreaMeta.fromJson(jsonDecode(utf8.decode(b)) as Map<String, dynamic>);
    } on Object catch (e) {
      throw DemError('dem_bad_data', '$e');
    }
    if (meta.id != id || meta.version != version) throw DemError('dem_bad_data', 'area.json is for another area');
    return meta;
  }

  /// Loads and keeps every area of [areas] with its flow directions, telling how many are done (0 first). Asks
  /// [stopped] before each area and before its flow directions; false if it stopped there.
  Future<bool> saveAll(List<AreaSummary> areas, {void Function(int done)? onProgress, bool Function()? stopped}) async {
    onProgress?.call(0);
    for (final (i, a) in areas.indexed) {
      if (stopped?.call() ?? false) return false;
      await load(a.id, a.version);
      if (stopped?.call() ?? false) return false;
      try {
        await loadFlow(a.id, a.version);
      } on DemError catch (e) {
        // An area without flow directions has no watershed game; the grid is enough.
        if (e.key != 'dem_not_found') rethrow;
        await _write('areas/${a.id}/${a.version}/$_noFlow', Uint8List(0));
      }
      onProgress?.call(i + 1);
    }
    return true;
  }

  Future<T?> _quietly<T>(Future<T> Function() action) async {
    if (_store == null) return null;
    try {
      return await action();
    } on Object {
      return null;
    }
  }

  Future<Uint8List?> _read(String path) => _quietly<Uint8List?>(() => _store!.read(path));
  Future<void> _write(String path, Uint8List bytes) => _quietly(() => _store!.write(path, bytes));

  /// One file of an area: the kept copy if it passes [check], else the server's, which is kept once it passes.
  /// A kept copy that fails is removed.
  Future<T> _verified<T>(String remote, String local, T Function(Uint8List bytes) check, {bool useKept = true}) async {
    final kept = useKept ? await _read(local) : null;
    if (kept != null) {
      try {
        return check(kept);
      } on Object {
        await _quietly(() => _store!.delete(local));
      }
    }
    final bytes = await _get(remote);
    final value = check(bytes);
    await _write(local, bytes);
    return value;
  }

  /// One area's grid. Asking again for the same area and version gives the same grid, fetched once;
  /// a failed load is forgotten, so the next call tries again.
  Future<ElevationGrid> load(String id, int version) => _once(_grids, '$id/$version', () => _load(id, version));

  /// One area's flow directions (tool/areas/build_watershed.py), checked against watershed.json's sha256 and
  /// the grid's size; kept like the grids.
  Future<FlowGrid> loadFlow(String id, int version) => _once(_flows, '$id/$version', () => _loadFlow(id, version));

  /// A file checked against its description (area.json → the grid, watershed.json → the flow). If the file fails,
  /// the kept description may be the wrong one (damaged on the device), so both are fetched again once.
  Future<T> _described<D, T>(
    String dir,
    (String, String) described,
    D Function(Uint8List) readDescription,
    (String, String) file,
    T Function(D description, Uint8List bytes) check,
  ) async {
    Future<T> attempt({required bool useKept}) async {
      final d = await _verified('$dir/${described.$1}', '$dir/${described.$2}', readDescription, useKept: useKept);
      return _verified('$dir/${file.$1}', '$dir/${file.$2}', (b) => check(d, b), useKept: useKept);
    }

    try {
      return await attempt(useKept: true);
    } on DemError catch (e) {
      if (e.key != 'dem_bad_data' || _store == null) rethrow;
      return attempt(useKept: false);
    }
  }

  static Future<T> _once<T>(Map<String, Future<T>> cache, String key, Future<T> Function() start) {
    final cached = cache[key];
    if (cached != null) return cached;
    final loading = start();
    cache[key] = loading;
    loading.then(
      (_) {},
      onError: (Object _) {
        if (identical(cache[key], loading)) cache.remove(key);
      },
    );
    return loading;
  }

  Future<FlowGrid> _loadFlow(String id, int version) async {
    final grid = await load(id, version);
    return _described<(String, int), FlowGrid>(
      'areas/$id/$version',
      ('watershed.json', 'watershed.json'),
      (b) {
        try {
          final j = jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
          return (j['sha256'] as String, (j['stream_cells'] as num).toInt());
        } on Object catch (e) {
          throw DemError('dem_bad_data', '$e');
        }
      },
      ('flow.u8.gz', 'flow.u8'),
      (d, bytes) {
        final (sha, streamCells) = d;
        if (bytes.length != grid.width * grid.height) {
          throw DemError('dem_bad_data', 'flow has ${bytes.length} bytes, expected ${grid.width * grid.height}');
        }
        if (sha256.convert(bytes).toString() != sha) throw DemError('dem_bad_data', 'flow sha256 differs');
        return FlowGrid(grid.width, grid.height, bytes, streamCells: streamCells);
      },
    );
  }

  Future<ElevationGrid> _load(String id, int version) async {
    if (!_idPattern.hasMatch(id) || version < 1) throw DemError('dem_bad_data', 'bad area');
    return _described<AreaMeta, ElevationGrid>(
      'areas/$id/$version',
      ('area.json', 'area.json'),
      (b) => _readMeta(id, version, b),
      ('dem.u16.gz', 'dem.u16'),
      (meta, bytes) {
        if (bytes.length != meta.width * meta.height * 2) {
          throw DemError('dem_bad_data', 'grid has ${bytes.length} bytes, expected ${meta.width * meta.height * 2}');
        }
        if (sha256.convert(bytes).toString() != meta.sha256) throw DemError('dem_bad_data', 'grid sha256 differs');
        return ElevationGrid.fromBytes(meta, bytes);
      },
    );
  }

  Future<Uint8List> _get(String path) async {
    final http.Response res;
    try {
      res = await _client.get(Uri.parse('$_base/$path')).timeout(timeout);
    } on TimeoutException {
      Connection.lost();
      throw DemError('dem_offline', 'timeout');
    } on Exception catch (e) {
      Connection.lost();
      throw DemError('dem_offline', '$e');
    }
    // On the web the service worker answers from its cache when the server can't be reached, so an answer here
    // doesn't show the connection is back; the bar's own check does.
    if (!kIsWeb) Connection.reached();
    if (res.statusCode == 404) throw DemError('dem_not_found', path);
    if (res.statusCode != 200) throw DemError('dem_offline', 'HTTP ${res.statusCode}');
    return res.bodyBytes;
  }
}

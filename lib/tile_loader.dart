import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';

/// Single map tiles for a picture drawn outside a map view, by the same rules as the map view.
///
/// The tile servers ask apps to say who they are and to keep tiles as long as the answer's headers allow. A browser
/// does both by itself. Elsewhere this shares flutter_map's cache, so a tile seen in a map isn't asked for again here:
/// a fresh copy needs no request, an old one is checked with If-None-Match, and stays in use when there is no answer.
class TileLoader {
  final http.Client client;
  final MapCachingProvider cache;

  /// How long one answer may take; half of it when there is an old copy to use instead.
  final Duration wait;
  TileLoader(this.client, {MapCachingProvider? cache, this.wait = const Duration(seconds: 10)})
    : cache = cache ?? BuiltInMapCachingProvider.getOrCreateInstance();

  static const _agent = kIsWeb ? <String, String>{} : {'User-Agent': 'GeoClass (ge.qgis.geoclass)'};

  /// A server that keeps silent must not hold up the game: after this many requests in a row without an answer, or
  /// three waits in all, only the copies are used.
  static const _silences = 6;
  int _silent = 0;
  final _clock = Stopwatch()..start();

  /// Null when there is neither an answer nor a copy.
  Future<ui.Image?> load(String url) async {
    final kept = await _kept(url);
    if (kept != null && !kept.fresh) {
      final image = await _ask(url, etag: kept.etag, unchanged: kept.image);
      if (image != null && image != kept.image) kept.image.dispose();
      return image ?? kept.image;
    }
    return kept?.image ?? await _ask(url);
  }

  Future<({ui.Image image, bool fresh, String? etag})?> _kept(String url) async {
    if (!cache.isSupported) return null;
    try {
      // Storage that never answers must not hold up the game.
      final tile = await cache.getTile(url).timeout(const Duration(seconds: 2));
      if (tile == null) return null;
      return (image: await _decode(tile.bytes), fresh: !tile.metadata.isStale, etag: tile.metadata.etag);
    } on Object {
      return null; // Unreadable: a new copy replaces it.
    }
  }

  Future<ui.Image?> _ask(String url, {String? etag, ui.Image? unchanged}) async {
    final left = wait * 3 - _clock.elapsed;
    if (_silent >= _silences || left <= Duration.zero) return null;
    final limit = unchanged == null ? wait : wait ~/ 2;
    try {
      final res = await client
          .get(Uri.parse(url), headers: {..._agent, 'If-None-Match': ?etag})
          .timeout(limit < left ? limit : left);
      _silent = 0;
      if (res.statusCode == 304 && unchanged != null) {
        _keep(url, res.headers, null);
        return unchanged;
      }
      if (res.statusCode != 200) return null;
      final image = await _decode(res.bodyBytes);
      _keep(url, res.headers, res.bodyBytes);
      return image;
    } on TimeoutException {
      _silent++;
      return null;
    } on Exception {
      return null;
    }
  }

  /// In the background. Without [bytes] only the dates of the copy change.
  void _keep(String url, Map<String, String> headers, Uint8List? bytes) {
    if (!cache.isSupported) return;
    try {
      final metadata = CachedMapTileMetadata.fromHttpHeaders(headers);
      unawaited(cache.putTile(url: url, metadata: metadata, bytes: bytes).catchError((Object _) {}));
    } on Object {
      // Headers it can't read, or no room: the picture is there all the same.
    }
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}

/// Lets a map view use its old copy of a tile when the server can't be reached. flutter_map asks about an old copy
/// with If-None-Match or If-Modified-Since, and shows nothing when no answer comes. Here that counts as "not changed",
/// with the copy still old, so the next time it is checked again. Requests without a copy pass through as they are.
class OldCopyClient extends http.BaseClient {
  final http.Client inner;
  final Duration wait;
  OldCopyClient(this.inner, {this.wait = const Duration(seconds: 5)});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final etag = request.headers['If-None-Match'], modified = request.headers['If-Modified-Since'];
    if (etag == null && modified == null) return inner.send(request);
    try {
      final res = await inner.send(request).then(http.Response.fromStream).timeout(wait);
      if (res.statusCode < 500 && res.statusCode != 429) {
        return http.StreamedResponse(
          Stream.value(res.bodyBytes),
          res.statusCode,
          contentLength: res.bodyBytes.length,
          request: request,
          headers: res.headers,
        );
      }
    } on http.RequestAbortedException {
      rethrow; // The map has moved on.
    } on Exception {
      // No answer: the copy stays.
    }
    return http.StreamedResponse(
      const Stream.empty(),
      304,
      request: request,
      headers: {'cache-control': 'max-age=0', 'age': '0', 'etag': ?etag, 'last-modified': ?modified},
    );
  }

  @override
  void close() => inner.close();
}

/// One for all map views, kept for the whole run of the app.
final http.Client mapTileClient = OldCopyClient(RetryClient(http.Client()));

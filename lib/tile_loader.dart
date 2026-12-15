import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

/// Single map tiles for a picture drawn outside a map view, by the same rules as the map view.
///
/// The tile servers ask apps to say who they are and to keep tiles as long as the answer's headers allow. A browser
/// does both by itself. Elsewhere this shares flutter_map's cache, so a tile seen in a map isn't asked for again here:
/// a fresh copy needs no request, an old one is checked with If-None-Match, and stays in use when there is no answer.
class TileLoader {
  final http.Client client;
  final MapCachingProvider cache;
  TileLoader(this.client, {MapCachingProvider? cache})
    : cache = cache ?? BuiltInMapCachingProvider.getOrCreateInstance();

  static const _agent = kIsWeb ? <String, String>{} : {'User-Agent': 'GeoClass (ge.qgis.geoclass)'};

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
    try {
      final res = await client.get(Uri.parse(url), headers: {..._agent, 'If-None-Match': ?etag});
      if (res.statusCode == 304 && unchanged != null) {
        _keep(url, res.headers, null);
        return unchanged;
      }
      if (res.statusCode != 200) return null;
      final image = await _decode(res.bodyBytes);
      _keep(url, res.headers, res.bodyBytes);
      return image;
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

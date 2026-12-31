import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// The relief of Georgia without a single name, from assets/features/ge_relief.pack (tool/features/pack_relief.py).
/// It comes with the app: a map with names would tell the answers, and this one needs no internet either.
class ReliefPack {
  static const minZoom = 6, maxZoom = 10;

  final Map<(int, int, int), Uint8List> _tiles;
  const ReliefPack._(this._tiles);

  factory ReliefPack(ByteData data) {
    int at(int i) => data.getUint32(i * 4, Endian.little);
    return ReliefPack._({
      for (var i = 1; i <= at(0) * 5; i += 5)
        (at(i), at(i + 1), at(i + 2)): Uint8List.sublistView(data, at(i + 3), at(i + 3) + at(i + 4)),
    });
  }

  int get length => _tiles.length;
  Uint8List? tile(int z, int x, int y) => _tiles[(z, x, y)];

  static ReliefPack? _loaded;
  static Future<ReliefPack>? _loading;

  /// The pack once it is here, for a map to have it in its first frame.
  static ReliefPack? get loaded => _loaded;
  static Future<ReliefPack> load() => _loading ??= rootBundle
      .load('assets/features/ge_relief.pack')
      .then((d) => _loaded = ReliefPack(d))
      .onError((Object e, StackTrace t) {
        _loading = null; // The next map tries again.
        return Error.throwWithStackTrace(e, t);
      });
}

class ReliefTileProvider extends TileProvider {
  final ReliefPack pack;
  ReliefTileProvider(this.pack);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(pack.tile(coordinates.z, coordinates.x, coordinates.y) ?? TileProvider.transparentImage);
}

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'api.dart' show publicUrl;
import 'georgian_tiles_index.dart';
import 'tile_loader.dart';

/// GeoClass's own map of Georgia, with Georgian names, drawn over the live map (tool/tiles, worker/src/tiles.ts).
///
/// The live map writes names as they are used on the spot, in places not in Georgian, and draws a
/// border there. So where the own map covers a tile, the live one isn't even asked for: nothing of it flashes up
/// while the own one loads, or shows when that fails.
const georgianTilesPath = '/tiles/v1/{z}/{x}/{y}.webp';

/// The closest zoom of the own map; closer, its tiles are enlarged. This one is drawn only for the places where the
/// live map would not do, and elsewhere the live map takes over from it.
const georgianMaxZoom = 15;

enum TileCover { none, part, whole }

/// How much of a tile the own map draws.
TileCover georgianCover(int z, int x, int y) {
  // An enlarged tile is a piece of the one it is enlarged from.
  while (z > georgianMaxZoom) {
    (z, x, y) = (z - 1, x >> 1, y >> 1);
  }
  final runs = georgianTileRuns[z]?[y];
  if (runs == null) return TileCover.none;
  for (var i = 0; i < runs.length; i += 3) {
    if (x >= runs[i] && x <= runs[i + 1]) return TileCover.values[runs[i + 2]];
  }
  return TileCover.none;
}

/// The live map with GeoClass's own Georgia in it, each tile as one finished picture: the own one, the live one, or
/// at the border both joined. A tile the own map has a part in stays empty until that part is there.
class GeorgianTileProvider extends NetworkTileProvider {
  GeorgianTileProvider() : super(httpClient: mapTileClient);

  static final _own = TileLayer(urlTemplate: '$publicUrl$georgianTilesPath', maxNativeZoom: georgianMaxZoom);

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    final cover = georgianCover(coordinates.z, coordinates.x, coordinates.y);
    ImageProvider live() => super.getImageWithCancelLoadingSupport(coordinates, options, cancelLoading);
    if (cover == TileCover.none) return live();
    final up = max(0, coordinates.z - georgianMaxZoom);
    final from = TileCoordinates(coordinates.x >> up, coordinates.y >> up, coordinates.z - up);
    if (cover == TileCover.whole && up == 0) {
      return super.getImageWithCancelLoadingSupport(from, _own, cancelLoading);
    }
    final joined = JoinedTile(
      // Several tiles can be pieces of this one, so one of them leaving the screen must not stop it.
      own: super.getImageWithCancelLoadingSupport(from, _own, Completer<void>().future),
      live: cover == TileCover.part ? live() : null,
      up: up,
      column: coordinates.x & ((1 << up) - 1),
      row: coordinates.y & ((1 << up) - 1),
    );
    // A stopped request leaves an empty live part, which must not be shown the next time.
    cancelLoading.then((_) => joined.evict()).ignore();
    return joined;
  }
}

/// A piece of an [own] tile, enlarged when [up] is over 0, and under it a [live] tile where there is one.
@immutable
class JoinedTile extends ImageProvider<JoinedTile> {
  final ImageProvider own;
  final ImageProvider? live;
  final int up, column, row;

  /// How long the own part, once here, waits for the live one before it is shown alone.
  static const patience = Duration(seconds: 4);
  const JoinedTile({required this.own, required this.live, this.up = 0, this.column = 0, this.row = 0});

  @override
  Future<JoinedTile> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(JoinedTile key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_draw());

  Future<ImageInfo> _draw() async {
    // Asked for together; the live one may fail while the own one is still on its way.
    final under = live == null
        ? Future<ImageInfo?>.value()
        : _load(live!).then<ImageInfo?>((i) => i).onError((_, _) => null);
    final ImageInfo over;
    try {
      over = await _load(own);
    } on Object {
      under.then((i) => i?.dispose()).ignore();
      scheduleMicrotask(evict);
      rethrow;
    }
    var late = false;
    final below = await under
        .then((i) {
          if (late) i?.dispose();
          return late ? null : i;
        })
        .timeout(
          patience,
          onTimeout: () {
            late = true;
            return null;
          },
        );
    if (live != null && below == null) scheduleMicrotask(evict);
    const side = 256.0, whole = Rect.fromLTWH(0, 0, side, side);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    Rect all(ui.Image i) => Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
    if (below != null) canvas.drawImageRect(below.image, all(below.image), whole, paint);
    final piece = over.image.width / (1 << up);
    canvas.drawImageRect(over.image, Rect.fromLTWH(column * piece, row * piece, piece, piece), whole, paint);
    final picture = recorder.endRecording();
    try {
      return ImageInfo(image: await picture.toImage(side.toInt(), side.toInt()));
    } finally {
      picture.dispose();
      over.dispose();
      below?.dispose();
    }
  }

  static Future<ImageInfo> _load(ImageProvider provider) {
    final done = Completer<ImageInfo>(), stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (image, _) {
        stream.removeListener(listener);
        done.isCompleted ? image.dispose() : done.complete(image);
      },
      onError: (error, trace) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.completeError(error, trace);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  @override
  bool operator ==(Object other) =>
      other is JoinedTile &&
      other.own == own &&
      other.live == live &&
      other.up == up &&
      other.column == column &&
      other.row == row;

  @override
  int get hashCode => Object.hash(own, live, up, column, row);
}

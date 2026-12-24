import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/georgian_tiles.dart';
import 'package:geoclass/georgian_tiles_index.dart';
import 'package:latlong2/latlong.dart';

(int, int) _tile(double lat, double lon, int z) {
  final n = 1 << z, s = sin(lat * pi / 180);
  return (((lon + 180) / 360 * n).floor(), ((0.5 - log((1 + s) / (1 - s)) / (4 * pi)) * n).floor());
}

TileCover _at(double lat, double lon, int z) {
  final (x, y) = _tile(lat, lon, z);
  return georgianCover(z, x, y);
}

void main() {
  const tskhinvali = (42.2257, 43.97), sokhumi = (43.0031, 41.0197), tbilisi = (41.7, 44.8), paris = (48.85, 2.35);

  test('the towns the live map names in Russian are the own map\'s at every zoom', () {
    for (final (lat, lon) in [tskhinvali, sokhumi, (42.3904, 43.923), (42.1219, 44.4852), (42.6322, 41.7349)]) {
      for (var z = 5; z <= 19; z++) {
        // Further out the tile reaches over the border.
        expect(_at(lat, lon, z), z < 11 ? isNot(TileCover.none) : TileCover.whole, reason: '$lat $lon $z');
      }
    }
  });

  test('the rest of Georgia is the own map\'s up to zoom 14 and the live map\'s closer', () {
    expect(_at(tbilisi.$1, tbilisi.$2, 14), TileCover.whole);
    expect(_at(tbilisi.$1, tbilisi.$2, 15), TileCover.none);
    expect(_at(tbilisi.$1, tbilisi.$2, 18), TileCover.none);
    for (var z = 0; z <= 19; z++) {
      expect(_at(paris.$1, paris.$2, z), TileCover.none);
    }
    expect(_at(tbilisi.$1, tbilisi.$2, 5), TileCover.part);
  });

  test('the list of tiles has every zoom from 5 on, in order and without overlaps', () {
    expect(georgianTileRuns.keys, [for (var z = 5; z <= georgianMaxZoom; z++) z]);
    for (final rows in georgianTileRuns.values) {
      for (final runs in rows.values) {
        var last = -1;
        for (var i = 0; i < runs.length; i += 3) {
          expect(runs[i], greaterThan(last));
          expect(runs[i + 1], greaterThanOrEqualTo(runs[i]));
          expect(runs[i + 2], anyOf(1, 2));
          last = runs[i + 1];
        }
      }
    }
  });

  test('each tile is the live one, the own one, or both joined', () {
    final layer = baseLayers(BaseMap.osm, 1).first as Opacity;
    final tiles = layer.child! as TileLayer;
    ImageProvider ask((double, double) at, int z) {
      final (x, y) = _tile(at.$1, at.$2, z);
      return tiles.tileProvider.getImageWithCancelLoadingSupport(
        TileCoordinates(x, y, z),
        tiles,
        Completer<void>().future,
      );
    }

    expect('${ask(paris, 12)}', contains('NetworkTileImageProvider'));
    expect(ask(tbilisi, 17), isNot(isA<JoinedTile>()));
    expect(ask(tskhinvali, 12), isNot(isA<JoinedTile>()));
    expect(ask(tskhinvali, 12), isNot(ask(tskhinvali, 13)));
    // Closer than the own map goes: a piece of its last zoom, and no live tile at all.
    final close = ask(sokhumi, 17) as JoinedTile;
    final (x, y) = _tile(sokhumi.$1, sokhumi.$2, 17);
    expect((close.live, close.up, close.column, close.row), (null, 2, x & 3, y & 3));
    expect(close.own, ask(sokhumi, 15));
    // Where the tile reaches over the border the live one lies under the own one.
    expect((ask(tskhinvali, 7) as JoinedTile).live, isNotNull);
  });

  Future<List<int>?> pixels(WidgetTester tester, JoinedTile tile, List<(int, int)> at) => tester.runAsync(() async {
    final done = Completer<List<int>>();
    tile
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener((info, _) async {
            final data = (await info.image.toByteData())!;
            done.complete([for (final (x, y) in at) data.getUint32((y * 256 + x) * 4)]);
          }, onError: (e, _) => done.completeError(e)),
        );
    return done.future;
  });

  // A 2 x 2 picture: red, green / blue, nothing.
  Future<Uint8List> corners(WidgetTester tester, List<int> colours) async => (await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(Rect.fromLTWH(128.0 * (i % 2), 128.0 * (i ~/ 2), 128, 128), Paint()..color = Color(colours[i]));
    }
    final image = await recorder.endRecording().toImage(256, 256);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }))!;

  testWidgets('joined: the own part over the live one, and a piece enlarged to a whole tile', (tester) async {
    final own = MemoryImage(await corners(tester, const [0xffff0000, 0xff00ff00, 0xff0000ff, 0x00000000]));
    final live = MemoryImage(await corners(tester, const [0xff111111, 0xff222222, 0xff333333, 0xff444444]));
    expect(await pixels(tester, JoinedTile(own: own, live: live), const [(9, 9), (250, 9), (9, 250), (250, 250)]), [
      0xff0000ff,
      0x00ff00ff,
      0x0000ffff,
      0x444444ff,
    ]);
    final piece = JoinedTile(own: own, live: null, up: 1, column: 1, row: 0);
    expect(await pixels(tester, piece, const [(9, 9), (250, 250)]), [0x00ff00ff, 0x00ff00ff]);
  });

  testWidgets('joined: without the own part nothing is shown, without the live one the own part is', (tester) async {
    final own = MemoryImage(await corners(tester, const [0xffff0000, 0xff00ff00, 0xff0000ff, 0x00000000]));
    final broken = MemoryImage(Uint8List.fromList([1, 2, 3]));
    expect(await pixels(tester, JoinedTile(own: own, live: broken), const [(9, 9), (250, 250)]), [0xff0000ff, 0]);
    Object? failure;
    try {
      await tester.runAsync(() async {
        final done = Completer<void>();
        JoinedTile(own: broken, live: own)
            .resolve(ImageConfiguration.empty)
            .addListener(ImageStreamListener((_, _) => done.complete(), onError: (e, _) => done.completeError(e)));
        try {
          await done.future;
        } on Object catch (e) {
          failure = e;
        }
      });
    } on Object catch (e) {
      failure = e;
    }
    expect(failure, isNotNull);
  });

  testWidgets('OpenTopoMap stays as it is', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(options: const MapOptions(), children: baseLayers(BaseMap.topo, 1)),
      ),
    );
    expect(tester.widget<TileLayer>(find.byType(TileLayer)).urlTemplate, contains('opentopomap'));
  });
}

import 'package:latlong2/latlong.dart';

import '../geo_map.dart';

/// What the map shows: the place, how near, and which base map. A plain value, so that later a link or a teacher's
/// collection can hold it.
class MapView {
  /// Null: the whole of Georgia, fitted to the screen.
  final LatLng? center;
  final double zoom;
  final BaseMap base;

  const MapView({this.center, this.zoom = 7, this.base = BaseMap.osm});

  static const home = MapView();
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'map_credit.dart';

const ermLicence = 'https://www.mapsforeurope.org/licence';

/// The licence's own attribution statement, in its wording: shown once, on the page about the map data.
const ermStatement =
    'This dataset includes Intellectual Property from European National Mapping and Cadastral Authorities and is '
    'licensed on behalf of these by EuroGeographics. Original dataset is available for free at '
    'https://www.mapsforeurope.org. Terms of the licence available at https://www.mapsforeurope.org/licence.';

/// Shown with the line, whenever [StateBorderLayer.showsOn]: the licence asks for it on each use.
const Credit borderCredit = (text: 'Border: © EuroGeographics 2026', url: ermLicence);

List<List<LatLng>> parseStateBorder(String json) => [
  for (final line in (jsonDecode(json) as Map<String, dynamic>)['lines'] as List)
    [for (final p in line as List) LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble())],
];

List<List<LatLng>>? _loaded;
Future<List<List<LatLng>>>? _loading;

/// Georgia's land border, one line for each neighbour. Built by tool/border/build_border.py.
Future<List<List<LatLng>>> loadStateBorder() => _loading ??= _read();

Future<List<List<LatLng>>> _read() async {
  try {
    // Not through the bundle's own cache, which would keep a failure too.
    return _loaded = parseStateBorder(await rootBundle.loadString('assets/ge_border.json', cache: false));
  } catch (_) {
    _loading = null; // The next map tries again.
    rethrow;
  }
}

/// Georgia's state border over the base map, the same in every game. The line is simplified to 100 m, so closer
/// than [maxZoom] it would part from the line the base map draws itself, and it is left out; further out than
/// [minZoom] the country is too small for it. Never takes taps.
class StateBorderLayer extends StatefulWidget {
  static const minZoom = 5.0;
  static const maxZoom = 11.0;
  static final _georgia = LatLngBounds(const LatLng(41.05, 40), const LatLng(43.59, 46.74));

  /// Whether the line is drawn on this view: at these zooms, and with Georgia in sight.
  static bool showsOn(MapCamera camera) =>
      camera.zoom >= minZoom && camera.zoom <= maxZoom && camera.visibleBounds.isOverlapping(_georgia);

  const StateBorderLayer({super.key});
  @override
  State<StateBorderLayer> createState() => _StateBorderLayerState();
}

class _StateBorderLayerState extends State<StateBorderLayer> {
  // Read once for the whole app, so the next map has the line from its first frame.
  @override
  void initState() {
    super.initState();
    if (_loaded == null) _load();
  }

  Future<void> _load() async {
    try {
      await loadStateBorder();
    } on Object {
      return; // The map works without the line.
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lines = _loaded;
    if (lines == null || !StateBorderLayer.showsOn(MapCamera.of(context))) return const SizedBox.shrink();
    return IgnorePointer(
      child: PolylineLayer(
        polylines: [
          for (final line in lines)
            Polyline(
              points: line,
              color: const Color(0xFF7B1FA2),
              strokeWidth: 2.5,
              borderColor: Colors.white,
              borderStrokeWidth: 1.5,
            ),
        ],
      ),
    );
  }
}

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

/// Every map that has a [StateBorderLayer] shows this too: the licence asks for it on each use.
const Credit borderCredit = (text: 'Border: © EuroGeographics 2026', url: ermLicence);

List<List<LatLng>> parseStateBorder(String json) => [
  for (final line in (jsonDecode(json) as Map<String, dynamic>)['lines'] as List)
    [for (final p in line as List) LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble())],
];

Future<List<List<LatLng>>>? _loading;

/// Georgia's land border, one line for each neighbour. Built by tool/border/build_border.py.
Future<List<List<LatLng>>> loadStateBorder() =>
    _loading ??= rootBundle.loadString('assets/ge_border.json').then(parseStateBorder);

/// Georgia's state border over the base map. The line is simplified to 100 m, so closer than [maxZoom] it would
/// part from the line the base map draws itself, and it is left out. Never takes taps.
class StateBorderLayer extends StatefulWidget {
  static const maxZoom = 11.0;
  const StateBorderLayer({super.key});
  @override
  State<StateBorderLayer> createState() => _StateBorderLayerState();
}

class _StateBorderLayerState extends State<StateBorderLayer> {
  final _border = loadStateBorder();

  @override
  Widget build(BuildContext context) {
    if (MapCamera.of(context).zoom > StateBorderLayer.maxZoom) return const SizedBox.shrink();
    return FutureBuilder(
      future: _border,
      builder: (context, snapshot) {
        final lines = snapshot.data;
        if (lines == null) return const SizedBox.shrink();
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
      },
    );
  }
}

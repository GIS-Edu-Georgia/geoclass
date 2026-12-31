import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../state_border.dart';
import '../timelapse/frame_map.dart' show outlineLayer;
import 'peaks.dart';
import 'relief_tiles.dart';

/// The maps a teacher can choose from. Only the first has no names on it.
const mountainMaps = ['plain', 'osm', 'topo'];

final _georgia = LatLngBounds(const LatLng(41.05, 39.95), const LatLng(43.6, 46.75));

/// The map of the mountains game. The credits stand under it, not over it, where they would cover the south.
class MountainMap extends StatefulWidget {
  final S s;
  final String map;
  final List<Widget> layers;
  final ValueChanged<LatLng>? onTap;

  /// What to show at first; the whole country without it.
  final List<LatLng> fit;

  /// The years of the glacier outlines on the map; each is written under it, with who mapped them.
  final Set<String> years;
  const MountainMap({
    super.key,
    required this.s,
    required this.map,
    this.layers = const [],
    this.onTap,
    this.fit = const [],
    this.years = const {},
  });

  @override
  State<MountainMap> createState() => _MountainMapState();
}

class _MountainMapState extends State<MountainMap> {
  // Not in the first frame, when the map does not know its size yet: with pictures that are already in memory
  // flutter_map loads those of the wrong size, and after a slow frame (150 ms) never the right ones.
  ReliefPack? _relief;
  bool _failed = false;

  bool get _plain => widget.map == 'plain';
  BaseMap get _base => widget.map == 'topo' ? BaseMap.topo : BaseMap.osm;

  @override
  void initState() {
    super.initState();
    if (_plain) WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final pack = ReliefPack.loaded ?? await ReliefPack.load();
      if (mounted) setState(() => _relief = pack);
    } on Object {
      if (mounted) setState(() => _failed = true); // The border and the points still make a map.
    }
  }

  @override
  Widget build(BuildContext context) {
    final relief = _relief;
    return Column(
      children: [
        Expanded(
          child: TouchSurface(
            child: FlutterMap(
              options: MapOptions(
                backgroundColor: const Color(0xFFE4E8EA),
                initialCameraFit: CameraFit.bounds(
                  bounds: widget.fit.length < 2 ? _georgia : LatLngBounds.fromPoints(widget.fit),
                  // Room for the names under the places and for the zoom buttons.
                  padding: const EdgeInsets.fromLTRB(40, 28, 56, 44),
                  maxZoom: 10,
                ),
                minZoom: 5.5,
                maxZoom: 14,
                onTap: (_, at) => widget.onTap?.call(at),
                interactionOptions: const InteractionOptions(
                  // A double tap would put two points where the student wanted one.
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate & ~InteractiveFlag.doubleTapZoom,
                ),
              ),
              children: [
                if (!_plain) ...baseLayers(_base, 1) else ...reliefLayers(relief),
                ...widget.layers,
                const Scalebar(alignment: Alignment.bottomLeft, padding: EdgeInsets.all(8)),
                // Above an open keyboard there is no room for them.
                Builder(
                  builder: (context) => MapCamera.of(context).nonRotatedSize.height < 130
                      ? const SizedBox.shrink()
                      : const MapZoom(bottom: 8),
                ),
              ],
            ),
          ),
        ),
        if (_failed) Padding(padding: const EdgeInsets.all(4), child: Text(widget.s['mountains_map_failed'])),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: ConstrainedBox(
            // The largest text would leave no room for the map; then the credits scroll.
            constraints: BoxConstraints(maxHeight: widget.years.isEmpty ? 48 : 84),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  if (widget.years.isNotEmpty)
                    Text(
                      widget.s.f('mountains_outline_year', [(widget.years.toList()..sort()).join(', ')]),
                      key: const Key('mountains_year'),
                      textAlign: TextAlign.center,
                    ),
                  MapCredit([
                    if (widget.years.isNotEmpty) glacierCredit,
                    ...(_plain ? [topoCredits.first] : baseSources[_base]!.credits),
                    borderCredit,
                  ]),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

const Credit glacierCredit = (
  text: 'Glaciers: Tielidze et al. 2021, CC BY 4.0 (simplified)',
  url: 'https://doi.org/10.5281/zenodo.5116329',
);

/// The outlines of glaciers. Whoever shows them gives [MountainMap.years] too.
Widget glacierLayer(Iterable<List<List<LatLng>>> glaciers, {Color colour = const Color(0xFF0277BD)}) => PolygonLayer(
  polygons: [
    for (final rings in glaciers)
      for (final ring in rings)
        Polygon(points: ring, color: colour.withValues(alpha: 0.35), borderColor: colour, borderStrokeWidth: 2),
  ],
);

/// The lines of ranges; [chosen] is the one whose number is pressed, since near lines may meet.
Widget rangeLayer(
  Iterable<List<List<LatLng>>> ranges, {
  List<List<LatLng>>? chosen,
  Color colour = const Color(0xFF9C2F00),
}) => PolylineLayer(
  polylines: [
    for (final lines in ranges)
      for (final line in lines)
        Polyline(
          points: line,
          color: colour,
          strokeWidth: identical(lines, chosen) ? 7 : 4,
          borderColor: identical(lines, chosen) ? const Color(0xFFFFC107) : Colors.white,
          borderStrokeWidth: identical(lines, chosen) ? 3 : 1.5,
        ),
  ],
);

/// What a student drew: an area for a glacier, a line for a range.
Widget drawnLayer(PlaceKind kind, List<LatLng> points, Color colour) => kind == PlaceKind.range
    ? PolylineLayer(
        polylines: [Polyline(points: points, color: colour, strokeWidth: 3)],
      )
    : outlineLayer([points], colour);

/// The sign of a named place on a result.
IconData signOf(Peak p) => signOfKind(p.kind);
IconData signOfKind(PlaceKind kind) => switch (kind) {
  PlaceKind.peak => Icons.landscape,
  PlaceKind.glacier => Icons.ac_unit,
  PlaceKind.range => Icons.timeline,
};

/// The colours of right and wrong on the light map, the same in the dark theme; a sign always stands beside them.
const mountainRight = Color(0xFF1B7F3B), mountainWrong = Color(0xFFB3261E), mountainOpen = Color(0xFF1F4E79);

/// A place on the map: a round sign exactly on it, and under it a name when there is one. Only the sign is pressed,
/// so a long name doesn't cover its neighbour.
Marker mountainMarker({
  required LatLng at,
  String sign = '',
  IconData? icon,
  required Color colour,
  String? name,
  Key? key,
  String? label,
  bool chosen = false,
  VoidCallback? onTap,
  Widget Function(Widget)? wrap,
}) {
  const width = 150.0, height = 120.0, touch = 44.0;
  final circle = Semantics(
    label: label,
    button: onTap != null,
    selected: chosen,
    excludeSemantics: label != null,
    onTap: onTap,
    child: GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: touch,
        height: touch,
        child: Center(
          child: Container(
            width: chosen ? 38 : 30,
            height: chosen ? 38 : 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colour,
              shape: BoxShape.circle,
              border: Border.all(color: chosen ? const Color(0xFFFFC107) : Colors.white, width: chosen ? 4 : 2),
              boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black45)],
            ),
            // A tick or a triangle as an icon: the app's fonts have no such letters.
            child: icon != null
                ? Icon(icon, color: Colors.white, size: 20)
                : Text(
                    sign,
                    textScaler: TextScaler.noScaling, // It has to fit into the circle.
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, height: 1),
                  ),
          ),
        ),
      ),
    ),
  );
  return Marker(
    point: at,
    width: width,
    height: height,
    child: Stack(
      children: [
        Positioned(left: (width - touch) / 2, top: (height - touch) / 2, child: wrap == null ? circle : wrap(circle)),
        if (name != null)
          Positioned(
            left: 0,
            right: 0,
            top: height / 2 + 18,
            child: IgnorePointer(
              child: ExcludeSemantics(
                excluding: label != null,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

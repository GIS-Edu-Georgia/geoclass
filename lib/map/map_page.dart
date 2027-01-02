import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../places.dart';
import '../state_border.dart';
import 'map_top.dart';
import 'map_view.dart';

final _georgia = LatLngBounds(const LatLng(41.05, 39.95), const LatLng(43.6, 46.75));

/// The map by itself at `#/map`, for anyone: no game, key or session. Places are looked up in the list that comes
/// with the app, so what is typed goes nowhere. Sessions don't lead here (test/map_page_test.dart): students would
/// look up the answers.
class MapPage extends StatefulWidget {
  final S s;
  final MapView view;
  final Future<PlaceIndex> Function() places;
  const MapPage({super.key, required this.s, this.view = MapView.home, this.places = PlaceIndex.load});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final _map = MapController();
  late BaseMap _base = widget.view.base;
  Place? _place;

  S get s => widget.s;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _show(Place? place) {
    setState(() => _place = place);
    if (place != null) _map.move(LatLng(place.lat, place.lon), 11);
  }

  /// Below the search box and the two maps, which lie over the top of the map, and clear of the buttons at the right.
  CameraFit _fit(BuildContext context) => CameraFit.bounds(
    bounds: _georgia,
    padding: MapTop.narrow(context)
        ? const EdgeInsets.fromLTRB(8, 124, 8, 16)
        : const EdgeInsets.fromLTRB(16, 124, 64, 16),
  );

  void _reset() {
    final center = widget.view.center;
    if (center == null) {
      _map.fitCamera(_fit(context));
    } else {
      _map.move(center, widget.view.zoom);
    }
  }

  Widget _flutterMap(BuildContext context) {
    final center = widget.view.center, place = _place;
    final scheme = Theme.of(context).colorScheme;
    return TouchSurface(
      child: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: center ?? _georgia.center,
          initialZoom: widget.view.zoom,
          initialCameraFit: center == null ? _fit(context) : null,
          minZoom: 2,
          maxZoom: 19,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        ),
        children: [
          ...baseLayers(_base, 1),
          if (place != null)
            MarkerLayer(
              markers: [
                Marker(
                  key: const Key('map_place'),
                  point: LatLng(place.lat, place.lon),
                  width: 44,
                  height: 44,
                  alignment: Alignment.topCenter,
                  child: Semantics(
                    label: place.label(s.lang),
                    child: Icon(
                      Icons.location_on,
                      size: 44,
                      // The map is light in the dark theme too.
                      color: const Color(0xFFB3261E),
                      shadows: const [Shadow(color: Colors.white, blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ),
          const Scalebar(alignment: Alignment.bottomLeft, padding: EdgeInsets.all(8)),
          const MapZoom(bottom: 8),
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              // Above the zoom buttons.
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 112),
              child: Material(
                color: scheme.surface.withValues(alpha: 0.9),
                elevation: 2,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  key: const Key('map_reset'),
                  tooltip: s['map_reset'],
                  icon: const Icon(Icons.home_outlined),
                  onPressed: _reset,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      // Opened by its address, there is no page to go back to.
      leading: Navigator.of(context).canPop()
          ? null
          : IconButton(
              key: const Key('map_to_home'),
              tooltip: s['app_title'],
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).pushReplacementNamed('/'),
            ),
      title: Text(s['map']),
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _flutterMap(context)),
                Positioned.fill(
                  child: MapTop(
                    s: s,
                    base: _base,
                    onBase: (b) => setState(() => _base = b),
                    onPlace: _show,
                    places: widget.places,
                  ),
                ),
              ],
            ),
          ),
          // Under the map and not over it, as in the games: with large text it would cover the buttons.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: ConstrainedBox(
              // The largest text would leave no room for the map; then the credits scroll.
              constraints: const BoxConstraints(maxHeight: 72),
              child: SingleChildScrollView(child: MapCredit([...baseSources[_base]!.credits, borderCredit])),
            ),
          ),
        ],
      ),
    ),
  );
}

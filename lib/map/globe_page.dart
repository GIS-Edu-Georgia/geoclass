import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../places.dart';
import '../state_border.dart';
import 'globe_view.dart';
import 'map_top.dart';

/// The globe by itself at `#/globe`, for anyone: the same two maps and the same search as on the map page. Like the
/// map, it is not offered inside a session, where students would look up the answers.
class GlobePage extends StatefulWidget {
  final S s;
  final Future<PlaceIndex> Function() places;
  final TileSource tile;
  const GlobePage({super.key, required this.s, this.places = PlaceIndex.load, this.tile = baseTile});
  @override
  State<GlobePage> createState() => _GlobePageState();
}

class _GlobePageState extends State<GlobePage> {
  final _globe = GlobalKey<GlobeViewState>();
  BaseMap _base = BaseMap.osm;
  Place? _place;

  S get s => widget.s;

  void _show(Place? place) {
    setState(() => _place = place);
    // The country around it, not only the town: on a globe one looks for where in the world it is.
    if (place != null) _globe.currentState?.show(LatLng(place.lat, place.lon), 6);
  }

  Widget _button(String key, IconData icon, VoidCallback onPressed) =>
      IconButton(key: Key('globe_$key'), tooltip: s[key], icon: Icon(icon), onPressed: onPressed);

  @override
  Widget build(BuildContext context) {
    final place = _place;
    return Scaffold(
      appBar: AppBar(
        // Opened by its address, there is no page to go back to.
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                key: const Key('globe_to_home'),
                tooltip: s['app_title'],
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pushReplacementNamed('/'),
              ),
        title: Text(s['globe']),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GlobeView(
                      key: _globe,
                      base: _base,
                      label: '${s['globe']}. ${s['globe_hint']}',
                      pin: place == null ? null : LatLng(place.lat, place.lon),
                      tile: widget.tile,
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Material(
                      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
                      elevation: 2,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _button('map_reset', Icons.home_outlined, () => _globe.currentState?.reset()),
                          _button('zoom_in', Icons.add, () => _globe.currentState?.zoomBy(2)),
                          _button('zoom_out', Icons.remove, () => _globe.currentState?.zoomBy(0.5)),
                        ],
                      ),
                    ),
                  ),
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: ConstrainedBox(
                // The largest text would leave no room for the globe; then the credits scroll.
                constraints: const BoxConstraints(maxHeight: 72),
                child: SingleChildScrollView(child: MapCredit([...baseSources[_base]!.credits, borderCredit])),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

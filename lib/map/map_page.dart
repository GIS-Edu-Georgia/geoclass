import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../places.dart';
import '../state_border.dart';
import 'globe.dart';
import 'globe_view.dart';
import 'map_top.dart';
import 'map_view.dart';

final _georgia = LatLngBounds(const LatLng(41.05, 39.95), const LatLng(43.6, 46.75));

/// The map and the globe by themselves at `#/map` and `#/globe`, for anyone: no game, key or session. They are one page:
/// the switch at the top goes from one to the other, and so does zooming, the map out as far as it goes and the globe
/// in to where it looks flat. The place found and the base map are the same on both. Places are looked up in the list that comes
/// with the app, so what is typed goes nowhere. Sessions don't lead here (test/map_page_test.dart): students would
/// look up the answers.
class MapPage extends StatefulWidget {
  final S s;
  final MapView view;
  final Future<PlaceIndex> Function() places;

  /// Starts as the globe.
  final bool globe;

  /// Where the globe's tiles come from.
  final TileSource tile;
  const MapPage({
    super.key,
    required this.s,
    this.view = MapView.home,
    this.places = PlaceIndex.load,
    this.globe = false,
    this.tile = baseTile,
  });

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  /// The furthest the map zooms out; there the globe takes over.
  static const _furthest = 2.0;

  /// The nearest the globe zooms in; what is seen is as good as flat, and the map takes over.
  static const _nearest = 6.5;

  MapController _map = MapController();
  final _globe = GlobalKey<GlobeViewState>();
  late bool _round = widget.globe;

  /// Where the map starts; null for the first view.
  ({LatLng at, double zoom})? _from;

  /// Where the globe starts.
  LatLng _facing = GlobeView.home;

  /// Fingers on the map: it must not be taken away from under them.
  int _touches = 0;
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
    if (place == null) return;
    final at = LatLng(place.lat, place.lon);
    // On the globe the country around it, not only the town: one looks for where in the world it is.
    _round ? _globe.currentState?.show(at, 6) : _map.move(at, 11);
  }

  void _toGlobe() {
    if (_round) return;
    final camera = _map.camera;
    setState(() {
      _from = (at: camera.center, zoom: max(camera.zoom, _furthest + 1));
      _facing = camera.center;
      _touches = 0;
      _round = true;
    });
  }

  /// To where the globe is; but when it has not been moved, back to what the map showed before.
  void _toMap() {
    final globe = _globe.currentState;
    if (!_round || globe == null) return;
    final c = globe.camera;
    if (globe.whole && c.centre == GlobeView.home) {
      _from = null;
    } else if (!globe.whole || c.centre != _start) {
      _from = (
        at: LatLng(c.centre.latitude.clamp(-85.0, 85.0), c.centre.longitude),
        zoom: c.zoom.clamp(_furthest + 1, 17.0),
      );
    }
    final old = _map;
    setState(() {
      // A new one: the old still has the camera of the map that was taken away.
      _map = MapController();
      _round = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  LatLng get _start => LatLng(_facing.latitude.clamp(-50.0, 50.0), _facing.longitude);

  void _globeMoved(GlobeCamera c) {
    if (c.zoom >= _nearest) _toMap();
  }

  void _mapMoved() {
    if (_round || _touches > 0 || _map.camera.zoom > _furthest + 0.01) return;
    // Not while the map is still telling of its move.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _touches == 0) _toGlobe();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _lifted(PointerEvent _) {
    _touches = max(0, _touches - 1);
    _mapMoved();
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
    final center = _from?.at ?? widget.view.center, place = _place;
    final scheme = Theme.of(context).colorScheme;
    return TouchSurface(
      child: FlutterMap(
        key: ObjectKey(_map),
        mapController: _map,
        options: MapOptions(
          initialCenter: center ?? _georgia.center,
          initialZoom: _from?.zoom ?? widget.view.zoom,
          initialCameraFit: center == null ? _fit(context) : null,
          minZoom: _furthest,
          maxZoom: 19,
          onPositionChanged: (_, _) => _mapMoved(),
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

  Widget _globeView(BuildContext context) {
    final place = _place;
    Widget button(String key, IconData icon, VoidCallback onPressed) =>
        IconButton(key: Key('globe_$key'), tooltip: s[key], icon: Icon(icon), onPressed: onPressed);
    return Stack(
      children: [
        Positioned.fill(
          child: GlobeView(
            key: _globe,
            base: _base,
            label: '${s['globe']}. ${s['globe_hint']}',
            pin: place == null ? null : LatLng(place.lat, place.lon),
            start: _facing,
            onMoved: _globeMoved,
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
                button('map_reset', Icons.home_outlined, () => _globe.currentState?.reset()),
                button('zoom_in', Icons.add, () => _globe.currentState?.zoomBy(2)),
                button('zoom_out', Icons.remove, () => _globe.currentState?.zoomBy(0.5)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// In place of the page's title, so that it takes nothing from the map.
  Widget _switch() => MediaQuery.withClampedTextScaling(
    // The bar has one line; the largest text would need two.
    maxScaleFactor: 1.2,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Segments<bool>(
        showSelectedIcon: false,
        segments: [
          for (final round in const [false, true])
            ButtonSegment(
              value: round,
              label: Text(s[round ? 'globe' : 'map'], key: Key(round ? 'as_globe' : 'as_map')),
            ),
        ],
        selected: {_round},
        onSelectionChanged: (v) => v.single ? _toGlobe() : _toMap(),
      ),
    ),
  );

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
      title: _switch(),
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: _round
                      ? _globeView(context)
                      : Listener(
                          onPointerDown: (_) => _touches++,
                          onPointerUp: _lifted,
                          onPointerCancel: _lifted,
                          child: _flutterMap(context),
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

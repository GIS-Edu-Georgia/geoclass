import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../places.dart';
import '../state_border.dart';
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
  final _search = TextEditingController();
  late BaseMap _base = widget.view.base;
  PlaceIndex? _index;
  List<Place> _found = const [];
  Place? _place;

  /// Said under the search box: a translation key.
  String? _note;

  S get s => widget.s;

  @override
  void dispose() {
    _map.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _look(String query) async {
    var found = const <Place>[];
    String? note;
    if (query.trim().length >= 2) {
      try {
        found = _nearFirst((_index ??= await widget.places()).search(query, limit: 200), query);
        if (found.isEmpty) note = 'map_not_found';
      } on Object {
        note = 'map_search_failed';
      }
    }
    if (!mounted || _search.text != query) return;
    setState(() {
      _found = found;
      _note = note;
    });
  }

  /// The list goes by the number of people, so a foreign city would hide a Georgian one with a name that begins alike.
  static List<Place> _nearFirst(List<Place> found, String query) {
    final q = normalize(query);
    int rank(Place p) => (normalize(p.name).startsWith(q) || p.ka.startsWith(q) ? 0 : 2) + (p.country == 'GE' ? 0 : 1);
    return [for (var r = 0; r < 4; r++) ...found.where((p) => rank(p) == r)].take(8).toList();
  }

  void _go(Place place) {
    FocusScope.of(context).unfocus();
    setState(() {
      _place = place;
      _search.text = place.label(s.lang);
      _found = const [];
      _note = null;
    });
    _map.move(LatLng(place.lat, place.lon), 11);
  }

  void _clear() => setState(() {
    _search.clear();
    _found = const [];
    _place = null;
    _note = null;
  });

  static bool _narrow(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

  /// Below the search box and the two maps, which lie over the top of the map, and clear of the buttons at the right.
  CameraFit _fit(BuildContext context) => CameraFit.bounds(
    bounds: _georgia,
    padding: _narrow(context) ? const EdgeInsets.fromLTRB(8, 124, 8, 16) : const EdgeInsets.fromLTRB(16, 124, 64, 16),
  );

  void _reset() {
    final center = widget.view.center;
    if (center == null) {
      _map.fitCamera(_fit(context));
    } else {
      _map.move(center, widget.view.zoom);
    }
  }

  Widget _searchBox(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('map_search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: s['search_place'],
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    key: const Key('map_clear'),
                    tooltip: s['map_clear'],
                    icon: const Icon(Icons.close),
                    onPressed: _clear,
                  ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onChanged: (query) {
            setState(() {}); // For the cross.
            _look(query);
          },
          onSubmitted: (_) {
            if (_found.isNotEmpty) _go(_found.first);
          },
        ),
        if (_note case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Live(child: Text(s[note])),
          ),
        if (_found.isNotEmpty)
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final p in _found)
                  ListTile(
                    dense: true,
                    title: Text(p.label(s.lang)),
                    subtitle: Text(_index?.countryName(p.country, s.lang) ?? p.country),
                    onTap: () => _go(p),
                  ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _baseChoice(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: 2,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Segments<BaseMap>(
      showSelectedIcon: false,
      segments: [
        for (final base in const [BaseMap.osm, BaseMap.topo])
          ButtonSegment(
            value: base,
            label: Text(s['map_${base.name}'], key: Key('map_${base.name}')),
          ),
      ],
      selected: {_base},
      onSelectionChanged: (v) => setState(() => _base = v.single),
    ),
  );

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
                  // The buttons at the right stay free, except on a phone held upright, where they are lower down.
                  right: _narrow(context) ? 0 : 64,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(child: _searchBox(context)),
                            if (_found.isEmpty) ...[const SizedBox(height: 8), _baseChoice(context)],
                          ],
                        ),
                      ),
                    ),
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

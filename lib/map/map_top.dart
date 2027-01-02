import 'package:flutter/material.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../places.dart';

/// Over the top of the map and of the globe: the search for a place and the choice of the base map. Places are looked
/// up in the list that comes with the app, so what is typed goes nowhere.
class MapTop extends StatefulWidget {
  final S s;
  final BaseMap base;
  final ValueChanged<BaseMap> onBase;

  /// The place chosen from the list; null when the search is cleared.
  final ValueChanged<Place?> onPlace;
  final Future<PlaceIndex> Function() places;
  const MapTop({
    super.key,
    required this.s,
    required this.base,
    required this.onBase,
    required this.onPlace,
    required this.places,
  });

  static bool narrow(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

  @override
  State<MapTop> createState() => _MapTopState();
}

class _MapTopState extends State<MapTop> {
  final _search = TextEditingController();
  PlaceIndex? _index;
  List<Place> _found = const [];

  /// Said under the search box: a translation key.
  String? _note;

  S get s => widget.s;

  @override
  void dispose() {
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
      _search.text = place.label(s.lang);
      _found = const [];
      _note = null;
    });
    widget.onPlace(place);
  }

  void _clear() {
    setState(() {
      _search.clear();
      _found = const [];
      _note = null;
    });
    widget.onPlace(null);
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
      selected: {widget.base},
      onSelectionChanged: (v) => widget.onBase(v.single),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    // The buttons at the right stay free, except on a phone held upright, where they are lower down.
    padding: EdgeInsets.only(right: MapTop.narrow(context) ? 0 : 64),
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
  );
}

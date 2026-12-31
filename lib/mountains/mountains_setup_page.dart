import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../puzzle.dart' show GeoUnit, loadGeoUnits;
import 'mountain_map.dart';
import 'peaks.dart';

const minMatch = 3, maxMountains = 20;

/// The teacher sets up a session: which of the two games, which summits, and how strict it is.
class MountainsSetupPage extends StatefulWidget {
  final S s;
  final String lang;
  final Future<List<Peak>> Function() loadPeaksOf;
  final Future<List<GeoUnit>> Function() loadRegions;
  final Random? random;
  const MountainsSetupPage({
    super.key,
    required this.s,
    required this.lang,
    this.loadPeaksOf = loadPeaks,
    this.loadRegions = MountainsSetupPage._regions,
    this.random,
  });

  static Future<List<GeoUnit>> _regions() async => (await loadGeoUnits()).regions;

  @override
  State<MountainsSetupPage> createState() => _MountainsSetupPageState();
}

class _MountainsSetupPageState extends State<MountainsSetupPage> {
  late final _random = widget.random ?? Random();
  List<Peak>? _all;
  List<GeoUnit> _regions = const [];
  bool _failed = false;

  bool _match = true, _drag = true, _show = true, _typos = false;
  String? _region;
  int _pool = 1, _count = 10, _marks = 5;
  String _near = 'normal', _map = 'plain';
  List<Peak> _chosen = const [];

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final (peaks, regions) = await (widget.loadPeaksOf(), widget.loadRegions()).wait;
      if (!mounted) return;
      setState(() {
        _all = peaks;
        // Not a region with two summits: neither game can be made of it.
        _regions = [
          for (final r in regions)
            if (namesIn(peaksIn(peaks, r.id, 3)) >= minMatch) r,
        ];
        _pick();
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<Peak> get _from => peaksIn(_all!, _region, _pool);
  int get _inRegion => peaksIn(_all!, _region, 3).length;

  void _pick() => _chosen = pickPeaks(_from, _count, _random);

  Future<void> _choose() async {
    final chosen = await Navigator.of(context).push<List<Peak>>(
      MaterialPageRoute(
        builder: (_) => PeakPicker(s: s, lang: widget.lang, peaks: peaksIn(_all!, _region, 3), chosen: _chosen),
      ),
    );
    if (chosen != null && mounted) setState(() => _chosen = chosen);
  }

  void _create() => Navigator.pop(context, {
    'mountains': {
      'mode': _match ? 'match' : 'recall',
      'map': _map,
      'show': _show,
      if (_match) ...{
        'drag': _drag,
        'peaks': [for (final p in _chosen) p.id],
      } else ...{
        'region': _region,
        'count': _marks,
        'level': _near,
        'typos': _typos,
      },
    },
  });

  Widget _title(String key) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(header: true, child: Text(s[key], style: Theme.of(context).textTheme.titleMedium)),
  );

  Widget _chips<T>(String part, Map<T, String> all, T chosen, void Function(T) choose, {bool Function(T)? allowed}) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(:key, :value) in all.entries)
            ChoiceChip(
              key: Key('mountains_${part}_$key'),
              label: Text(value),
              selected: key == chosen,
              onSelected: allowed == null || allowed(key) ? (_) => setState(() => choose(key)) : null,
            ),
        ],
      );

  Widget _switch(String key, bool value, void Function(bool) set) => SwitchListTile(
    key: Key('mountains_$key'),
    contentPadding: EdgeInsets.zero,
    title: Text(s['mountains_$key']),
    subtitle: Text(s['mountains_${key}_hint']),
    value: value,
    onChanged: (v) => setState(() => set(v)),
  );

  Widget _regionChoice() => Named(
    s['mountains_region'],
    child: DropdownButton<String?>(
      key: const Key('mountains_region'),
      isExpanded: true,
      itemHeight: null, // as high as its text needs
      value: _region,
      items: [
        DropdownMenuItem(value: null, child: Text(s['mountains_all_georgia'])),
        for (final r in _regions) DropdownMenuItem(value: r.id, child: Text(r.name(widget.lang))),
      ],
      onChanged: (v) => setState(() {
        _region = v;
        // A region may have no well-known summits at all: go as far down the list as the game needs.
        _pool = [1, 2, 3].firstWhere((l) => namesIn(peaksIn(_all!, v, l)) >= minMatch, orElse: () => 3);
        while (_marks > 3 && _marks > _inRegion) {
          _marks = _marks == 10 ? 5 : 3;
        }
        _pick();
      }),
    ),
  );

  List<Widget> _matchPart(TextTheme text) => [
    _title('mountains_which'),
    _chips(
      'pool',
      {
        for (final l in const [1, 2, 3]) l: s['mountains_pool_$l'],
      },
      _pool,
      (v) {
        _pool = v;
        _pick();
      },
      allowed: (l) => namesIn(peaksIn(_all!, _region, l)) >= minMatch,
    ),
    _title('mountains_count'),
    _chips(
      'count',
      {
        for (final n in const [5, 10, 15, 20]) n: '$n',
      },
      _count,
      (v) {
        _count = v;
        _pick();
      },
    ),
    const SizedBox(height: 12),
    Text(s.f('mountains_chosen', [_chosen.length]), key: const Key('mountains_chosen'), style: text.titleSmall),
    const SizedBox(height: 4),
    Text(
      [
        for (final p in _chosen) p.metres == null ? p.name(widget.lang) : '${p.name(widget.lang)} (${p.metres})',
      ].join(', '),
      style: text.bodyMedium,
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          key: const Key('mountains_again'),
          onPressed: () => setState(_pick),
          icon: const Icon(Icons.shuffle),
          label: Text(s['mountains_again']),
        ),
        OutlinedButton.icon(
          key: const Key('mountains_choose'),
          onPressed: _choose,
          icon: const Icon(Icons.checklist),
          label: Text(s['mountains_choose']),
        ),
      ],
    ),
    const SizedBox(height: 8),
    _switch('drag', _drag, (v) => _drag = v),
  ];

  List<Widget> _recallPart(TextTheme text) => [
    _title('mountains_marks'),
    _chips(
      'marks',
      {
        for (final n in const [3, 5, 10]) n: '$n',
      },
      _marks,
      (v) => _marks = v,
      allowed: (n) => n <= _inRegion,
    ),
    _title('mountains_near'),
    _chips(
      'near',
      {
        for (final l in const ['easy', 'normal', 'hard']) l: s['turning_$l'],
      },
      _near,
      (v) => _near = v,
    ),
    const SizedBox(height: 8),
    Text(s['mountains_near_$_near'], style: text.bodyMedium),
    const SizedBox(height: 8),
    _switch('typos', _typos, (v) => _typos = v),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ready = _all != null && (!_match || _chosen.length >= minMatch);
    return Scaffold(
      appBar: AppBar(title: Text(s['game_mountains'])),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('mountains_create'),
                  onPressed: ready ? _create : null,
                  icon: const Icon(Icons.qr_code_2),
                  label: Padding(padding: const EdgeInsets.all(10), child: Text(s['create'])),
                ),
              ),
            ),
          ),
        ),
      ),
      body: _failed
          ? Center(
              child: TextButton(onPressed: _load, child: Text(s['mountains_load_failed'])),
            )
          : _all == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(s['mountains_mode'], style: text.titleMedium),
                    const SizedBox(height: 8),
                    _chips(
                      'mode',
                      {'match': s['mountains_match'], 'recall': s['mountains_recall']},
                      _match ? 'match' : 'recall',
                      (v) => _match = v == 'match',
                    ),
                    const SizedBox(height: 8),
                    Text(s[_match ? 'mountains_match_hint' : 'mountains_recall_hint'], style: text.bodyMedium),
                    const SizedBox(height: 8),
                    Text(s['mountains_sight'], style: text.bodySmall),
                    _title('mountains_region'),
                    _regionChoice(),
                    ...(_match ? _matchPart(text) : _recallPart(text)),
                    _title('mountains_map'),
                    _chips('map', {for (final m in mountainMaps) m: s['mountains_map_$m']}, _map, (v) => _map = v),
                    const SizedBox(height: 8),
                    Text(
                      s[_map == 'plain' ? 'mountains_map_plain_hint' : 'mountains_map_names'],
                      key: const Key('mountains_map_note'),
                      style: _map == 'plain'
                          ? text.bodyMedium
                          : text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
                    ),
                    const SizedBox(height: 8),
                    _switch('show', _show, (v) => _show = v),
                    const SizedBox(height: 8),
                    Text(s['mountains_data_note'], style: text.bodySmall),
                  ],
                ),
              ),
            ),
    );
  }
}

/// All summits of the region, the highest first, for a teacher who wants their own list.
class PeakPicker extends StatefulWidget {
  final S s;
  final String lang;
  final List<Peak> peaks, chosen;
  const PeakPicker({super.key, required this.s, required this.lang, required this.peaks, required this.chosen});

  @override
  State<PeakPicker> createState() => _PeakPickerState();
}

class _PeakPickerState extends State<PeakPicker> {
  late final _sorted = [...widget.peaks]..sort((a, b) => (b.metres ?? 0).compareTo(a.metres ?? 0));
  late final _picked = {for (final p in widget.chosen) p.id: p};
  String _query = '';

  S get s => widget.s;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final p in _sorted)
        if (q.isEmpty || p.ka.contains(q) || p.en.toLowerCase().contains(q)) p,
    ];
    final names = {for (final p in _picked.values) p.ka};
    final enough = _picked.length >= minMatch;
    return Scaffold(
      appBar: AppBar(title: Text(s.f('mountains_chosen', [_picked.length]))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(s.f('mountains_limits', [minMatch, maxMountains])),
              TextButton(
                key: const Key('peaks_none'),
                onPressed: _picked.isEmpty ? null : () => setState(_picked.clear),
                child: Text(s['mountains_clear']),
              ),
              FilledButton(
                key: const Key('peaks_done'),
                onPressed: enough ? () => Navigator.pop(context, [..._picked.values]) : null,
                child: Text(s['mountains_take']),
              ),
            ],
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  key: const Key('peaks_search'),
                  decoration: InputDecoration(
                    labelText: s['mountains_search'],
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final p = shown[i], on = _picked.containsKey(p.id);
                    // Two of one name could not be told apart in the student's list.
                    final twin = !on && names.contains(p.ka);
                    return CheckboxListTile(
                      key: Key('peak_${p.id}'),
                      title: Text(p.name(widget.lang)),
                      subtitle: Text(
                        [
                          if (p.metres != null) s.f('mountains_metres', [p.metres]),
                          if (twin) s['mountains_twin'],
                        ].join(' · '),
                      ),
                      value: on,
                      onChanged: twin || (!on && _picked.length >= maxMountains)
                          ? null
                          : (_) => setState(() => on ? _picked.remove(p.id) : _picked[p.id] = p),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

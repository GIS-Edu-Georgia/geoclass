import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../api.dart';
import '../l10n.dart';
import '../puzzle.dart' show GeoUnit, loadGeoUnits;
import 'mountain_map.dart';
import 'peaks.dart';
import 'templates.dart';

const minMatch = 3, maxMountains = 20;

/// The teacher sets up a session: which of the two games, which summits, and how strict it is.
class MountainsSetupPage extends StatefulWidget {
  final S s;
  final String lang;
  final Future<List<Peak>> Function() loadPeaksOf, loadGlaciersOf, loadRangesOf;
  final Future<List<GeoUnit>> Function() loadRegions;
  final Random? random;

  /// The teacher's; without it there are no templates.
  final Api? api;
  const MountainsSetupPage({
    super.key,
    required this.s,
    required this.lang,
    this.loadPeaksOf = loadPeaks,
    this.loadGlaciersOf = loadGlaciers,
    this.loadRangesOf = loadRanges,
    this.loadRegions = MountainsSetupPage._regions,
    this.random,
    this.api,
  });

  static Future<List<GeoUnit>> _regions() async => (await loadGeoUnits()).regions;

  @override
  State<MountainsSetupPage> createState() => _MountainsSetupPageState();
}

class _MountainsSetupPageState extends State<MountainsSetupPage> {
  late final _random = widget.random ?? Random();
  List<Peak>? _everything;
  List<GeoUnit> _allRegions = const [];
  bool _failed = false;

  bool _match = true, _drag = true, _show = true, _typos = false, _draw = false;

  final _what = {PlaceKind.peak};
  String? _region;
  int _pool = 1, _count = 10, _marks = 5;
  String _near = 'normal', _map = 'plain';
  List<Peak> _chosen = const [];

  // The rules a teacher may leave as they are.
  int _tries = 1, _hints = 0;
  int? _minutes;

  /// The template on the page, when it was opened from one or saved as one.
  MountainTemplate? _template;
  bool _saving = false;
  late final _templates = widget.api == null ? null : MountainTemplateApi(widget.api!);

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final (peaks, glaciers, ranges, regions) = await (
        widget.loadPeaksOf(),
        widget.loadGlaciersOf(),
        widget.loadRangesOf(),
        widget.loadRegions(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _everything = [...peaks, ...glaciers, ...ranges];
        _allRegions = regions;
        _pick();
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<Peak> get _all => [
    for (final p in _everything!)
      if (_what.contains(p.kind)) p,
  ];

  /// Not a region with two summits: neither game can be made of it.
  List<GeoUnit> get _regions => [
    for (final r in _allRegions)
      if (namesIn(peaksIn(_all, r.id, 3)) >= minMatch) r,
  ];
  List<Peak> get _from => peaksIn(_all, _region, _pool);
  int get _inRegion => peaksIn(_all, _region, 3).length;

  /// Glaciers and ranges can be drawn, summits not.
  bool get _drawable => _what.any((k) => k != PlaceKind.peak);

  void _pick() => _chosen = pickMixed(_from, _count, _random);

  /// Another area or other things in it: go as far down the list as the game needs, and pick again.
  void _rescope() {
    if (!_regions.any((r) => r.id == _region)) _region = null;
    // A region may have no well-known summits at all.
    _pool = [1, 2, 3].firstWhere((l) => namesIn(peaksIn(_all, _region, l)) >= minMatch, orElse: () => 3);
    while (_marks > 3 && _marks > _inRegion) {
      _marks = _marks == 10 ? 5 : 3;
    }
    _pick();
  }

  Future<void> _choose() async {
    final chosen = await Navigator.of(context).push<List<Peak>>(
      MaterialPageRoute(
        builder: (_) => PeakPicker(s: s, lang: widget.lang, peaks: peaksIn(_all, _region, 3), chosen: _chosen),
      ),
    );
    if (chosen != null && mounted) setState(() => _chosen = chosen);
  }

  /// What the server gets for a session (worker/src/games/mountains.ts).
  Map<String, dynamic> get _made => {
    'mode': _match ? 'match' : 'recall',
    'map': _map,
    'show': _show,
    // Another try needs to know what was wrong.
    if (_show && _tries > 1) 'tries': _tries,
    if (_hints > 0) 'hints': _hints,
    'minutes': ?_minutes,
    if (_match) ...{
      'drag': _drag,
      'peaks': [for (final p in _chosen) p.id],
    } else ...{
      'region': _region,
      'count': _marks,
      'level': _near,
      'typos': _typos,
      if (_drawable) ...{'what': _whatNames, 'draw': _draw},
    },
  };
  List<String> get _whatNames => [
    for (final k in PlaceKind.values)
      if (_what.contains(k)) k.many,
  ];

  void _create() => Navigator.pop(context, {'mountains': _made});

  // --- Templates ---

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _openTemplate() async {
    final t = await Navigator.of(context).push<MountainTemplate>(
      MaterialPageRoute(
        builder: (_) => MountainTemplatesPage(s: s, templates: _templates!),
      ),
    );
    if (t == null || !mounted) return;
    try {
      final missing = _fill(t.data!);
      setState(() => _template = t);
      if (missing > 0) _say(s.f('mountains_template_less', [missing]));
    } on Object {
      setState(() {});
      _say(s['mountains_template_bad']);
    }
  }

  /// Puts a template on the page; gives how many of its places are not in our lists any more.
  int _fill(Map<String, dynamic> d) {
    // All of it is read before anything is changed.
    final match = d['mode'] == 'match', map = d['map'] as String, show = d['show'] as bool;
    if (!mountainMaps.contains(map) || (!match && d['mode'] != 'recall')) throw const FormatException();
    final tries = d['tries'] as int? ?? 1, hints = d['hints'] as int? ?? 0, minutes = d['minutes'] as int?;
    final what = kindsOf(d['what']).toSet();
    final ids = match ? (d['peaks'] as List).cast<String>() : const <String>[];
    final byId = {for (final p in _everything!) p.id: p};
    final chosen = [for (final id in ids) ?byId[id]];
    final drag = d['drag'] as bool? ?? true, pool = d['pool'] as int? ?? 1;
    final count = d['count'] as int?, level = d['level'] as String?;
    if (!match && (count == null || level == null)) throw const FormatException();

    _match = match;
    _map = map;
    _show = show;
    _tries = tries;
    _hints = hints;
    _minutes = minutes;
    _what
      ..clear()
      ..addAll(what);
    _region = d['region'] as String?;
    if (!_regions.any((r) => r.id == _region)) _region = null;
    if (match) {
      _drag = drag;
      _pool = pool;
      _chosen = chosen;
      _count = ids.length;
    } else {
      _marks = count!;
      _near = level!;
      _typos = d['typos'] == true;
      _draw = d['draw'] == true;
      _pool = 1;
      _pick();
    }
    return ids.length - chosen.length;
  }

  Future<void> _saveTemplate({required bool asNew}) async {
    final name = asNew ? await askTemplateName(context, s) : null;
    if ((asNew && name == null) || !mounted) return;
    setState(() => _saving = true);
    final data = {
      ..._made,
      // So that "others" in the opened template picks from the same.
      if (_match) ...{'region': _region, 'what': _whatNames, 'pool': _pool},
    };
    try {
      final t = asNew ? await _templates!.create(name!, data) : await _templates!.save(_template!, data);
      if (!mounted) return;
      setState(() => _template = t);
      _say(s['saved']);
    } on Exception catch (e) {
      if (mounted) _say(templateError(s, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Widget> _templatePart(TextTheme text, bool ready) => [
    _title('mountains_template'),
    Text(
      _template == null ? s['mountains_template_hint'] : s.f('mountains_template_open', [_template!.name]),
      key: const Key('mountains_template_note'),
      style: text.bodyMedium,
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_template != null)
          OutlinedButton.icon(
            key: const Key('mountains_template_change'),
            onPressed: ready && !_saving ? () => _saveTemplate(asNew: false) : null,
            icon: const Icon(Icons.save_outlined),
            label: Text(s['mountains_template_change']),
          ),
        OutlinedButton.icon(
          key: const Key('mountains_template_new'),
          onPressed: ready && !_saving ? () => _saveTemplate(asNew: true) : null,
          icon: const Icon(Icons.bookmark_add_outlined),
          label: Text(s[_template == null ? 'mountains_template_save' : 'mountains_template_other']),
        ),
      ],
    ),
  ];

  // --- Rules ---

  String get _rulesNow => [
    _minutes == null ? s['mountains_time_none'] : s.f('mountains_minutes', [_minutes!]),
    s.f('mountains_tries_n', [_show ? _tries : 1]),
    s.f('mountains_hints_n', [_hints]),
  ].join(' · ');

  Widget _rules(TextTheme text) => ExpansionTile(
    key: const Key('mountains_rules'),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    shape: const Border(),
    title: Text(s['mountains_rules']),
    subtitle: Text(_rulesNow),
    children: [
      _title('mountains_time'),
      _chips<int?>(
        'time',
        {
          null: s['mountains_time_none'],
          for (final n in const [5, 10, 15, 20, 30]) n: s.f('mountains_minutes', [n]),
        },
        _minutes,
        (v) => _minutes = v,
      ),
      const SizedBox(height: 8),
      Text(s['mountains_time_hint'], style: text.bodyMedium),
      _title('mountains_tries'),
      _chips(
        'tries',
        {
          for (final n in const [1, 2, 3]) n: '$n',
        },
        _show ? _tries : 1,
        (v) => _tries = v,
        allowed: (n) => n == 1 || _show,
      ),
      const SizedBox(height: 8),
      Text(s[_show ? 'mountains_tries_hint' : 'mountains_tries_shown'], style: text.bodyMedium),
      _title('mountains_hints'),
      _chips(
        'hints',
        {
          for (final n in const [0, 1, 3, 5]) n: '$n',
        },
        _hints,
        (v) => _hints = v,
      ),
      const SizedBox(height: 8),
      Text(s[_match ? 'mountains_hints_match' : 'mountains_hints_recall'], style: text.bodyMedium),
    ],
  );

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

  Widget _switch(String key, bool value, void Function(bool) set, {String? title, String? hint}) => SwitchListTile(
    key: Key('mountains_$key'),
    contentPadding: EdgeInsets.zero,
    title: Text(title ?? s['mountains_$key']),
    subtitle: Text(hint ?? s['mountains_${key}_hint']),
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
        _rescope();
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
      allowed: (l) => namesIn(peaksIn(_all, _region, l)) >= minMatch,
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
      {'easy': s['turning_easy'], 'normal': s['turning_medium'], 'hard': s['turning_hard']},
      _near,
      (v) => _near = v,
    ),
    const SizedBox(height: 8),
    Text(
      [
        if (_what.contains(PlaceKind.peak)) s['mountains_near_$_near'],
        if (_what.contains(PlaceKind.glacier)) s['mountains_near_glacier_$_near'],
        if (_what.contains(PlaceKind.range)) s['mountains_near_range_$_near'],
      ].join(' '),
      style: text.bodyMedium,
    ),
    const SizedBox(height: 8),
    _switch('typos', _typos, (v) => _typos = v),
    if (_drawable)
      _switch(
        'draw',
        _draw,
        (v) => _draw = v,
        title: !_what.contains(PlaceKind.range)
            ? null
            : s[_what.contains(PlaceKind.glacier) ? 'mountains_draw_both' : 'mountains_draw_range'],
        hint: [
          if (_what.contains(PlaceKind.glacier)) s['mountains_draw_hint'],
          if (_what.contains(PlaceKind.range)) s['mountains_draw_hint_range'],
        ].join(' '),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ready = _everything != null && (!_match || _chosen.length >= minMatch);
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
          : _everything == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_templates != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: OutlinedButton.icon(
                            key: const Key('mountains_templates'),
                            onPressed: _openTemplate,
                            icon: const Icon(Icons.bookmarks_outlined),
                            label: Text(s['mountains_templates']),
                          ),
                        ),
                      ),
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
                    _title('mountains_what'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in PlaceKind.values)
                          FilterChip(
                            key: Key('mountains_what_${k.many}'),
                            label: Text(s['mountains_what_${k.many}']),
                            selected: _what.contains(k),
                            // Something has to be on the map.
                            onSelected: _what.length == 1 && _what.contains(k)
                                ? null
                                : (on) => setState(() {
                                    on ? _what.add(k) : _what.remove(k);
                                    _rescope();
                                  }),
                          ),
                      ],
                    ),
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
                    _rules(text),
                    if (_templates != null) ..._templatePart(text, ready),
                    const SizedBox(height: 8),
                    if (_what.contains(PlaceKind.peak)) Text(s['mountains_data_note'], style: text.bodySmall),
                    if (_what.contains(PlaceKind.glacier)) Text(s['mountains_data_glaciers'], style: text.bodySmall),
                    if (_what.contains(PlaceKind.range)) Text(s['mountains_data_ranges'], style: text.bodySmall),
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
  // The summits by height, then the glaciers by size and the ranges by length.
  late final _sorted = [...widget.peaks]
    ..sort(
      (a, b) => a.kind != b.kind
          ? a.kind.index - b.kind.index
          : (b.metres ?? b.km2 ?? b.km ?? 0).compareTo(a.metres ?? a.km2 ?? a.km ?? 0),
    );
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
                      secondary: Icon(signOf(p)),
                      title: Text(p.name(widget.lang)),
                      subtitle: Text(
                        [
                          if (p.metres != null) s.f('mountains_metres', [p.metres]),
                          if (p.glacier) s.f('mountains_area', [p.km2!.toStringAsFixed(1), p.year]),
                          if (p.range) s.f('mountains_length', [p.km!.round()]),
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

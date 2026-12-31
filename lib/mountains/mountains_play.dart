import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../mapping.dart' show formatClock;
import '../puzzle.dart' show GeoUnit, loadGeoUnits;
import '../queue.dart';
import '../timelapse/frame_map.dart' show draftLayers, outlineLayer;
import 'mountain_map.dart';
import 'peaks.dart';

/// A summit, glacier or range the student showed and named from memory; the last two maybe drawn as well.
typedef Mark = ({LatLng at, String name, PlaceKind kind, List<LatLng>? outline});

/// As the server's: points of one outline, and of all in an answer.
const maxRing = 30, maxOutlines = 200;

/// The student's screen of both games. The whole answer is sent at once, at the end; until then it is kept on the
/// device, so that a closed page loses nothing. The teacher may allow more than one try, some hints and only so much
/// time; the time and the hints are counted here, on the phone.
class MountainsPlay extends StatefulWidget {
  final PlayContext ctx;
  final DateTime Function() now;
  const MountainsPlay({super.key, required this.ctx, this.now = DateTime.now});
  @override
  State<MountainsPlay> createState() => _MountainsPlayState();
}

class _MountainsPlayState extends State<MountainsPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  Timer? _retry;
  String _participant = '';
  bool _bad = false, _ready = false, _busy = false;
  String? _error;

  // What the session is.
  bool _match = true, _drag = true;
  String _map = 'plain';
  List<LatLng> _spots = const [];
  List<({String ka, String en, Map<String, dynamic>? hint})> _names = const [];
  int _count = 0;
  String? _region, _regionName;

  /// From memory: which kinds, and whether big glaciers and long ranges are drawn too.
  List<PlaceKind> _what = const [PlaceKind.peak];
  bool _draw = false;

  /// Names to places: the glaciers among the places, by the number of their place.
  Map<int, ({String year, List<List<LatLng>> rings})> _areas = const {};

  /// The ranges among them in the same way.
  Map<int, List<List<LatLng>>> _ridges = const {};

  // The rules.
  int _tries = 1, _hintsMax = 0;
  int? _minutes;

  /// Which try this is, from 0; the last answer sent; and the marks whose name was wrong in the try before.
  int _round = 0;
  Map<String, dynamic>? _answer;
  Set<String> _wrong = {};

  /// The hints used: the names, or from memory the places, by id.
  final _hinted = <int>{};
  final _given = <String>[];
  List<Peak> _hintFrom = const [];
  List<GeoUnit> _units = const [];

  // The student's own time, in seconds; [_over] once it has run out and the answer went by itself.
  int? _startedAt;
  bool _over = false, _asking = false;
  final _left = ValueNotifier(0);
  Timer? _clock;

  /// For the result from memory.
  Map<String, Peak> _shapes = const {};

  // The answer so far.
  List<int?> _pairs = const []; // the name at each place
  final _marks = <Mark>[];

  /// Sent, and what the server said to it once it has.
  bool _sent = false;
  Map<String, dynamic>? _reply;

  // What is being done right now.
  int? _name, _spot;
  LatLng? _pending;
  PlaceKind _kind = PlaceKind.peak; // what the pending mark is

  /// The mark whose outline is being drawn, and its points so far.
  int? _drawing;
  List<LatLng> _ring = const [];
  final _typed = TextEditingController();
  final _typing = FocusNode();

  S get s => widget.ctx.s;
  String get lang => widget.ctx.lang;
  String get _key => 'progress_${widget.ctx.token}';
  String _nameOf(int i) => lang == 'ka' ? _names[i].ka : _names[i].en;
  int get _filled => _match ? _pairs.nonNulls.length : _marks.length;

  /// The places with the whole lines of the ranges, so that none runs off the map.
  List<LatLng> get _shown => [..._spots, for (final lines in _ridges.values) ...lines.expand((l) => l)];
  int get _whole => _match ? _spots.length : _count;

  /// Nothing more will be sent.
  bool get _done => _sent && (_round >= _tries - 1 || (_reply != null && _reply!['more'] != true));
  int get _hintsUsed => _hinted.length + _given.length;
  int get _hintsLeft => max(0, _hintsMax - _hintsUsed);

  @override
  void initState() {
    super.initState();
    try {
      final st = widget.ctx.settings;
      _match = st['mode'] == 'match';
      _map = st['map'] as String;
      if (!mountainMaps.contains(_map) || (!_match && st['mode'] != 'recall')) throw const FormatException();
      _tries = (st['tries'] as num? ?? 1).toInt();
      _hintsMax = (st['hints'] as num? ?? 0).toInt();
      _minutes = (st['minutes'] as num?)?.toInt();
      if (_match) {
        _drag = st['drag'] as bool;
        _spots = [for (final p in st['spots'] as List) pointOf(p as List)];
        _names = [
          for (final n in (st['names'] as List).cast<Map<String, dynamic>>())
            (ka: n['ka'] as String, en: n['en'] as String, hint: n['hint'] as Map<String, dynamic>?),
        ];
        if (_spots.isEmpty || _spots.length != _names.length) throw const FormatException();
        _areas = {
          for (final a in (st['areas'] as List? ?? const []).cast<Map<String, dynamic>>())
            (a['i'] as num).toInt(): (year: a['year'] as String, rings: ringsOf(a['rings'] as List)),
        };
        _ridges = {
          for (final r in (st['ridges'] as List? ?? const []).cast<Map<String, dynamic>>())
            (r['i'] as num).toInt(): ringsOf(r['lines'] as List),
        };
        _pairs = List.filled(_spots.length, null);
      } else {
        _count = (st['count'] as num).toInt();
        _region = st['region'] as String?;
        _what = kindsOf(st['what']);
        _draw = st['draw'] == true;
        _kind = _what.first;
      }
    } on Object {
      _bad = true;
    }
    if (!_bad) _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _clock?.cancel();
    _left.dispose();
    _typed.dispose();
    _typing.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(widget.ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved != null) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == widget.ctx.resetAt) {
          if (_match) {
            final pairs = (d['pairs'] as List).cast<int?>();
            if (pairs.length == _spots.length) _pairs = [...pairs];
          } else {
            _marks.addAll([
              for (final m in (d['marks'] as List).cast<Map<String, dynamic>>())
                (
                  at: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
                  name: m['name'] as String,
                  kind: kindOf(m['kind']),
                  outline: m['outline'] == null ? null : ringsOf([m['outline']]).single,
                ),
            ]);
          }
          _round = d['round'] as int? ?? 0;
          _answer = d['answer'] as Map<String, dynamic>?;
          _wrong = {...(d['wrong'] as List? ?? const []).cast<String>()};
          _hinted.addAll((d['hinted'] as List? ?? const []).cast<int>());
          _given.addAll((d['given'] as List? ?? const []).cast<String>());
          _startedAt = d['startedAt'] as int?;
          _sent = d['sent'] == true;
          _reply = d['reply'] as Map<String, dynamic>?;
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answer.
      }
    }
    if (!mounted) return;
    setState(() => _ready = true);
    if (_minutes != null && !_done) {
      _startedAt ??= _now;
      _save();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _tick();
    }
    _send();
    if (_hintsMax > 0) await _loadHints();
    if (!_match) {
      final shapes = await shapesById(_what);
      if (mounted) setState(() => _shapes = shapes);
    }
    if (_region != null) {
      try {
        final name = (await loadGeoUnits()).region(_region!)?.name(lang);
        if (mounted) setState(() => _regionName = name);
      } on Object {
        // The task is said without the region's name; the server still says what counted.
      }
    }
  }

  Future<void> _loadHints() async {
    try {
      final units = (await loadGeoUnits()).regions;
      final from = _match
          ? const <Peak>[]
          : hintPlaces(
              [
                if (_what.contains(PlaceKind.peak)) ...await loadPeaks(),
                if (_what.contains(PlaceKind.glacier)) ...await loadGlaciers(),
                if (_what.contains(PlaceKind.range)) ...await loadRanges(),
              ],
              _what,
              _region,
            );
      if (!mounted) return;
      setState(() {
        _units = units;
        _hintFrom = from;
      });
    } on Object {
      // Without the lists there are no hints from memory; the game goes on.
    }
  }

  // --- The student's time ---

  int get _now => widget.now().millisecondsSinceEpoch ~/ 1000;

  void _tick() {
    final left = _startedAt! + _minutes! * 60 - _now;
    _left.value = max(0, left);
    if (_done) {
      _clock?.cancel();
    } else if (left <= 0) {
      _timeUp();
    }
  }

  /// What is filled in goes as the last try. While an answer is on its way this waits for what comes back.
  void _timeUp() {
    if (_busy || (_sent && _reply == null)) return;
    _clock?.cancel();
    if (_asking) Navigator.of(context, rootNavigator: true).pop(false);
    if (_drawing case final i?) {
      _stopDrawing(keep: _ring.length >= (_marks[i].kind == PlaceKind.range ? 2 : 3));
    }
    if (_pending != null) _addMark();
    setState(() {
      _over = true;
      _pending = null;
    });
    if (_sent || _filled == 0) {
      if (_answer != null) _finish();
    } else {
      _deliver(_content, _tries - 1);
    }
  }

  // --- Tries ---

  Map<String, dynamic> get _content => _match ? {'pairs': _pairs} : {'items': _markJson};
  static String _markKey(Mark m) => '${m.at.latitude},${m.at.longitude},${m.name}';

  /// The last answer once more as the last try: it counts the same, and the right answers come back with it.
  Future<void> _finish() {
    // The result shows what was sent, not what was begun after it.
    if (_match) _pairs = [...(_answer!['pairs'] as List).cast<int?>()];
    return _deliver(_answer!, _tries - 1);
  }

  void _tryAgain() {
    final reply = _reply!;
    setState(() {
      if (_match) {
        final marks = reply['marks'] as List;
        _pairs = [for (final (i, p) in _pairs.indexed) marks[i] == true ? p : null];
      } else {
        // What earned nothing goes; a wrong name at a good place stays, with a sign.
        final items = (reply['items'] as List).cast<Map<String, dynamic>>();
        final kept = <Mark>[];
        _wrong = {};
        for (final (i, item) in items.indexed) {
          if ((item['place'] as num) <= 0) continue;
          kept.add(_marks[i]);
          if (item['named'] != true) _wrong.add(_markKey(_marks[i]));
        }
        _marks
          ..clear()
          ..addAll(kept);
      }
      _round++;
      _sent = false;
      _reply = _error = null;
    });
    _save();
  }

  // --- Hints ---

  void _hintName() {
    setState(() => _hinted.add(_name!));
    _save();
  }

  /// The first well-known place the student has not named yet.
  Peak? get _nextHint => _hintFrom
      .where(
        (p) =>
            !_given.contains(p.id) &&
            !_marks.any((m) => p.name(lang).toLowerCase().startsWith(m.name.trim().toLowerCase())),
      )
      .firstOrNull;

  void _hintPlace() {
    final p = _nextHint;
    if (p == null) return;
    setState(() => _given.add(p.id));
    _save();
  }

  String _where(Iterable<dynamic> regions) => [
    for (final u in _units)
      if (regions.contains(u.id)) u.name(lang),
  ].join(', ');

  String _hintOfName(int i) {
    final h = _names[i].hint ?? const {}, where = _where(h['regions'] as List? ?? const []);
    final size = sizeText(s, metres: h['metres'] as num?, km2: h['km2'] as num?, km: h['km'] as num?);
    return '${_nameOf(i)}: ${[if (where.isNotEmpty) where, ?size].join(', ')}';
  }

  String _hintOfPlace(Peak p) => [
    s.f('mountains_hint_first', [s['mountains_kind_${p.kind.name}'], p.name(lang).characters.first]),
    _where(p.regions),
    ?sizeText(s, metres: p.metres, km2: p.km2, km: p.km),
  ].where((t) => t.isNotEmpty).join(', ');

  /// The regions of the chosen name, once its hint is used.
  Widget _hintArea() => PolygonLayer(
    polygons: [
      if (_name case final i? when _hinted.contains(i))
        for (final u in _units)
          if ((_names[i].hint?['regions'] as List? ?? const []).contains(u.id))
            for (final ring in u.rings)
              Polygon(
                points: [for (final p in ring) LatLng(p.dy, p.dx)],
                color: const Color(0x22AD1457),
                borderColor: const Color(0xFFAD1457),
                borderStrokeWidth: 3,
              ),
    ],
  );

  List<Widget> _hintPart() {
    if (_hintsMax == 0) return const [];
    final name = _name;
    final canName = name != null && !_hinted.contains(name);
    final told = _match
        ? [if (name != null && _hinted.contains(name)) _hintOfName(name)]
        : [
            for (final id in _given)
              for (final p in _hintFrom)
                if (p.id == id) _hintOfPlace(p),
          ];
    return [
      const SizedBox(height: 8),
      if (_hintsLeft > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('mountains_hint'),
            onPressed: _match ? (canName ? _hintName : null) : (_nextHint == null ? null : _hintPlace),
            icon: const Icon(Icons.lightbulb_outline),
            // In the button, not under it: a line that comes and goes would move the map.
            label: Text(s.f(_match && name == null ? 'mountains_hint_pick' : 'mountains_hint', [_hintsLeft])),
          ),
        ),
      if (told.isNotEmpty)
        Live(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, t) in told.indexed)
                Padding(key: Key('mountains_hint_text_$i'), padding: const EdgeInsets.only(top: 6), child: Text(t)),
            ],
          ),
        ),
    ];
  }

  List<Map<String, dynamic>> get _markJson => [
    for (final m in _marks)
      {
        'lat': m.at.latitude,
        'lon': m.at.longitude,
        'name': m.name,
        if (m.kind != PlaceKind.peak) 'kind': m.kind.name,
        if (m.outline case final ring?) 'outline': [for (final p in ring) _short(p)],
      },
  ];

  /// To about a metre: more digits would only fill the message.
  static List<double> _short(LatLng p) => [
    (p.longitude * 1e5).roundToDouble() / 1e5,
    (p.latitude * 1e5).roundToDouble() / 1e5,
  ];

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _key,
    jsonEncode({
      'resetAt': widget.ctx.resetAt,
      if (_match) 'pairs': _pairs else 'marks': _markJson,
      'round': _round,
      'answer': _answer,
      'wrong': [..._wrong],
      'hinted': [..._hinted],
      'given': _given,
      'startedAt': _startedAt,
      'sent': _sent,
      'reply': _reply,
    }),
  );

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    // What comes back to an earlier try says nothing about this one.
    if (item['token'] != widget.ctx.token || item['round'] != _round || !mounted) return;
    setState(() => _reply = reply);
    _save();
  }

  Future<void> _send() async {
    _retry?.cancel();
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    if (refused == 'session_paused' || refused == 'session_closed') {
      widget.ctx.onStopped(refused!.replaceFirst('session_', ''));
      return;
    }
    if (refused != null) {
      final waiting = await _queue.waiting();
      if (!mounted) return;
      setState(() {
        _error = s[refused];
        // Refused for good: the answer opens again.
        if (waiting.isEmpty && _reply == null) _sent = false;
      });
      await _save();
    }
    if (pending > 0) _retry = Timer(const Duration(seconds: 15), _send);
  }

  Future<void> _submit() async {
    if (_busy || _filled == 0) return;
    if (_filled < _whole) {
      _asking = true;
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s['mountains_unfinished']),
          content: Text(
            s.f(_round < _tries - 1 ? 'mountains_unfinished_try' : 'mountains_unfinished_text', [_filled, _whole]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s['cancel'])),
            FilledButton(
              key: const Key('mountains_send_anyway'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(s['order_send']),
            ),
          ],
        ),
      );
      _asking = false;
      if (sure != true || !mounted || _busy || _sent) return;
    }
    await _deliver(_content, _round);
  }

  Future<void> _deliver(Map<String, dynamic> answer, int round) async {
    setState(() {
      _busy = true;
      _round = round;
      _answer = answer;
      _reply = _error = null;
      _name = _spot = _pending = _drawing = null;
      _ring = const [];
    });
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': round,
      'answer': {...answer, if (_hintsUsed > 0) 'hints': _hintsUsed},
      // The places are in the answer; the server wants numbers here all the same.
      'lat': 0,
      'lon': 0,
    });
    _sent = true;
    await _save();
    await _send();
    if (mounted) setState(() => _busy = false);
  }

  // --- Names to places ---

  void _put(int spot, int name) {
    setState(() {
      final before = _pairs.indexOf(name);
      if (before >= 0) _pairs[before] = null;
      _pairs[spot] = name;
      _name = _spot = null;
    });
    _save();
  }

  void _tapName(int i) {
    final spot = _spot;
    if (spot != null) return _put(spot, i);
    setState(() => _name = _name == i ? null : i);
  }

  void _tapSpot(int i) {
    final name = _name;
    if (name != null) return _put(i, name);
    setState(() => _spot = _spot == i ? null : i);
  }

  void _takeOff(int spot) {
    setState(() {
      _pairs[spot] = null;
      _spot = null;
    });
    _save();
  }

  Widget _nameChip(int i) {
    final at = _pairs.indexOf(i), scheme = Theme.of(context).colorScheme;
    final chosen = _name == i;
    // Not a ChoiceChip: that keeps a long name to one line.
    Widget chip({bool lifted = false}) => Material(
      color: chosen || lifted
          ? scheme.primary
          : at >= 0
          ? scheme.surfaceContainerHighest
          : scheme.secondaryContainer,
      elevation: lifted ? 6 : 0,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: lifted ? null : Key('mountains_name_$i'),
        onTap: lifted ? null : () => _tapName(i),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (at >= 0) Text('${at + 1}. ', style: const TextStyle(fontWeight: FontWeight.bold)),
                Flexible(
                  child: Text(
                    _nameOf(i),
                    style: TextStyle(fontSize: 16, color: chosen || lifted ? scheme.onPrimary : scheme.onSurface),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final named = MergeSemantics(
      child: Semantics(selected: chosen, button: true, child: chip()),
    );
    if (!_drag) return named;
    return LayoutBuilder(
      builder: (context, box) => Draggable<int>(
        data: i,
        // Along the list the finger scrolls it, across it lifts the name.
        affinity: _wide(context) ? Axis.horizontal : Axis.vertical,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: FractionalTranslation(
          translation: const Offset(-0.5, -1.3), // above the finger, or it would hide the place
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: chip(lifted: true)),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: chip()),
        child: named,
      ),
    );
  }

  List<Marker> _spotMarkers() => [
    for (final (i, at) in _spots.indexed)
      mountainMarker(
        key: Key('mountains_spot_$i'),
        at: at,
        sign: '${i + 1}',
        colour: _pairs[i] == null ? mountainOpen : const Color(0xFF5E35B1),
        name: _pairs[i] == null ? null : _nameOf(_pairs[i]!),
        label: _pairs[i] == null
            ? s.f('mountains_place_empty', [i + 1])
            : s.f('mountains_place_named', [i + 1, _nameOf(_pairs[i]!)]),
        chosen: _spot == i,
        onTap: () => _tapSpot(i),
        wrap: !_drag
            ? null
            : (sign) => DragTarget<int>(
                onAcceptWithDetails: (d) => _put(i, d.data),
                builder: (_, over, _) => AnimatedScale(
                  scale: over.isEmpty ? 1 : 1.4,
                  duration: const Duration(milliseconds: 100),
                  child: sign,
                ),
              ),
      ),
  ];

  // --- From memory ---

  int get _drawnPoints => _marks.fold(0, (n, m) => n + (m.outline?.length ?? 0));

  void _startDrawing(int i) => setState(() {
    _marks[i] = (at: _marks[i].at, name: _marks[i].name, kind: _marks[i].kind, outline: null);
    _drawing = i;
    _ring = const [];
    _pending = _error = null;
  });

  void _stopDrawing({required bool keep}) {
    final i = _drawing!, m = _marks[i];
    setState(() {
      if (keep) _marks[i] = (at: m.at, name: m.name, kind: m.kind, outline: _ring);
      _drawing = _error = null;
      _ring = const [];
    });
    _save();
  }

  void _tapMap(LatLng at) {
    if (_drawing != null) {
      final full = _ring.length >= maxRing || _drawnPoints + _ring.length >= maxOutlines;
      setState(() {
        _error = full ? s['mountains_draw_full'] : null;
        if (!full) _ring = [..._ring, at];
      });
      return;
    }
    if (_marks.length >= _count) {
      setState(() => _error = s['mountains_all_marked']);
      return;
    }
    setState(() {
      _pending = at;
      _error = null;
    });
    // Once the field is there: asked for sooner, the browser may miss the first letters.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pending != null) _typing.requestFocus();
    });
  }

  void _addMark() {
    final at = _pending, name = _typed.text.trim();
    if (at == null || name.isEmpty) return;
    setState(() {
      _marks.add((at: at, name: name, kind: _kind, outline: null));
      _pending = null;
      _typed.clear();
    });
    _typing.unfocus();
    _save();
  }

  void _removeMark(int i) {
    setState(() {
      _marks.removeAt(i);
      _error = null;
    });
    _save();
  }

  List<Marker> _markMarkers() => [
    for (final (i, m) in _marks.indexed)
      mountainMarker(at: m.at, sign: '${i + 1}', colour: const Color(0xFF5E35B1), name: m.name),
    if (_pending != null)
      mountainMarker(key: const Key('mountains_pending'), at: _pending!, sign: '?', colour: mountainOpen, chosen: true),
  ];

  List<Widget> _layers() => _match
      ? [
          glacierLayer([for (final a in _areas.values) a.rings]),
          _hintArea(),
          rangeLayer(_ridges.values, chosen: _ridges[_spot]),
          MarkerLayer(markers: _spotMarkers()),
        ]
      : [
          for (final m in _marks)
            if (m.outline case final ring?) drawnLayer(m.kind, ring, const Color(0xFF5E35B1)),
          MarkerLayer(markers: _markMarkers()),
          if (_drawing != null) ...[
            if (_ring.length > 2 && _marks[_drawing!].kind == PlaceKind.glacier)
              outlineLayer([_ring], mountainOpen, width: 1),
            ...draftLayers(_ring, mountainOpen),
          ],
        ];

  // --- The page ---

  static bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 800;

  Widget _list(int count, Widget Function(int) item) => _wide(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < count; i++) Padding(padding: const EdgeInsets.only(bottom: 6), child: item(i)),
          ],
        )
      : _Strip(children: [for (var i = 0; i < count; i++) item(i)]);

  /// A range is drawn from end to end, a glacier around.
  static String _drawText(String key, Mark m) => m.kind == PlaceKind.range ? '${key}_range' : key;

  Widget _task(TextTheme text) {
    if (!_match) {
      if (_drawing case final i?) {
        return Live(
          child: Text(s.f(_drawText('mountains_draw_do', _marks[i]), [_marks[i].name]), style: text.titleMedium),
        );
      }
      final where = _regionName, what = kindsText(s, _what);
      final task = Text(
        where == null
            ? s.f('mountains_do_recall', [_count, what])
            : s.f('mountains_do_recall_in', [_count, what, where]),
        style: text.titleMedium,
      );
      return !_draw
          ? task
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                task,
                const SizedBox(height: 4),
                Text(
                  [
                    if (_what.contains(PlaceKind.glacier)) s['mountains_draw_too'],
                    if (_what.contains(PlaceKind.range)) s['mountains_draw_too_range'],
                  ].join(' '),
                  style: text.bodyMedium,
                ),
              ],
            );
    }
    final spot = _spot, name = _name;
    return Live(
      child: Text(
        spot != null
            ? s.f('mountains_pick_name', [spot + 1])
            : name != null
            ? s.f('mountains_pick_place', [_nameOf(name)])
            : s[_drag ? 'mountains_do_match' : 'mountains_do_match_tap'],
        style: text.titleMedium,
      ),
    );
  }

  List<Widget> _matchPanel() {
    final spot = _spot;
    return [
      _list(_names.length, _nameChip),
      if (spot != null && _pairs[spot] != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('mountains_take_off'),
            onPressed: () => _takeOff(spot),
            icon: const Icon(Icons.undo),
            label: Text(s.f('mountains_take_off', [_nameOf(_pairs[spot]!)])),
          ),
        ),
    ];
  }

  List<Widget> _drawPanel() => [
    Text(s.f('mountains_draw_points', [_ring.length, maxRing])),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          key: const Key('mountains_draw_done'),
          onPressed: _ring.length < (_marks[_drawing!].kind == PlaceKind.range ? 2 : 3)
              ? null
              : () => _stopDrawing(keep: true),
          icon: const Icon(Icons.check),
          label: Text(s['mountains_draw_done']),
        ),
        OutlinedButton.icon(
          key: const Key('mountains_draw_undo'),
          onPressed: _ring.isEmpty
              ? null
              : () => setState(() {
                  _ring = _ring.sublist(0, _ring.length - 1);
                  _error = null;
                }),
          icon: const Icon(Icons.undo),
          label: Text(s['mountains_draw_undo']),
        ),
        TextButton(
          key: const Key('mountains_draw_drop'),
          onPressed: () => _stopDrawing(keep: false),
          child: Text(s['cancel']),
        ),
      ],
    ),
  ];

  List<Widget> _recallPanel() => [
    if (_pending != null && _what.length > 1)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in _what)
              ChoiceChip(
                key: Key('mountains_kind_${kind.name}'),
                label: Text(s['mountains_kind_${kind.name}']),
                selected: _kind == kind,
                onSelected: (_) => setState(() => _kind = kind),
              ),
          ],
        ),
      ),
    if (_pending != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('mountains_typed'),
                controller: _typed,
                focusNode: _typing,
                maxLength: 60,
                autocorrect: false,
                enableSuggestions: false, // a keyboard that knows the mountains would answer for the student
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: s[_kind == PlaceKind.peak ? 'mountains_what_name' : 'mountains_what_${_kind.name}'],
                  counterText: '',
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _addMark(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const Key('mountains_add'),
              tooltip: s['mountains_add'],
              onPressed: _addMark,
              icon: const Icon(Icons.check),
            ),
            IconButton(
              key: const Key('mountains_drop'),
              tooltip: s['cancel'],
              onPressed: () => setState(() => _pending = null),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    if (_marks.isNotEmpty)
      _list(
        _marks.length,
        (i) => Material(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_what.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      signOfKind(_marks[i].kind),
                      size: 18,
                      semanticLabel: s['mountains_kind_${_marks[i].kind.name}'],
                    ),
                  ),
                if (_wrong.contains(_markKey(_marks[i])))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(Icons.error_outline, size: 18, semanticLabel: s['mountains_try_wrong']),
                  ),
                Flexible(child: Text('${i + 1}. ${_marks[i].name}')),
                if (_draw && _marks[i].kind != PlaceKind.peak)
                  IconButton(
                    key: Key('mountains_draw_$i'),
                    tooltip: s.f(
                      _drawText(_marks[i].outline == null ? 'mountains_draw_one' : 'mountains_draw_again', _marks[i]),
                      [_marks[i].name],
                    ),
                    isSelected: _marks[i].outline != null,
                    onPressed: () => _startDrawing(i),
                    icon: const Icon(Icons.draw_outlined, size: 20),
                    selectedIcon: const Icon(Icons.draw, size: 20),
                  ),
                IconButton(
                  key: Key('mountains_remove_$i'),
                  tooltip: s.f('mountains_remove', [_marks[i].name]),
                  onPressed: () => _removeMark(i),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
  ];

  Widget _problem() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Live(
      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ),
  );

  Widget _split(Widget map, List<Widget> panel) => LayoutBuilder(
    builder: (context, box) {
      final inside = SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: panel),
      );
      return _wide(context)
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: map),
                SizedBox(width: 340, child: inside),
              ],
            )
          : Column(
              children: [
                Expanded(child: map),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
                  child: inside,
                ),
              ],
            );
    },
  );

  Widget _clockLine(TextTheme text) => _over
      ? Live(child: Text(s['mountains_time_over'], style: text.titleMedium))
      : ValueListenableBuilder(
          valueListenable: _left,
          // Said twice, not every second.
          builder: (_, left, _) => Live(
            on: left == 60 || left == 10,
            child: Text(
              s.f('mountains_left', [formatClock(left)]),
              key: const Key('mountains_clock'),
              style: text.titleMedium,
            ),
          ),
        );

  /// Between two tries: what was right and what not, and nothing of the right answers.
  Widget _between(Map<String, dynamic> reply, TextTheme text) {
    final marks = _match ? reply['marks'] as List : const [];
    final items = _match ? const <Map<String, dynamic>>[] : (reply['items'] as List).cast<Map<String, dynamic>>();
    bool good(Map<String, dynamic> i) => i['named'] == true && (i['place'] as num) > 0;
    String note(Map<String, dynamic> i) =>
        i['named'] != true && (i['place'] as num) > 0 ? s['mountains_try_place'] : markNote(s, lang, i);
    return _split(
      MountainMap(
        key: const Key('mountains_between'),
        s: s,
        map: _map,
        fit: _shown,
        years: {for (final a in _areas.values) a.year},
        layers: [
          glacierLayer([for (final a in _areas.values) a.rings]),
          rangeLayer(_ridges.values),
          for (final m in _match ? const <Mark>[] : _marks)
            if (m.outline case final ring?) drawnLayer(m.kind, ring, const Color(0xFF5E35B1)),
          MarkerLayer(
            markers: [
              if (_match)
                for (final (i, at) in _spots.indexed)
                  mountainMarker(
                    at: at,
                    sign: '${i + 1}',
                    icon: marks[i] == null ? null : (marks[i] == true ? Icons.check : Icons.close),
                    colour: marks[i] == null ? mountainOpen : (marks[i] == true ? mountainRight : mountainWrong),
                    name: _pairs[i] == null ? null : _nameOf(_pairs[i]!),
                  )
              else
                for (final (i, m) in items.indexed)
                  mountainMarker(
                    at: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
                    sign: '${i + 1}',
                    colour: good(m) ? mountainRight : mountainWrong,
                    name: m['name'] as String,
                  ),
            ],
          ),
        ],
      ),
      [
        if (_minutes != null) _clockLine(text),
        Text(s.f('mountains_try_of', [_round + 1, _tries]), key: const Key('mountains_try')),
        Live(
          child: Text(
            s.f('order_score', [(reply['score'] as num).toInt()]),
            key: const Key('mountains_score'),
            style: text.headlineMedium,
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('mountains_try_again'),
          onPressed: _busy ? null : _tryAgain,
          icon: const Icon(Icons.replay),
          label: Padding(padding: const EdgeInsets.all(8), child: Text(s['mountains_try_again'])),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('mountains_try_end'),
          onPressed: _busy ? null : _finish,
          child: Padding(padding: const EdgeInsets.all(8), child: Text(s['mountains_try_end'])),
        ),
        const SizedBox(height: 8),
        Text(s.f('mountains_try_note', [_tries - 1 - _round])),
        if (_error != null) _problem(),
        if (_match)
          for (var i = 0; i < _spots.length; i++)
            _line(
              marks[i] == true,
              '${i + 1}. ${_pairs[i] == null ? s['mountains_no_answer'] : _nameOf(_pairs[i]!)}',
              null,
            )
        else
          for (final (i, m) in items.indexed) _line(good(m), '${i + 1}. ${m['name']}', note(m)),
      ],
    );
  }

  Widget _playing(TextTheme text) => _split(
    MountainMap(
      key: const Key('mountains_map'),
      s: s,
      map: _map,
      fit: _shown,
      onTap: _match ? null : _tapMap,
      layers: _layers(),
      years: {for (final a in _areas.values) a.year},
    ),
    [
      if (_minutes != null) _clockLine(text),
      if (_tries > 1) Text(s.f('mountains_try_of', [_round + 1, _tries]), key: const Key('mountains_try')),
      _task(text),
      const SizedBox(height: 8),
      ...(_match
          ? _matchPanel()
          : _drawing != null
          ? _drawPanel()
          : _recallPanel()),
      if (_drawing == null) ..._hintPart(),
      if (_error != null) _problem(),
      const SizedBox(height: 8),
      FilledButton.icon(
        key: const Key('mountains_send'),
        onPressed: _busy || _filled == 0 || _drawing != null ? null : _submit,
        icon: const Icon(Icons.send),
        label: Padding(padding: const EdgeInsets.all(8), child: Text(s.f('mountains_send', [_filled, _whole]))),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_bad) return Center(child: Text(s['session_unreadable']));
    if (!_ready) return const Center(child: CircularProgressIndicator());
    if (!_sent && _over && _filled == 0 && !_busy) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Live(
            child: Text(
              s['mountains_time_nothing'],
              key: const Key('mountains_time_nothing'),
              textAlign: TextAlign.center,
              style: text.titleLarge,
            ),
          ),
        ),
      );
    }
    if (!_sent) return _playing(text);
    final reply = _reply;
    if (reply == null || reply['score'] is! num) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Live(
                child: Text(
                  s[reply != null
                      ? 'mountains_taken'
                      : _busy
                      ? 'contest_sending'
                      : 'emergency_queued'],
                  key: const Key('mountains_taken'),
                  textAlign: TextAlign.center,
                  style: text.titleLarge,
                ),
              ),
              if (_error != null) _problem(),
            ],
          ),
        ),
      );
    }
    if (reply['more'] == true) return _between(reply, text);
    final (layers, lines, years) = _match ? _matchResult(reply) : _recallResult(reply);
    final map = MountainMap(
      key: const Key('mountains_result'),
      s: s,
      map: _map,
      fit: _shown,
      layers: layers,
      years: years,
    );
    return _split(map, [
      if (_over) Text(s['mountains_time_over'], key: const Key('mountains_over'), style: text.titleMedium),
      Live(
        child: Text(
          s.f('order_score', [(reply['score'] as num).toInt()]),
          key: const Key('mountains_score'),
          style: text.headlineMedium,
        ),
      ),
      const SizedBox(height: 8),
      ...lines,
    ]);
  }

  Widget _line(bool right, String title, String? more) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      right ? Icons.check_circle : Icons.cancel,
      color: Theme.of(context).brightness == Brightness.dark ? null : (right ? mountainRight : mountainWrong),
      semanticLabel: s[right ? 'mountains_right' : 'mountains_wrong'],
    ),
    title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
    subtitle: more == null ? null : Text(more),
  );

  (List<Widget>, List<Widget>, Set<String>) _matchResult(Map<String, dynamic> reply) {
    final right = (reply['right'] as List).cast<int>();
    return (
      [
        glacierLayer([for (final a in _areas.values) a.rings]),
        rangeLayer(_ridges.values),
        MarkerLayer(
          markers: [
            for (final (i, at) in _spots.indexed)
              mountainMarker(
                at: at,
                icon: _pairs[i] == right[i] ? Icons.check : Icons.close,
                colour: _pairs[i] == right[i] ? mountainRight : mountainWrong,
                name: _nameOf(right[i]),
              ),
          ],
        ),
      ],
      [
        for (var i = 0; i < _spots.length; i++)
          _line(
            _pairs[i] == right[i],
            '${i + 1}. ${_nameOf(right[i])}',
            _pairs[i] == right[i]
                ? null
                : _pairs[i] == null
                ? s['mountains_no_answer']
                : s.f('mountains_you_said', [_nameOf(_pairs[i]!)]),
          ),
      ],
      {for (final a in _areas.values) a.year},
    );
  }

  (List<Widget>, List<Widget>, Set<String>) _recallResult(Map<String, dynamic> reply) {
    final items = (reply['items'] as List).cast<Map<String, dynamic>>();
    final others = [for (final p in reply['others'] as List) Peak.of((p as Map).cast<String, dynamic>())];
    final areas = [
      for (final p in [
        for (final m in items)
          if (m['peak'] case final Map<String, dynamic> p) p['id'],
        for (final p in others) p.id,
      ])
        ?_shapes[p],
    ];
    return (
      [
        glacierLayer([for (final g in areas) g.rings]),
        // In grey, as their dots, those the student left out.
        rangeLayer([for (final p in others) ?_shapes[p.id]?.lines], colour: const Color(0xFF455A64)),
        rangeLayer([
          for (final m in items)
            if (m['peak'] case final Map<String, dynamic> p) ?_shapes[p['id']]?.lines,
        ]),
        for (final m in items)
          if (m['outline'] case final List<dynamic> ring)
            drawnLayer(kindOf(m['kind']), ringsOf([ring]).single, const Color(0xFF5E35B1)),
        _Others(others, lang),
        MarkerLayer(
          markers: [
            for (final (i, m) in items.indexed) ...[
              if (m['peak'] case final Map<String, dynamic> peak)
                mountainMarker(
                  at: Peak.of(peak).at,
                  icon: signOf(Peak.of(peak)),
                  colour: mountainRight,
                  name: Peak.of(peak).name(lang),
                ),
              mountainMarker(
                at: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
                sign: '${i + 1}',
                colour: m['named'] == true && (m['place'] as num) > 0 ? mountainOpen : mountainWrong,
              ),
            ],
          ],
        ),
      ],
      [
        for (final (i, m) in items.indexed)
          _line(m['named'] == true && (m['place'] as num) > 0, '${i + 1}. ${m['name']}', markNote(s, lang, m)),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(s['mountains_others'], style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
      {for (final g in areas) ?g.year},
    );
  }
}

/// A row that scrolls sideways, with a bar that shows there is more.
class _Strip extends StatefulWidget {
  final List<Widget> children;
  const _Strip({required this.children});
  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          for (final c in widget.children)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: c),
            ),
        ],
      ),
    ),
  );
}

/// The summits the student left out: small dots, and with their names only from near, where these have room.
class _Others extends StatelessWidget {
  final List<Peak> peaks;
  final String lang;
  const _Others(this.peaks, this.lang);

  @override
  Widget build(BuildContext context) {
    const grey = Color(0xFF455A64);
    return MapCamera.of(context).zoom < 8.5
        ? CircleLayer(
            circles: [
              for (final p in peaks)
                CircleMarker(point: p.at, radius: 5, color: grey, borderColor: Colors.white, borderStrokeWidth: 1.5),
            ],
          )
        : MarkerLayer(
            markers: [
              for (final p in peaks) mountainMarker(at: p.at, icon: signOf(p), colour: grey, name: p.name(lang)),
            ],
          );
  }
}

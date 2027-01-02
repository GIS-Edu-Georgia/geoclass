import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../mapping.dart' show formatClock;
import '../nicknames.dart';
import '../queue.dart';
import 'river_data.dart';
import 'river_map_page.dart' show RiverCard;
import 'river_map_view.dart';
import 'river_tasks.dart';

/// The clock of the student's time; a test sets its own.
@visibleForTesting
DateTime Function() riverClock = DateTime.now;

/// What the student's side of the river game's modes has in common: one task after another beside the map, answers
/// kept on the device and sent when there is a connection, and the result at the end. The teacher may give a hint to
/// each task and only so much time for all of them; both are counted here, on the phone.
abstract class RiverRoundState<T extends StatefulWidget> extends State<T> {
  late final _queue = SubmissionQueue(ctx.token, ctx.api.submit, onReply: _onReply);
  final view = GlobalKey<RiverMapViewState>();
  Timer? _retry;
  String _participant = '';
  bool _bad = false, _failed = false, busy = false;
  String? error;

  String? system;
  bool show = true, named = true, flat = false;
  double least = 25;
  RiverData? _data;
  late bool names;

  /// Whether a task has a hint, and whether it is used in this one.
  bool _hints = false, hinted = false;

  /// The time for all the tasks, in minutes. It runs while a task waits for an answer, not while the student reads
  /// what was right; so what is used is the seconds of the answers and those since this task came.
  int? _minutes;
  int? _since;
  bool _over = false;
  final _left = ValueNotifier(0);
  Timer? _clock;

  /// The answers already sent, and what the server said to each, by the number of the task.
  final sent = <Map<String, dynamic>>[];
  final replies = <int, Map<String, dynamic>>{};

  /// The task on the screen; equal to [count] at the end.
  int at = 0;

  PlayContext get ctx;
  int get count;

  /// Reads the mode's own settings; throws when this version of the app does not know them.
  void read(Map<String, dynamic> settings);

  /// Loads the map, and throws when it does not fit the tasks: an update is needed.
  Future<RiverData> load();

  /// The task in words.
  String taskText(int i, RiverData data);

  Widget map(RiverData data);

  /// What is under the map, or beside it, while the task waits for an answer.
  List<Widget> asking(RiverData data);

  /// The hint to the task on the screen, in words; the map may show it too, by [hinted].
  String hint(RiverData data);

  /// Whether there is anything to hint at yet.
  bool get canHint => true;

  /// What is answered so far, if it can be sent when the time runs out.
  Map<String, dynamic>? draft(RiverData data);

  /// The lines under the points.
  List<String> explanation(RiverData data);

  /// The river to tell more about after a right answer, from the catalogue.
  River? about(RiverData data);

  /// Whether [explanation] leaves the way to the sea to that card.
  bool get cardTellsWay => true;

  /// Where the answer to task [i], which earned too little, went wrong, and the right places if they are points.
  List<RiverMark> mistakes(int i, RiverData data) => [(at: placeOf(i, data), right: false)];

  /// The place sent with the answer to task [i], in cells.
  Offset placeOf(int i, RiverData data) =>
      data.toCells((sent[i]['lon'] as num).toDouble(), (sent[i]['lat'] as num).toDouble());

  /// The term task [i] is about, where a mode has several.
  String? term(int i) => null;

  /// A new task is on the screen.
  void fresh();

  S get s => ctx.s;
  int get _now => riverClock().millisecondsSinceEpoch ~/ 1000;
  String get _key => 'progress_${ctx.token}';
  bool get answered => at < sent.length;
  Map<String, dynamic>? get reply => answered ? replies[at] : null;

  @override
  void initState() {
    super.initState();
    try {
      final st = ctx.settings;
      read(st);
      system = st['system'] as String?;
      show = st['show'] as bool;
      named = st['names'] as bool;
      least = (st['least'] as num).toDouble();
      _hints = st['hints'] as bool? ?? false;
      _minutes = (st['minutes'] as num?)?.toInt();
    } on Object {
      _bad = true;
    }
    names = named;
    if (!_bad) _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _clock?.cancel();
    _left.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved != null && sent.isEmpty) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == ctx.resetAt) {
          final answers = [for (final a in d['sent'] as List) a as Map<String, dynamic>];
          final said = {
            for (final MapEntry(:key, :value) in (d['replies'] as Map<String, dynamic>).entries)
              int.parse(key): value as Map<String, dynamic>,
          };
          sent.addAll(answers.take(count));
          replies.addAll(said);
          at = ((d['at'] as num).toInt()).clamp(0, sent.length);
          hinted = !answered && (d['hinted'] as bool? ?? false);
          _since = answered ? null : (d['since'] as num?)?.toInt();
          _over = d['over'] as bool? ?? false;
          if (_over && !answered) at = count;
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answers.
      }
    }
    try {
      final data = await load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _failed = false;
      });
      _startClock();
    } on Object {
      if (mounted) setState(() => _failed = true);
      return;
    }
    _flush();
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _key,
    jsonEncode({
      'resetAt': ctx.resetAt,
      'sent': sent,
      'replies': {for (final MapEntry(:key, :value) in replies.entries) '$key': value},
      'at': at,
      if (hinted) 'hinted': true,
      'since': ?_since,
      if (_over) 'over': true,
    }),
  );

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    if (item['token'] != ctx.token || item['round'] is! int || !mounted) return;
    setState(() => replies[item['round'] as int] = reply);
    _save();
  }

  Future<void> _flush() async {
    _retry?.cancel();
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    if (refused == 'session_paused' || refused == 'session_closed') {
      ctx.onStopped(refused!.replaceFirst('session_', ''));
      return;
    }
    if (refused != null) setState(() => error = s[refused]);
    if (pending > 0) _retry = Timer(const Duration(seconds: 15), _flush);
  }

  /// The place on the map as it is sent: about a metre.
  ({double lat, double lon}) placeOn(RiverData data, Offset cells) {
    final p = data.toMap(cells);
    double short(double v) => (v * 1e5).roundToDouble() / 1e5;
    return (lat: short(p.latitude), lon: short(p.longitude));
  }

  // --- The student's time ---

  void _startClock() {
    if (_minutes == null || _over || at >= count) return;
    if (!answered && _since == null) {
      _since = _now;
      _save();
    }
    _clock ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _tick();
  }

  /// The seconds of the answers already given.
  int get _used => sent.fold(0, (a, x) => a + (x['seconds'] as num? ?? 0).toInt());

  /// Those since this task came: more than there were, when the page was closed meanwhile.
  int get _spent => _since == null ? 0 : max(0, _now - _since!);

  void _tick() {
    final left = _minutes! * 60 - _used - _spent;
    _left.value = max(0, left);
    if (left <= 0 && !answered && !busy) _timeUp();
  }

  /// What is answered of this task goes as it is; the tasks after it stay without an answer.
  Future<void> _timeUp() async {
    _clock?.cancel();
    _over = true;
    final data = _data!, last = draft(data);
    if (last != null) await send(last);
    if (!mounted) return;
    setState(() {
      if (!answered) at = count;
      _since = null;
    });
    await _save();
  }

  void _fresh() {
    hinted = false;
    _since = _minutes == null || _over || at >= count || answered ? null : _now;
    fresh();
  }

  /// Keeps the answer, which has a place of its own, and sends it.
  Future<void> send(Map<String, dynamic> answer) async {
    if (busy || answered) return;
    answer = {
      ...answer,
      if (hinted) 'hint': true,
      if (_minutes != null) 'seconds': min(_spent, max(0, _minutes! * 60 - _used)),
    };
    setState(() => busy = true);
    await _queue.add({
      'token': ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': at,
      'answer': answer,
      'lat': answer['lat'],
      'lon': answer['lon'],
    });
    sent.add(answer);
    // A test goes straight on: there is nothing to look at.
    if (!show) {
      at++;
      _fresh();
    } else {
      _since = null;
      hinted = false;
    }
    await _save();
    if (mounted) setState(() => busy = false);
    await _flush();
  }

  void _next() {
    setState(() {
      at = _over ? count : at + 1;
      error = null;
      _fresh();
    });
    _save();
  }

  void slow() {
    if (!mounted) return;
    setState(() => flat = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s['rivers_slow'])));
  }

  // --- The page ---

  Widget _message(String text, {VoidCallback? retry}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (retry != null) ...[const SizedBox(height: 12), FilledButton(onPressed: retry, child: Text(s['retry']))],
        ],
      ),
    ),
  );

  Widget _tool(String key, String tip, Widget child, VoidCallback onPressed, {bool on = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: IconButton.filledTonal(key: Key(key), tooltip: tip, isSelected: on, onPressed: onPressed, icon: child),
  );

  Widget _withTools(Widget map) => Stack(
    children: [
      Positioned.fill(child: map),
      Positioned(
        right: 8,
        top: 8,
        child: Column(
          children: [
            _tool(
              'rivers_flat',
              flat ? '3D' : '2D',
              Text(flat ? '3D' : '2D', style: const TextStyle(fontWeight: FontWeight.bold)),
              () => setState(() => flat = !flat),
            ),
            _tool('rivers_reset', s['relief3d_reset'], const Icon(Icons.restart_alt), () => view.currentState?.reset()),
            if (named)
              _tool(
                'rivers_names',
                s['rivers_names'],
                const Icon(Icons.label_outline),
                () => setState(() => names = !names),
                on: names,
              ),
          ],
        ),
      ),
    ],
  );

  /// As in the other games: the teacher sees the student under this name only.
  Widget _nick(TextTheme text) =>
      Text(s.f('play_nick', [nickname(_participant, ctx.lang)]), key: const Key('rivers_nick'), style: text.bodySmall);

  Widget _clockLine(TextTheme text) => _over
      ? Live(child: Text(s['mountains_time_over'], style: text.titleSmall))
      : ValueListenableBuilder(
          valueListenable: _left,
          // Said twice, not every second.
          builder: (_, left, _) => Live(
            on: left == 60 || left == 10,
            child: Text(
              s.f('mountains_left', [formatClock(left)]),
              key: const Key('rivers_clock'),
              style: text.titleSmall,
            ),
          ),
        );

  List<Widget> _hintPart(RiverData data) => [
    if (_hints && canHint && !hinted)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const Key('rivers_hint'),
          onPressed: busy
              ? null
              : () {
                  setState(() => hinted = true);
                  _save();
                },
          icon: const Icon(Icons.lightbulb_outline),
          label: Text(s['rivers_task_hint']),
        ),
      ),
    if (hinted && canHint)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Live(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lightbulb, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(hint(data), key: const Key('rivers_hint_text'))),
            ],
          ),
        ),
      ),
  ];

  Widget _panel(RiverData data, TextTheme text) {
    final reply = this.reply;
    final next = FilledButton(
      key: const Key('rivers_next'),
      onPressed: _next,
      child: Text(s[at == count - 1 || _over ? 'rivers_finish' : 'rivers_next']),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Here and not with the task: this part scrolls where large letters leave little room.
        _nick(text),
        const SizedBox(height: 4),
        if (error != null)
          Live(
            child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (!answered) ...[
          ..._hintPart(data),
          ...asking(data),
        ] else if (reply == null) ...[
          Live(child: Text(s['rivers_waiting'])),
          const SizedBox(height: 8),
          next,
        ] else ...[
          Live(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.f('rivers_points', [(reply['score'] as num? ?? 0).round()]),
                  key: const Key('rivers_score'),
                  style: text.titleLarge,
                ),
                for (final l in explanation(data)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l)),
              ],
            ),
          ),
          if ((reply['score'] as num? ?? 0) >= riverGood)
            if (about(data) case final r?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: RiverCard(key: const Key('rivers_about'), data: data, river: r, s: s, way: cardTellsWay),
              ),
          const SizedBox(height: 8),
          next,
        ],
        const SizedBox(height: 4),
        MapCredit(riverCredits(data, flat: flat)),
      ],
    );
  }

  /// The terms of the tasks answered, the hardest first, each with its average; empty when there is only one.
  List<String> _terms() {
    final points = <String, List<num>>{};
    for (var i = 0; i < sent.length; i++) {
      if ((term(i), replies[i]?['score']) case (final String t, final num v)) (points[t] ??= []).add(v);
    }
    if (points.length < 2) return const [];
    final all = [
      for (final MapEntry(:key, :value) in points.entries)
        (term: key, points: (value.fold<num>(0, (a, b) => a + b) / value.length).round()),
    ]..sort((a, b) => a.points.compareTo(b.points));
    return [for (final t in all) '${t.term}: ${t.points}'];
  }

  /// The places of the mistakes, on a still map: the page scrolls over it.
  List<Widget> _mistakeMap(RiverData data, TextTheme text) {
    final marks = [
      for (var i = 0; i < sent.length; i++)
        if (replies[i]?['score'] case final num v when v < riverGood) ...mistakes(i, data),
    ];
    if (marks.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Semantics(header: true, child: Text(s['rivers_mistakes'], style: text.titleMedium)),
      Text(s[marks.any((m) => m.right) ? 'rivers_mistakes_both' : 'rivers_mistakes_own'], style: text.bodySmall),
      const SizedBox(height: 8),
      SizedBox(
        height: 260,
        child: IgnorePointer(
          child: RiverMapView(
            key: const Key('rivers_mistake_map'),
            data: data,
            s: s,
            system: system == null ? null : data.byId(system!),
            flat: true,
            flow: false,
            still: true,
            divide: false,
            basin: false,
            ends: false,
            shortest: least,
            marks: marks,
          ),
        ),
      ),
      MapCredit(riverCredits(data, flat: true)),
    ];
  }

  Widget _end(RiverData data, TextTheme text) {
    final scores = [
      // A task the time did not reach earns nothing.
      for (var i = 0; i < count; i++) i >= sent.length ? 0 : (replies[i]?['score'] as num?)?.round(),
    ];
    final known = scores.nonNulls.toList();
    final good = known.where((v) => v >= riverGood).length;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Semantics(
              header: true,
              child: Text(s[_over ? 'mountains_time_over' : 'rivers_done'], style: text.titleLarge),
            ),
            _nick(text),
            const SizedBox(height: 8),
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (_over && sent.length < count) ...[
              Text(s.f('rivers_over', [sent.length, count]), key: const Key('rivers_time_over')),
              const SizedBox(height: 8),
            ],
            if (!show)
              Text(s['rivers_exam_done'])
            else ...[
              if (known.isNotEmpty) ...[
                Text(
                  s.f('rivers_total', [(known.reduce((a, b) => a + b) / known.length).round()]),
                  key: const Key('rivers_total'),
                  style: text.titleMedium,
                ),
                Text(s.f('rivers_good_n', [good, known.length - good])),
                Text(s['rivers_good_note'], style: text.bodySmall),
              ],
              if (known.length < count) Text(s['rivers_waiting']),
              if (_terms() case final terms when terms.isNotEmpty) ...[
                const SizedBox(height: 16),
                Semantics(header: true, child: Text(s['rivers_terms'], style: text.titleMedium)),
                Text(terms.join(' · '), key: const Key('rivers_my_terms')),
              ],
              ..._mistakeMap(data, text),
              const SizedBox(height: 16),
              Semantics(header: true, child: Text(s['rivers_tasks'], style: text.titleMedium)),
              for (var i = 0; i < count; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${i + 1}. ${taskText(i, data)}'),
                  trailing: RowEnd(child: Text(scores[i] == null ? '…' : '${scores[i]}', style: text.titleMedium)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_bad) return _message(s['session_unreadable']);
    if (_failed) return _message(s['rivers_failed'], retry: _load);
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final text = Theme.of(context).textTheme;
    if (at >= count) return _end(data, text);
    final task = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.f('rivers_task_n', [at + 1, count]), style: text.bodySmall),
        if (_minutes != null) _clockLine(text),
        Live(
          child: Text(taskText(at, data), key: const Key('rivers_task'), style: text.titleMedium),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Beside the map where there is room; on a phone above and under it, the lower part never over half.
        if (box.maxWidth >= 800) {
          return Row(
            children: [
              Expanded(child: _withTools(map(data))),
              SizedBox(
                width: 320,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [task, const SizedBox(height: 16), _panel(data, text)],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: task),
            Expanded(child: _withTools(map(data))),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: _panel(data, text)),
            ),
          ],
        );
      },
    );
  }
}

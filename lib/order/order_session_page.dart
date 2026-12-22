import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../duel/duel.dart' show DuelMap;
import '../l10n.dart';
import '../nicknames.dart';
import '../session_base.dart';
import 'order.dart';
import 'order_answer.dart';

/// One student's answer to one question.
class OrderRow {
  final String participantId;
  final int round, score;
  final List<String> order;
  const OrderRow(this.participantId, this.round, this.score, this.order);

  static OrderRow? of(Map<String, dynamic> j) {
    try {
      final answer = j['answer'] as Map<String, dynamic>;
      return OrderRow(
        j['participantId'] as String,
        (j['round'] as num).toInt(),
        (j['score'] as num?)?.toInt() ?? 0,
        (answer['order'] as List).cast<String>(),
      );
    } on Object {
      return null;
    }
  }
}

/// The teacher's page for an order session: per question how many answered and the average, the answer as a list
/// and a map with the class's (or one student's) order, and each student's total. No live map: the panel is all.
class OrderSessionPage extends SessionPageBase {
  /// The places of a map, for where they lie; the default reads the app's own maps. Tests give their own.
  final Future<List<OrderPlace>> Function(String map)? loadPlaces;
  final Future<DuelMap> Function()? loadMap;
  const OrderSessionPage({
    super.key,
    required super.settings,
    required super.session,
    super.showQrOnOpen,
    this.loadPlaces,
    this.loadMap,
  });
  @override
  State<OrderSessionPage> createState() => _OrderSessionPageState();
}

class _OrderSessionPageState extends SessionPageState<OrderSessionPage> {
  List<OrderRow> _rows = const [];
  Map<String, OrderPlace>? _places;

  /// The same answers for an open answer page, which follows them as they come.
  final _live = ValueNotifier<List<OrderRow>>(const []);

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _st => session.settings;
  String get _map => _st['map'] as String? ?? 'world';
  String get _direction => _st['direction'] as String? ?? 'ns';
  List<Map<String, dynamic>> get _questions => [
    for (final q in (_st['questions'] as List? ?? const [])) (q as Map).cast<String, dynamic>(),
  ];

  @override
  void initState() {
    super.initState();
    final load = widget.loadPlaces ?? ((m) => orderPlaces(m, small: true));
    load(_map).then((ps) {
      if (mounted) setState(() => _places = {for (final p in ps) p.id: p});
    }, onError: (Object _) {});
  }

  @override
  bool get hasMap => false;

  @override
  void onRows(List<Map<String, dynamic>> rows) {
    _rows = [for (final r in rows) ?OrderRow.of(r)];
    _live.value = _rows;
  }

  @override
  List<LatLng> get fitPoints => const [];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _rows.map((r) => r.participantId).toSet().length;

  String _csv(String v) => '"${v.replaceAll('"', '""')}"';

  @override
  String exportCsv() {
    final out = StringBuffer('﻿nickname,question,order,score\r\n');
    for (final r in _rows) {
      out.write('${_csv(nickname(r.participantId, lang))},${r.round + 1},${_csv(r.order.join(' > '))},${r.score}\r\n');
    }
    return out.toString();
  }

  @override
  String exportGeoJson() => jsonEncode({'type': 'FeatureCollection', 'features': []});

  @override
  List<Widget> mapLayers() => const [];
  @override
  List<Widget> mapOverlays() => const [];

  List<OrderPlace>? _itemsOf(int round) {
    final places = _places;
    if (places == null) return null;
    final items = [for (final i in (_questions[round]['items'] as List).cast<Map<String, dynamic>>()) places[i['id']]];
    return items.contains(null) ? null : items.cast<OrderPlace>();
  }

  void _showAnswer(int round) {
    final items = _itemsOf(round);
    if (items == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AnswerPage(
          title: s.f('order_question', [round + 1]),
          rows: _live,
          round: round,
          items: items,
          map: _map,
          direction: _direction,
          lang: lang,
          s: s,
          loadMap: widget.loadMap,
        ),
      ),
    );
  }

  @override
  Widget panel() {
    final questions = _questions;
    if (questions.isEmpty) return Center(child: Text(s['session_unreadable']));
    final text = Theme.of(context).textTheme;
    final totals = <String, int>{};
    for (final r in _rows) {
      totals[r.participantId] = (totals[r.participantId] ?? 0) + r.score;
    }
    final ranked = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s['order_task_$_direction'], style: text.titleLarge),
            Text(s['duel_map_$_map'], style: text.bodyMedium),
            const SizedBox(height: 12),
            for (final (i, _) in questions.indexed)
              Builder(
                builder: (context) {
                  final mine = [
                    for (final r in _rows)
                      if (r.round == i) r,
                  ];
                  final average = mine.isEmpty
                      ? null
                      : (mine.map((r) => r.score).reduce((a, b) => a + b) / mine.length).round();
                  return Card(
                    key: Key('order_session_q_$i'),
                    child: ListTile(
                      title: Text(s.f('order_question', [i + 1])),
                      subtitle: Text(
                        [
                          s.f('order_answered', [mine.length]),
                          if (average != null) s.f('order_average', [average]),
                        ].join(' · '),
                      ),
                      trailing: RowEnd(child: FilledButton.tonalIcon(
                        key: Key('order_show_$i'),
                        onPressed: _places == null ? null : () => _showAnswer(i),
                        icon: const Icon(Icons.visibility),
                        label: Text(s['order_show_answer']),
                      )),
                    ),
                  );
                },
              ),
            const SizedBox(height: 16),
            Text(s['order_total'], style: text.titleMedium),
            if (ranked.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s['order_nobody'])),
            for (final (i, e) in ranked.indexed)
              ListTile(
                key: Key('order_total_$i'),
                dense: true,
                leading: Text('${i + 1}'),
                title: Text(nickname(e.key, lang)),
                trailing: RowEnd(child: Text('${e.value}', style: text.titleMedium)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The answer of one question for the projector: list and map, the class's order on it, or one student's.
class _AnswerPage extends StatefulWidget {
  final String title, map, direction, lang;
  final ValueListenable<List<OrderRow>> rows;
  final int round;
  final List<OrderPlace> items;
  final S s;
  final Future<DuelMap> Function()? loadMap;
  const _AnswerPage({
    required this.title,
    required this.rows,
    required this.round,
    required this.items,
    required this.map,
    required this.direction,
    required this.lang,
    required this.s,
    this.loadMap,
  });
  @override
  State<_AnswerPage> createState() => _AnswerPageState();
}

class _AnswerPageState extends State<_AnswerPage> {
  /// Null: the class.
  String? _student;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.rows,
    builder: (context, all, _) => _page(context, [
      for (final r in all)
        if (r.round == widget.round) r,
    ]),
  );

  Widget _page(BuildContext context, List<OrderRow> rows) {
    final s = widget.s;
    final one = _student == null ? null : rows.where((r) => r.participantId == _student).firstOrNull;
    // A student whose answer is gone (hidden) is let go: if it comes back, the class view stays.
    if (one == null) _student = null;
    final marks = one != null
        ? positionsOf(one.order)
        : (rows.isEmpty ? null : classPositions([for (final r in rows) r.order]));
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s['order_task_${widget.direction}'], style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                if (rows.isEmpty)
                  Text(s['order_nobody'])
                else
                  Named(
                    s['order_student'],
                    child: DropdownButton<String?>(
                      itemHeight: null, // as high as its text needs
                      key: const Key('order_who'),
                      // A student whose answer was deleted meanwhile: back to the class.
                      value: one?.participantId,
                      items: [
                        DropdownMenuItem(value: null, child: Text(s['order_class'])),
                        for (final r in rows)
                          DropdownMenuItem(
                            value: r.participantId,
                            child: Text('${nickname(r.participantId, widget.lang)} · ${r.score}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _student = v),
                    ),
                  ),
                const SizedBox(height: 8),
                OrderAnswerView(
                  s: s,
                  lang: widget.lang,
                  map: widget.map,
                  direction: widget.direction,
                  items: widget.items,
                  marks: marks,
                  who: one == null ? null : nickname(one.participantId, widget.lang),
                  loadMap: widget.loadMap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

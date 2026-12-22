import 'package:flutter/material.dart';

import '../a11y.dart';
import '../duel/duel.dart' show DuelMap;
import '../l10n.dart';
import 'order.dart';
import 'order_answer.dart';

/// The order game on the big screen: the class agrees on an order, the teacher (or a student at the board) drags
/// the names into it and checks. Nothing is sent or stored.
class OrderScreenPage extends StatefulWidget {
  final S s;
  final String lang;
  final String map;
  final String direction;

  /// Each question's places in the order they first appear.
  final List<OrderQuestion> questions;
  final Future<DuelMap> Function()? loadMap;
  const OrderScreenPage({
    super.key,
    required this.s,
    required this.lang,
    required this.map,
    required this.direction,
    required this.questions,
    this.loadMap,
  });

  @override
  State<OrderScreenPage> createState() => _OrderScreenPageState();
}

class _OrderScreenPageState extends State<OrderScreenPage> {
  int _at = 0;
  late List<OrderPlace> _current = [...widget.questions.first.items];
  bool _checked = false;
  final _scores = <int>[];

  S get s => widget.s;
  bool get _over => _at >= widget.questions.length;

  void _check() => setState(() {
    _checked = true;
    _scores.add(pairScore([for (final p in _current) p.id], widget.questions[_at].rightOrder(widget.direction)));
  });

  void _next() => setState(() {
    _at++;
    _checked = false;
    if (!_over) _current = [...widget.questions[_at].items];
  });

  Widget _ordering(TextTheme text) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(s['order_top_${widget.direction}'], style: text.labelLarge, textAlign: TextAlign.center),
      const SizedBox(height: 4),
      ReorderableListView(
        key: const Key('order_screen_list'),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        onReorder: (from, to) => setState(() {
          if (to > from) to--;
          _current.insert(to, _current.removeAt(from));
        }),
        children: [
          for (final (i, p) in _current.indexed)
            ReorderableDragStartListener(
              key: ValueKey(p.id),
              index: i,
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  leading: Text('${i + 1}', style: text.headlineSmall),
                  title: Text(p.name(widget.lang), style: text.headlineSmall),
                  trailing: const Icon(Icons.drag_handle, size: 32),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(s['order_bottom_${widget.direction}'], style: text.labelLarge, textAlign: TextAlign.center),
    ],
  );

  Widget _summary(TextTheme text) {
    final total = _scores.isEmpty ? 0 : (_scores.reduce((a, b) => a + b) / _scores.length).round();
    return Column(
      key: const Key('order_screen_summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s['order_summary'], style: text.headlineMedium),
        const SizedBox(height: 12),
        for (final (i, score) in _scores.indexed)
          ListTile(
            title: Text(s.f('order_question', [i + 1]), style: text.titleLarge),
            trailing: RowEnd(child: Text('$score', style: text.titleLarge)),
          ),
        const Divider(),
        ListTile(title: Text(s.f('order_average', [total]), style: text.headlineSmall)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_over ? s['game_order'] : '${s.f('order_question', [_at + 1])} / ${widget.questions.length}'),
      ),
      bottomNavigationBar: _over
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: Key(_checked ? 'order_next' : 'order_check'),
                        onPressed: _checked ? _next : _check,
                        icon: Icon(_checked ? Icons.arrow_forward : Icons.fact_check),
                        label: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(s[_checked ? 'next' : 'order_check']),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (_over)
                _summary(text)
              else ...[
                Text(s['order_task_${widget.direction}'], style: text.headlineMedium),
                const SizedBox(height: 16),
                if (!_checked)
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: _ordering(text))
                else ...[
                  Text(
                    s.f('order_score', [_scores.last]),
                    key: const Key('order_screen_score'),
                    style: text.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  OrderAnswerView(
                    s: s,
                    lang: widget.lang,
                    map: widget.map,
                    direction: widget.direction,
                    items: widget.questions[_at].items,
                    marks: positionsOf([for (final p in _current) p.id]),
                    loadMap: widget.loadMap,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

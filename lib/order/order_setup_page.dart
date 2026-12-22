import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../duel/duel.dart';
import '../duel/duel_page.dart' show duelCredits;
import '../l10n.dart';
import '../map_credit.dart';
import 'order.dart';
import 'order_screen_page.dart';

/// The teacher sets the order game: map, direction, how many places and questions, and which places. On phones the
/// page gives back the session's settings; on the big screen it opens the game right away, with nothing sent.
class OrderSetupPage extends StatefulWidget {
  final S s;
  final String lang;
  final bool screen;

  /// The places of a map; the default reads the app's own maps. Tests give their own.
  final Future<List<OrderPlace>> Function(String map, bool small)? load;
  final Random? random;
  const OrderSetupPage({super.key, required this.s, required this.lang, required this.screen, this.load, this.random});

  @override
  State<OrderSetupPage> createState() => _OrderSetupPageState();
}

class _OrderSetupPageState extends State<OrderSetupPage> {
  late final Random _random = widget.random ?? Random();
  String _map = 'world';
  bool _small = false;
  String _direction = 'ns';
  int _count = 5;
  int _questions = 5;
  List<OrderPlace>? _places;
  int _max = 0;
  List<OrderQuestion> _picked = [];
  int _loading = 0;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final ticket = ++_loading;
    setState(() => _places = null);
    final load = widget.load ?? ((m, small) => orderPlaces(m, small: small));
    final places = await load(_map, _small);
    if (!mounted || ticket != _loading) return;
    setState(() {
      _places = places;
      _pick();
    });
  }

  void _pick() {
    final places = _places;
    if (places == null) return;
    _max = maxCount(places, _map, _direction);
    if (_count > _max && _max >= orderCounts.first) _count = _max;
    _picked = _count > _max ? [] : pickQuestions(places, _map, _direction, _count, _questions, _random);
  }

  void _set(VoidCallback change, {bool reload = false}) {
    change();
    if (reload) {
      _reload();
    } else {
      setState(_pick);
    }
  }

  Future<void> _swap(int q, int i) async {
    final question = _picked[q];
    final options = swapCandidates(question, i, _places!, _map, _direction)
      ..sort((a, b) => a.name(widget.lang).compareTo(b.name(widget.lang)));
    final chosen = await showDialog<OrderPlace>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.f('order_swap_title', [question.items[i].name(widget.lang)])),
        children: [
          if (options.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(s['order_swap_none'])),
          for (final o in options)
            SimpleDialogOption(
              key: Key('order_swap_${o.id}'),
              onPressed: () => Navigator.pop(context, o),
              child: Text(o.name(widget.lang)),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _picked[q] = OrderQuestion([...question.items]..[i] = chosen));
  }

  void _go() {
    if (widget.screen) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OrderScreenPage(
            s: s,
            lang: widget.lang,
            map: _map,
            direction: _direction,
            questions: [for (final q in _picked) shuffledForPlay(q, _direction, _random)],
          ),
        ),
      );
    } else {
      Navigator.pop(context, {'order': orderSettings(_map, _direction, _picked)});
    }
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _chips<T>(
    String key,
    List<T> values,
    T selected,
    String Function(T) label,
    ValueChanged<bool>? Function(T) on,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final v in values)
        ChoiceChip(key: Key('${key}_$v'), label: Text(label(v)), selected: v == selected, onSelected: on(v)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final georgia = duelGeorgiaMaps.contains(_map);
    final ready = _places != null && _picked.isNotEmpty;
    ValueChanged<bool>? pickMap(String m) =>
        (_) => _set(() => _map = m, reload: true);
    return Scaffold(
      appBar: AppBar(title: Text(s['game_order'])),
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
                  key: const Key('order_go'),
                  onPressed: ready ? _go : null,
                  icon: Icon(widget.screen ? Icons.play_arrow : Icons.check),
                  label: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(s[widget.screen ? 'order_start' : 'create']),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(s['order_how'], style: text.bodyMedium),
              _title(s['duel_world']),
              _chips('order_map', duelWorldMaps, _map, (m) => s['duel_map_$m'], pickMap),
              _title(s['duel_georgia']),
              _chips('order_map', duelGeorgiaMaps, _map, (m) => s['duel_map_$m'], pickMap),
              if (!georgia)
                SwitchListTile(
                  key: const Key('order_small'),
                  contentPadding: const EdgeInsets.only(top: 12),
                  title: Text(s['duel_small']),
                  subtitle: Text(s['duel_small_hint']),
                  value: _small,
                  onChanged: (v) => _set(() => _small = v, reload: true),
                ),
              _title(s['order_direction']),
              _chips(
                'order_dir',
                orderDirections,
                _direction,
                (d) => s['order_dir_$d'],
                (d) =>
                    (_) => _set(() => _direction = d),
              ),
              _title(s['order_count']),
              _chips(
                'order_count',
                orderCounts,
                _count,
                (c) => '$c',
                (c) => _places != null && c > _max ? null : (_) => _set(() => _count = c),
              ),
              if (_places != null && _max < orderCounts.first)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    s['order_count_off'],
                    style: text.bodySmall?.copyWith(color: textColour(context, Colors.red.shade700)),
                  ),
                ),
              _title(s['order_questions']),
              _chips(
                'order_questions',
                orderQuestionCounts,
                _questions,
                (n) => '$n',
                (n) =>
                    (_) => _set(() => _questions = n),
              ),
              const SizedBox(height: 16),
              if (_places == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (_picked.isNotEmpty && _picked.length < _questions)
                  Text(s.f('order_fewer', [_picked.length]), style: text.bodySmall),
                for (final (q, question) in _picked.indexed)
                  Card(
                    key: Key('order_question_$q'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.f('order_question', [q + 1]), style: text.titleSmall),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (i, p) in question.items.indexed)
                                InputChip(
                                  key: Key('order_place_${q}_$i'),
                                  label: Text(p.name(widget.lang)),
                                  deleteIcon: const Icon(Icons.swap_horiz, size: 18),
                                  deleteButtonTooltipMessage: s['order_swap'],
                                  onDeleted: () => _swap(q, i),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_picked.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('order_new'),
                      onPressed: () => setState(_pick),
                      icon: const Icon(Icons.refresh),
                      label: Text(s['order_new_places']),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              MapCredit(duelCredits(georgia), alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}

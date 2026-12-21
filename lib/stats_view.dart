import 'package:flutter/material.dart';

import 'a11y.dart';
import 'api.dart';
import 'l10n.dart';
import 'usage_page.dart' show groupDigits;

/// The owner's usage statistics (GET /api/stats, worker/src/stats.ts): totals, teachers and games for a period, and
/// sessions per week. Students are counted per session.
class StatsView extends StatefulWidget {
  final S s;

  /// The statistics for the last [days] days, or for all time when null.
  final Future<Map<String, dynamic>> Function(int? days) load;

  /// Each change asks the server again (the page's refresh button).
  final Listenable? refresh;
  const StatsView({super.key, required this.s, required this.load, this.refresh});

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> with AutomaticKeepAliveClientMixin {
  // Switching tabs keeps the numbers instead of asking the server again.
  @override
  bool get wantKeepAlive => true;

  static const _periods = <int?>[7, 30, 180, 365, null];
  int? _days = 30;
  Map<String, dynamic>? _data;
  String? _error;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final days = _days;
    setState(() {
      _error = null;
      _data = null;
    });
    try {
      final data = await widget.load(days);
      if (mounted && days == _days) setState(() => _data = data);
    } on Exception catch (e) {
      if (!mounted || days != _days) return;
      setState(() => _error = s.f('failed', [e is ApiError ? s[e.key] : s['no_connection']]));
    }
  }

  String _date(int sec) {
    final d = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  String _game(String id) => s['game_$id'];

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = _data;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final p in _periods)
              ChoiceChip(
                key: Key('stats_days_${p ?? 'all'}'),
                label: Text(p == null ? s['stats_all_time'] : s.f('stats_days', [p])),
                selected: _days == p,
                onSelected: (_) {
                  setState(() => _days = p);
                  _load();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Live(child: Text(_error!))
        else if (data == null)
          const Center(child: CircularProgressIndicator())
        else
          ..._content(context, data, text),
      ],
    );
  }

  List<Widget> _content(BuildContext context, Map<String, dynamic> data, TextTheme text) {
    final totals = (data['totals'] as Map).cast<String, dynamic>();
    final teachers = (data['teachers'] as List).cast<Map<String, dynamic>>();
    final games = (data['games'] as List).cast<Map<String, dynamic>>();
    final weeks = (data['weeks'] as List).cast<Map<String, dynamic>>();
    String counts(Map<String, dynamic> r) => s.f('stats_counts', [
      groupDigits(r['sessions'] as num),
      groupDigits(r['students'] as num),
      groupDigits(r['answers'] as num),
    ]);
    return [
      Row(
        children: [
          for (final k in ['sessions', 'students', 'answers'])
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(groupDigits(totals[k] as num), style: text.headlineSmall),
                      Text(s['stats_$k'], style: text.bodySmall, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      if ((totals['sessions'] as num) == 0)
        Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(s['stats_none'])),
      if (weeks.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(s['stats_weeks'], style: text.titleMedium),
        const SizedBox(height: 8),
        _WeekBars(key: const Key('stats_weeks'), weeks: weeks, s: s),
      ],
      if (teachers.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(s['stats_teachers'], style: text.titleMedium),
        for (var i = 0; i < teachers.length; i++)
          ListTile(
            key: Key('stats_teacher_$i'),
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text(
              teachers[i]['owner'] == true
                  ? s['stats_owner']
                  : (teachers[i]['name'] as String?) ?? s['stats_deleted_teacher'],
            ),
            subtitle: Text(
              [
                counts(teachers[i]),
                s.f('stats_last', [_date((teachers[i]['last'] as num).toInt())]),
                if ((teachers[i]['games'] as List).isNotEmpty)
                  (teachers[i]['games'] as List).cast<String>().map(_game).join(', '),
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
      ],
      if (games.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(s['stats_games'], style: text.titleMedium),
        for (final g in games)
          ListTile(
            key: Key('stats_game_${g['game']}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            enabled: (g['sessions'] as num) > 0,
            title: Text(_game(g['game'] as String)),
            subtitle: Text('${counts(g)} · ${s.f('stats_game_teachers', [g['teachers']])}'),
          ),
      ],
      const SizedBox(height: 12),
      Text(s['stats_screen_note'], style: text.bodySmall),
    ];
  }
}

/// Sessions per week as bars, the latest on the right.
class _WeekBars extends StatelessWidget {
  final List<Map<String, dynamic>> weeks;
  final S s;
  const _WeekBars({super.key, required this.weeks, required this.s});

  @override
  Widget build(BuildContext context) {
    final shown = weeks.length > 26 ? weeks.sublist(weeks.length - 26) : weeks;
    final top = shown.map((w) => w['sessions'] as num).fold<num>(1, (a, b) => b > a ? b : a);
    final colour = Theme.of(context).colorScheme.primary;
    final small = Theme.of(context).textTheme.labelSmall;
    return SizedBox(
      height: 90 + 30 * textGrowth(context),
      child: LayoutBuilder(
        // A few weeks don't stretch into wide blocks.
        builder: (context, box) {
          final width = (box.maxWidth / shown.length).clamp(8.0, 48.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final w in shown)
                SizedBox(
                  width: width,
                  child: Tooltip(
                    message: s.f('stats_week_of', [w['week'], w['sessions']]),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${w['sessions']}',
                          style: small,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                        ),
                        Container(
                          height: 90 * (w['sessions'] as num) / top,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: colour,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

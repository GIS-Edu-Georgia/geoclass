import 'package:flutter/material.dart';

import 'a11y.dart';
import 'api.dart';
import 'l10n.dart';
import 'settings.dart';
import 'stats_view.dart';

/// One line of the page: a count against its free limit. [value] is null when the count can't be read.
class UsageMeter {
  final String label;
  final num? value;
  final num limit;
  final bool bytes;
  const UsageMeter(this.label, this.value, this.limit, {this.bytes = false});

  double? get share => value == null ? null : (value! / limit).clamp(0, 1).toDouble();
}

/// 2340 → "2 340".
String groupDigits(num n) {
  final digits = n.round().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(' ');
    out.write(digits[i]);
  }
  return out.toString();
}

/// 348160 → "340 KB" (powers of 1000, as Cloudflare states its limits).
String sizeOf(num bytes) {
  const units = ['B', 'KB', 'MB', 'GB'];
  var v = bytes.toDouble();
  var u = 0;
  while (v >= 1000 && u < units.length - 1) {
    v /= 1000;
    u++;
  }
  final shown = v >= 100 || u == 0 ? '${v.round()}' : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  return '$shown ${units[u]}';
}

/// Green below half a limit, amber from half, red from 80%.
Color shareColor(double share, ColorScheme scheme) => share >= 0.8
    ? scheme.error
    : share >= 0.5
    ? Colors.amber.shade700
    : Colors.green.shade600;

String _clock(int seconds) {
  final t = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  return '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
}

/// The owner's resource page: how close today's use is to Cloudflare's free limits (worker/src/usage.ts).
class UsagePage extends StatefulWidget {
  final Settings settings;

  /// Stands in for the server in tests.
  final Future<Map<String, dynamic>> Function(bool fresh)? load;

  /// Stands in for the server's statistics in tests.
  final Future<Map<String, dynamic>> Function(int? days)? loadStats;
  const UsagePage({super.key, required this.settings, this.load, this.loadStats});
  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  final _statsRefresh = ValueNotifier(0);

  @override
  void dispose() {
    _statsRefresh.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  S get s => widget.settings.s;

  @override
  void initState() {
    super.initState();
    _load(false);
  }

  Future<void> _load(bool fresh) async {
    setState(() => _busy = true);
    try {
      final data = await (widget.load ?? (f) => Api(teacherKey: widget.settings.teacherKey).usage(fresh: f))(fresh);
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = s.f('failed', [e is ApiError ? s[e.key] : s['no_connection']]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s['usage']),
          actions: [
            // Refreshes the tab in view.
            Builder(
              builder: (context) => IconButton(
                tooltip: s['refresh'],
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  if (DefaultTabController.of(context).index == 1) {
                    _statsRefresh.value++;
                  } else if (!_busy) {
                    _load(true);
                  }
                },
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(key: const Key('usage_tab_resources'), text: s['usage_tab_resources']),
              Tab(key: const Key('usage_tab_stats'), text: s['usage_tab_stats']),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              _body(context),
              StatsView(
                s: s,
                refresh: _statsRefresh,
                load: widget.loadStats ?? (days) => Api(teacherKey: widget.settings.teacherKey).stats(days: days),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final data = _data;
    if (data == null) {
      return Center(child: _error != null ? Live(child: Text(_error!)) : const CircularProgressIndicator());
    }
    final limits = (data['limits'] as Map).cast<String, num>();
    final today = (data['today'] as Map).cast<String, dynamic>();
    final storage = (data['storage'] as Map).cast<String, dynamic>();
    final classes = (data['classes'] as Map).cast<String, dynamic>();
    final days = (data['days'] as List).cast<Map<String, dynamic>>();
    final analytics = data['analytics'] as String;

    final daily = [
      UsageMeter(s['usage_worker'], today['workerRequests'] as num?, limits['workerRequests']!),
      UsageMeter(s['usage_d1_read'], today['d1RowsRead'] as num?, limits['d1RowsRead']!),
      UsageMeter(s['usage_d1_write'], today['d1RowsWritten'] as num?, limits['d1RowsWritten']!),
      UsageMeter(s['usage_do'], today['doRequests'] as num?, limits['doRequests']!),
    ];
    final stored = [
      UsageMeter(s['usage_db'], storage['dbBytes'] as num?, limits['dbBytes']!, bytes: true),
      UsageMeter(s.f('usage_r2', [storage['r2Objects']]), storage['r2Bytes'] as num?, limits['r2Bytes']!, bytes: true),
    ];
    final worst = [...daily, ...stored].map((m) => m.share ?? 0).fold<double>(0, (a, b) => b > a ? b : a);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final problems = (data['problems'] as List? ?? const []).map((p) => (p as Map)['dataset']).join(', ');

    Widget title(String t) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(t, style: text.titleMedium),
    );

    return RefreshIndicator(
      onRefresh: () => _load(true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(Icons.circle, color: shareColor(worst, scheme)),
              title: Text(s[worst >= 0.8 ? 'usage_high' : (worst >= 0.5 ? 'usage_warn' : 'usage_ok')]),
              subtitle: Text(
                '${s.f('usage_resets', [_clock(data['resetsAt'] as int)])}\n'
                '${s.f('usage_updated', [_clock(data['generatedAt'] as int)])}',
              ),
            ),
          ),
          if (analytics == 'not_set')
            _notice(context, Icons.key_off, s['usage_not_set'])
          else if (analytics != 'ok')
            _notice(context, Icons.warning_amber, s.f('usage_partial', [problems])),
          title(s['usage_today']),
          for (final m in daily) _meter(context, m),
          if (today['workerErrors'] != null) Text(s.f('usage_errors', [groupDigits(today['workerErrors'] as num)])),
          title(s['usage_storage']),
          for (final m in stored) _meter(context, m),
          if (days.isNotEmpty) ...[
            title(s['usage_days']),
            _DayChart(days: days, limit: limits['workerRequests']!, s: s),
          ],
          title(s['usage_classes']),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (key, label) in [
                ('sessions', 'usage_sessions'),
                ('students', 'usage_students'),
                ('answers', 'usage_answers'),
              ])
                _Stat(value: groupDigits(classes[key] as num? ?? 0), label: s[label]),
            ],
          ),
          const SizedBox(height: 24),
          Text(s['usage_note'], style: text.bodySmall),
        ],
      ),
    );
  }

  Widget _notice(BuildContext context, IconData icon, String message) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: ListTile(leading: Icon(icon), title: Text(message)),
  );

  Widget _meter(BuildContext context, UsageMeter m) {
    final scheme = Theme.of(context).colorScheme;
    final show = m.bytes ? sizeOf : groupDigits;
    final share = m.share;
    final percent = share == null ? '' : ' · ${(share * 100) < 1 && share > 0 ? '<1' : (share * 100).round()}%';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The numbers go under the name when both don't fit on one line.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(m.label),
              Text(
                m.value == null ? '— / ${show(m.limit)}' : '${show(m.value!)} / ${show(m.limit)}$percent',
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share ?? 0,
              minHeight: 8,
              color: share == null ? scheme.outlineVariant : shareColor(share, scheme),
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 96),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: text.headlineSmall),
          Text(label, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// One column a day, scaled to the busiest day; a day past half the limit is coloured like the meters.
class _DayChart extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  final num limit;
  final S s;
  const _DayChart({required this.days, required this.limit, required this.s});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final values = [for (final d in days) (d['workerRequests'] as num? ?? 0)];
    final most = values.fold<num>(0, (a, b) => b > a ? b : a);
    final text = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.f('usage_max', [groupDigits(most)]), style: text),
        const SizedBox(height: 6),
        SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: Tooltip(
                    message: '${days[i]['date']}: ${groupDigits(values[i])}',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: most == 0 ? 1 : (120 * values[i] / most).clamp(1, 120).toDouble(),
                      decoration: BoxDecoration(
                        color: values[i] / limit >= 0.5 ? shareColor(values[i] / limit, scheme) : scheme.primary,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text((days.first['date'] as String).substring(5), style: text),
            const Spacer(),
            Text((days.last['date'] as String).substring(5), style: text),
          ],
        ),
      ],
    );
  }
}

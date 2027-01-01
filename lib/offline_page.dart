import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'a11y.dart';
import 'l10n.dart';
import 'terrain/dem_loader.dart';
import 'terrain/elevation.dart';

/// Settings → Online and offline: what works without internet, what needs it once, what always needs it; and the
/// terrain areas kept on this phone, with a button that saves them all (docs/superpowers/specs/2026-12-19-offline-design.md).
class OfflinePage extends StatefulWidget {
  final S s;
  final DemLoader? loader;

  /// Stands in for kIsWeb in tests.
  final bool? web;
  const OfflinePage({super.key, required this.s, this.loader, this.web});

  @override
  State<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends State<OfflinePage> {
  late final DemLoader _loader = widget.loader ?? DemLoader();
  List<AreaSummary>? _areas;
  Set<String> _saved = const {};
  String? _error;

  /// Areas done while saving them all; null when not saving.
  int? _done;
  bool _savedAll = false;
  bool _stop = false, _stopped = false;

  /// Bytes still to download; null if unknown.
  int? _size;

  S get s => widget.s;
  bool get _web => widget.web ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    if (!_web) _loadAreas();
  }

  @override
  void dispose() {
    // Leaving the page stops the saving after the file in progress.
    _stop = true;
    super.dispose();
  }

  Future<void> _loadAreas() async {
    try {
      final areas = await _loader.catalog();
      final saved = await _loader.saved(areas);
      if (!mounted) return;
      setState(() {
        _areas = areas;
        _saved = saved;
      });
      // The size needs each area's description: the list shows first.
      final size = await _loader.sizeToSave(areas);
      if (mounted) setState(() => _size = size);
    } on DemError catch (e) {
      if (mounted) setState(() => _error = e.key);
    }
  }

  Future<void> _saveAll() async {
    final areas = _areas;
    if (areas == null) return;
    setState(() {
      _error = null;
      _savedAll = false;
      _stop = false;
      _stopped = false;
      _done = 0;
    });
    try {
      final finished = await _loader.saveAll(
        areas,
        onProgress: (n) => mounted ? setState(() => _done = n) : null,
        stopped: () => _stop,
      );
      _savedAll = finished;
      _stopped = !finished;
    } on DemError catch (e) {
      _error = e.key;
    }
    if (!mounted) return;
    final saved = await _loader.saved(areas);
    final size = await _loader.sizeToSave(areas);
    if (mounted) {
      setState(() {
        _saved = saved;
        _size = size;
        _done = null;
      });
    }
  }

  Widget _list(String title, IconData icon, Color colour, List<String> keys) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colour),
              const SizedBox(width: 8),
              Expanded(child: Text(s[title], style: text.titleMedium)),
            ],
          ),
          const SizedBox(height: 4),
          for (final k in keys) Padding(padding: const EdgeInsets.only(left: 32, top: 4), child: Text('• ${s[k]}')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final areas = _areas;
    return Scaffold(
      appBar: AppBar(title: Text(s['offline_title'])),
      // Android draws the app under its navigation bar: the buttons end above it.
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _list('offline_works', Icons.wifi_off, goodColour(context), [
                  'offline_works_screen',
                  'offline_works_duel',
                  'offline_works_mystery',
                  'offline_works_turning',
                  'offline_works_zones',
                  'offline_works_mode',
                  'offline_works_queue',
                  'offline_works_app',
                ]),
                _list('offline_once', Icons.download_for_offline_outlined, halfColour(context), [
                  'offline_once_areas',
                  'offline_once_tiles',
                  'offline_once_session',
                ]),
                _list('offline_always', Icons.wifi, scheme.error, [
                  'offline_always_teacher',
                  'offline_always_score',
                  'offline_always_photos',
                ]),
                const Divider(),
                Text(s['offline_areas'], style: text.titleMedium),
                const SizedBox(height: 8),
                if (_web)
                  Text(s['offline_areas_web'])
                else ...[
                  Text(s['offline_areas_hint']),
                  const SizedBox(height: 8),
                  if (areas == null && _error == null) const Center(child: CircularProgressIndicator()),
                  if (areas != null)
                    for (final a in areas)
                      ListTile(
                        key: Key('offline_area_${a.id}'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          _saved.contains('${a.id}/${a.version}') ? Icons.offline_pin : Icons.cloud_outlined,
                          color: _saved.contains('${a.id}/${a.version}') ? goodColour(context) : null,
                        ),
                        title: Text(a.name(s.lang)),
                        subtitle: _saved.contains('${a.id}/${a.version}') ? Text(s['offline_area_saved']) : null,
                      ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Live(
                        child: Text(s[_error!], style: TextStyle(color: scheme.error)),
                      ),
                    ),
                  if (_savedAll && _done == null)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s['offline_saved_all'])),
                  if (_stopped && _done == null)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s['offline_stopped'])),
                  if (_size case final size? when size > 0 && _done == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(s.f('offline_size', [(size / 1e6).toStringAsFixed(1)])),
                    ),
                  const SizedBox(height: 8),
                  // Wraps: on a phone the button, the progress and "Stop" don't fit on one line.
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        key: const Key('offline_save_all'),
                        onPressed: areas == null || _done != null ? null : _saveAll,
                        icon: const Icon(Icons.download),
                        label: Text(s['offline_save_all']),
                      ),
                      if (_done != null && areas != null) ...[
                        Text('$_done / ${areas.length}'),
                        TextButton(
                          key: const Key('offline_stop'),
                          onPressed: _stop ? null : () => setState(() => _stop = true),
                          child: Text(s['offline_stop']),
                        ),
                      ],
                      if (areas == null && _error != null)
                        TextButton(
                          onPressed: () {
                            setState(() => _error = null);
                            _loadAreas();
                          },
                          child: Text(s['retry']),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

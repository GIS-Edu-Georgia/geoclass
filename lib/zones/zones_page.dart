import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../turning/turning_parts.dart' show TurningPair;
import 'zones.dart';

/// Where the zones come from (tool/zones/build_zone_maps.py). WRI asks for its name and the report's.
const zoneCredits = <Credit>[
  (text: 'RESOLVE Ecoregions 2017 (CC BY 4.0)', url: 'https://ecoregions.appspot.com/'),
  (text: 'GLWD v2, HydroSHEDS (CC BY 4.0)', url: 'https://www.hydrosheds.org/products/glwd'),
  (text: 'WRI, Reefs at Risk Revisited (CC BY 4.0)', url: 'https://www.wri.org/data/reefs-risk-revisited'),
  (text: 'Natural Earth', url: 'https://www.naturalearthdata.com/about/terms-of-use/'),
];

/// Which zone is it: one natural zone in colour on the map of the world, and four names to choose from. On one
/// screen: nothing is sent or kept.
class ZonesPage extends StatefulWidget {
  final S s;
  final ZoneLevel level;
  final Random? random;
  const ZonesPage({super.key, required this.s, required this.level, this.random});
  @override
  State<ZonesPage> createState() => ZonesPageState();
}

class ZonesPageState extends State<ZonesPage> {
  /// Width by height of the pictures.
  static const _shape = 1600 / 828;

  late final _random = widget.random ?? Random();
  late List<ZoneQuestion> quiz = zoneQuiz(widget.level, _random);
  final _view = TransformationController();
  Size _stage = Size.zero;

  /// The question on the screen; past the last one the result.
  int at = 0;
  Zone? _answer;
  final missed = <Zone>[];

  /// The pictures as files, all before the first question: a browser that loses the internet later still has them.
  Map<String, Uint8List>? _maps;
  bool _failed = false;

  S get s => widget.s;
  bool get _over => at == quiz.length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Its own future for each: rootBundle may answer at once, and Future.wait loses such answers.
  static Future<Uint8List> _file(String name) async =>
      Uint8List.sublistView(await rootBundle.load('assets/zones/$name.webp'));

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final names = ['land_light', 'land_dark', for (final z in zonesOf(widget.level)) z.id];
      final files = await Future.wait([for (final n in names) _file(n)]);
      if (!mounted) return;
      setState(() {
        _maps = {for (final (i, n) in names.indexed) n: files[i]};
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _choose(Zone z) => setState(() {
    _answer = z;
    if (z.id != quiz[at].zone.id) missed.add(quiz[at].zone);
  });

  void _next() => setState(() {
    at++;
    _answer = null;
    _view.value = Matrix4.identity();
  });

  void _newGame() => setState(() {
    quiz = zoneQuiz(widget.level, _random);
    at = 0;
    _answer = null;
    missed.clear();
  });

  /// Closer or farther, around the middle of what is seen.
  void _zoom(double by) {
    final old = _view.value.getMaxScaleOnAxis();
    final now = (old * by).clamp(1.0, 6.0);
    final middle = _view.toScene(_stage.center(Offset.zero));
    double edge(double view, double at) => (view / 2 - at * now).clamp(view * (1 - now), 0.0);
    _view.value = Matrix4.identity()
      ..translateByDouble(edge(_stage.width, middle.dx), edge(_stage.height, middle.dy), 0, 1)
      ..scaleByDouble(now, now, now, 1);
  }

  Widget _map(Map<String, Uint8List> maps) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final zone = _over ? null : quiz[at].zone;
    Widget picture(String name) =>
        Image.memory(maps[name]!, fit: BoxFit.fill, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
    return Center(
      child: AspectRatio(
        aspectRatio: _shape,
        child: LayoutBuilder(
          builder: (context, box) {
            _stage = box.biggest;
            return TouchSurface(
              child: Semantics(
                key: const Key('zones_map'),
                image: true,
                label: zone == null ? s['zones_map_plain'] : s.f('zones_map', [zone.where(s.lang)]),
                child: ClipRect(
                  child: InteractiveViewer(
                    transformationController: _view,
                    minScale: 1,
                    maxScale: 6,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        picture(dark ? 'land_dark' : 'land_light'),
                        // A new picture, not the last one until this is read: that would show the wrong zone.
                        if (zone != null) KeyedSubtree(key: ValueKey(zone.id), child: picture(zone.id)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _choice(Zone z) => OutlinedButton(
    key: Key('zones_answer_${z.id}'),
    onPressed: () => _choose(z),
    // Narrow sides: the longest word of the names must fit half a phone.
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(z.name(s.lang), textAlign: TextAlign.center),
    ),
  );

  Widget _said(bool good, String title, String about) => Live(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(good ? Icons.check_circle : Icons.info_outline, color: good ? goodColour(context) : null),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          ],
        ),
        if (about.isNotEmpty) ...[const SizedBox(height: 4), Text(about)],
      ],
    ),
  );

  List<Widget> _question() {
    final text = Theme.of(context).textTheme;
    final (:zone, :choices) = quiz[at];
    final answer = _answer;
    return [
      Row(
        children: [
          Expanded(child: Text(s.f('zones_question', [at + 1, quiz.length]), style: text.bodySmall)),
          // Here, not on the map: on a phone they would hide New Zealand or Patagonia.
          for (final (icon, key, by) in const [(Icons.zoom_out, 'zoom_out', 1 / 1.6), (Icons.zoom_in, 'zoom_in', 1.6)])
            IconButton(key: Key('zones_$key'), tooltip: s[key], icon: Icon(icon), onPressed: () => _zoom(by)),
        ],
      ),
      if (answer == null) ...[
        Text(s['zones_which'], style: text.titleMedium),
        const SizedBox(height: 8),
        for (var i = 0; i < choices.length; i += 2) ...[
          TurningPair(_choice(choices[i]), _choice(choices[i + 1])),
          const SizedBox(height: 8),
        ],
      ] else ...[
        _said(
          answer.id == zone.id,
          s.f(answer.id == zone.id ? 'rings_yes' : 'rings_no', [zone.name(s.lang)]),
          zone.fact(s.lang),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('zones_next'),
          onPressed: _next,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Text(s[at + 1 == quiz.length ? 'zones_end' : 'next']),
          ),
        ),
      ],
    ];
  }

  List<Widget> _result() => [
    _said(
      missed.isEmpty,
      s.f('zones_right', [quiz.length - missed.length, quiz.length]),
      missed.isEmpty
          ? s['zones_all']
          : [s['zones_again'], for (final z in missed) '• ${z.name(s.lang)}: ${z.fact(s.lang)}'].join('\n'),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      key: const Key('zones_new'),
      onPressed: _newGame,
      icon: const Icon(Icons.refresh),
      label: Text(s['turning_new']),
    ),
  ];

  Widget _game(Map<String, Uint8List> maps) => LayoutBuilder(
    builder: (context, box) {
      final panel = SingleChildScrollView(
        // From the top again for every question and answer.
        key: ValueKey((at, _answer == null)),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...(_over ? _result() : _question()),
            const SizedBox(height: 12),
            const MapCredit(zoneCredits, alignment: WrapAlignment.start),
          ],
        ),
      );
      if (box.maxWidth > box.maxHeight * 1.1) {
        return Row(
          children: [
            Expanded(child: _map(maps)),
            SizedBox(width: min(340 * textGrowth(context), box.maxWidth * 0.45), child: panel),
          ],
        );
      }
      return Column(
        children: [
          SizedBox(height: min(box.maxWidth / _shape, box.maxHeight * 0.5), child: _map(maps)),
          Expanded(child: panel),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final maps = _maps;
    return Scaffold(
      appBar: AppBar(title: Text(s['game_zones'])),
      body: SafeArea(
        top: false,
        child: maps != null
            ? _game(maps)
            : Center(
                child: _failed
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Live(child: Text(s['zones_failed'], textAlign: TextAlign.center)),
                            const SizedBox(height: 12),
                            FilledButton(key: const Key('zones_retry'), onPressed: _load, child: Text(s['retry'])),
                          ],
                        ),
                      )
                    : const CircularProgressIndicator(),
              ),
      ),
    );
  }
}

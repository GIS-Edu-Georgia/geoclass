import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../turning/turning_parts.dart' show TurningPair;
import 'zone_touch.dart';
import 'zones.dart';

/// Where the zones come from (tool/zones/build_zone_maps.py). WRI asks for its name and the report's.
const zoneCredits = <Credit>[
  (text: 'RESOLVE Ecoregions 2017 (CC BY 4.0)', url: 'https://ecoregions.appspot.com/'),
  (text: 'GLWD v2, HydroSHEDS (CC BY 4.0)', url: 'https://www.hydrosheds.org/products/glwd'),
  (text: 'WRI, Reefs at Risk Revisited (CC BY 4.0)', url: 'https://www.wri.org/data/reefs-risk-revisited'),
  (text: 'Natural Earth', url: 'https://www.naturalearthdata.com/about/terms-of-use/'),
];

/// Where the zones of Georgia come from (tool/zones/build_georgia_zones.py); its relief is drawn from the same heights.
const georgiaCredits = <Credit>[
  (text: 'NASA SRTM', url: 'https://www.earthdata.nasa.gov/data/instruments/srtm'),
  (text: 'RESOLVE Ecoregions 2017 (CC BY 4.0)', url: 'https://ecoregions.appspot.com/'),
  osmCredit,
  (
    text: 'Natural Forests of Georgia, Ilia State University, 2023',
    url: 'https://library.iliauni.edu.ge/wp-content/uploads/2026/02/Saqartvelos-Bunebrivi-Tyeebi-_-Book-Eng.pdf',
  ),
];

List<Credit> creditsOf(ZonePlace place, {required bool relief}) => switch (place) {
  ZonePlace.world => [...zoneCredits, if (relief) ...topoCredits],
  ZonePlace.georgia => georgiaCredits,
};

/// The pictures of a level by name, as files; with [touchFile] what lies where.
typedef ZoneMaps = Map<String, Uint8List>;

const touchFile = 'touch.bin';

/// The map with heights: in full colour without a zone, pale under one, so that the zone
/// stands out.
const _relief = 'relief', _reliefPale = 'relief_pale';

/// Gets all pictures of the level before [builder] shows anything: a browser that loses the internet later still has
/// them, and in a contest nobody waits in the middle.
class ZoneMapsLoader extends StatefulWidget {
  final S s;
  final ZoneLevel level;
  final ZonePlace place;

  /// Also [touchFile], for zones to be found by touch.
  final bool touch;

  /// The map with heights instead of the plain one.
  final bool relief;
  final Widget Function(ZoneMaps maps) builder;
  const ZoneMapsLoader({
    super.key,
    required this.s,
    required this.level,
    this.place = ZonePlace.world,
    this.touch = false,
    this.relief = false,
    required this.builder,
  });
  @override
  State<ZoneMapsLoader> createState() => _ZoneMapsLoaderState();
}

class _ZoneMapsLoaderState extends State<ZoneMapsLoader> {
  ZoneMaps? _maps;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Its own future for each: rootBundle may answer at once, and Future.wait loses such answers.
  Future<Uint8List> _file(String name) async {
    final folder = widget.place == ZonePlace.georgia ? 'zones_ge' : 'zones';
    final file = name == touchFile ? name : '${name.replaceFirst('ge_', '')}.webp';
    return Uint8List.sublistView(await rootBundle.load('assets/$folder/$file'));
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final names = [
        if (widget.relief) ...[_relief, _reliefPale] else ...['land_light', 'land_dark'],
        for (final z in zonesOf(widget.level, widget.place)) z.id,
        if (widget.touch) touchFile,
      ];
      final files = await Future.wait([for (final n in names) _file(n)]);
      if (!mounted) return;
      setState(() {
        _maps = {for (final (i, n) in names.indexed) n: files[i]};
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maps = _maps;
    if (maps != null) return widget.builder(maps);
    if (!_failed) return const Center(child: CircularProgressIndicator());
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Live(child: Text(widget.s['zones_failed'], textAlign: TextAlign.center)),
            const SizedBox(height: 12),
            FilledButton(key: const Key('zones_retry'), onPressed: _load, child: Text(widget.s['retry'])),
          ],
        ),
      ),
    );
  }
}

/// The map with one zone in colour, and the words and buttons beside it or, on a phone, under it.
class ZoneBoard extends StatefulWidget {
  final S s;
  final ZoneMaps maps;
  final ZonePlace place;

  /// The zone in question; null at the end.
  final Zone? zone;

  /// The zone is to be found: the map stays plain.
  final bool hidden;

  /// Where the student thinks it is, from 0 to 1 in both directions of the map.
  final Offset? mark;

  /// A touch on the map, with how far a finger may miss, in widths of the map; null when touches say nothing.
  final void Function(Offset at, double near)? onTouch;

  /// Beside the buttons that enlarge the map; without it there are no such buttons.
  final Widget? header;
  final List<Widget> panel;

  /// Another one for each question and answer: the words start from the top again.
  final Object step;
  const ZoneBoard({
    super.key,
    required this.s,
    required this.maps,
    this.place = ZonePlace.world,
    required this.zone,
    this.hidden = false,
    this.mark,
    this.onTouch,
    this.header,
    required this.panel,
    required this.step,
  });
  @override
  State<ZoneBoard> createState() => _ZoneBoardState();
}

class _ZoneBoardState extends State<ZoneBoard> {
  /// Width by height of the pictures.
  static const _shape = 1600 / 828;

  /// How far a finger may miss, in pixels of the screen.
  static const _finger = 7.0;

  final _view = TransformationController();
  Size _stage = Size.zero;

  S get s => widget.s;
  bool get _georgia => widget.place == ZonePlace.georgia;
  bool get _onRelief => widget.maps.containsKey(_relief);

  @override
  void didUpdateWidget(ZoneBoard old) {
    super.didUpdateWidget(old);
    if (old.zone?.id != widget.zone?.id) _view.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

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

  void _touch(TapUpDetails d) => widget.onTouch!(
    // A finger let go just past the edge is still on the map.
    Offset((d.localPosition.dx / _stage.width).clamp(0.0, 1.0), (d.localPosition.dy / _stage.height).clamp(0.0, 1.0)),
    min(ZoneTouch.maxNear, _finger / (_stage.width * _view.value.getMaxScaleOnAxis())),
  );

  /// Stays as large on the screen however much the map is enlarged.
  Widget _marker(Offset at) => AnimatedBuilder(
    animation: _view,
    builder: (context, _) =>
        CustomPaint(key: const Key('zones_mark'), painter: _MarkPainter(at, _view.value.getMaxScaleOnAxis())),
  );

  Widget _map() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final zone = widget.hidden ? null : widget.zone;
    final ground = _onRelief ? (zone == null ? _relief : _reliefPale) : (dark ? 'land_dark' : 'land_light');
    Widget picture(String name) => Image.memory(
      widget.maps[name]!,
      // The pale map has no dark twin.
      color: dark && name == _reliefPale ? const Color(0xFFB4B4B4) : null,
      colorBlendMode: BlendMode.modulate,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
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
                label: widget.onTouch != null
                    ? s[_georgia ? 'zones_map_touch_ge' : 'zones_map_touch']
                    : zone == null
                    ? s[_georgia ? 'zones_map_plain_ge' : 'zones_map_plain']
                    : s.f(_georgia ? 'zones_map_ge' : 'zones_map', [zone.where(s.lang)]),
                child: ClipRect(
                  child: InteractiveViewer(
                    transformationController: _view,
                    minScale: 1,
                    maxScale: 6,
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      onTapUp: widget.onTouch == null ? null : _touch,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          picture(ground),
                          // A new picture, not the last one until this is read: that would show the wrong zone.
                          if (zone != null) KeyedSubtree(key: ValueKey(zone.id), child: picture(zone.id)),
                          if (widget.mark case final mark?) _marker(mark),
                        ],
                      ),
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

  Widget _top(Widget header) => Row(
    children: [
      Expanded(child: header),
      // Here, not on the map: on a phone they would hide New Zealand or Patagonia.
      for (final (icon, key, by) in const [(Icons.zoom_out, 'zoom_out', 1 / 1.6), (Icons.zoom_in, 'zoom_in', 1.6)])
        IconButton(key: Key('zones_$key'), tooltip: s[key], icon: Icon(icon), onPressed: () => _zoom(by)),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final header = widget.header;
      final panel = SingleChildScrollView(
        key: ValueKey(widget.step),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) _top(header),
            ...widget.panel,
            const SizedBox(height: 12),
            if (_onRelief) Text(s['zones_relief_key'], style: Theme.of(context).textTheme.bodySmall),
            if (_georgia) Text(s['zones_scheme'], style: Theme.of(context).textTheme.bodySmall),
            MapCredit(creditsOf(widget.place, relief: _onRelief), alignment: WrapAlignment.start),
          ],
        ),
      );
      if (box.maxWidth > box.maxHeight * 1.1) {
        return Row(
          children: [
            Expanded(child: _map()),
            SizedBox(width: min(340 * textGrowth(context), box.maxWidth * 0.45), child: panel),
          ],
        );
      }
      return Column(
        children: [
          SizedBox(height: min(box.maxWidth / _shape, box.maxHeight * 0.5), child: _map()),
          Expanded(child: panel),
        ],
      );
    },
  );
}

/// A ring with a point in it, dark and light, so that it is seen on every zone and on the sea.
class _MarkPainter extends CustomPainter {
  final Offset at;
  final double zoom;
  const _MarkPainter(this.at, this.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(at.dx * size.width, at.dy * size.height);
    Paint ring(Color colour, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..color = colour
      ..strokeWidth = width / zoom;
    canvas
      ..drawCircle(centre, 10 / zoom, ring(Colors.white, 6))
      ..drawCircle(centre, 10 / zoom, ring(const Color(0xFFB00020), 3))
      ..drawCircle(centre, 3.5 / zoom, Paint()..color = Colors.white)
      ..drawCircle(centre, 2.5 / zoom, Paint()..color = const Color(0xFFB00020));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.at != at || old.zoom != zoom;
}

/// The question and the names to choose from, two in a row, so that a phone shows all four at once.
class ZoneChoices extends StatelessWidget {
  final S s;
  final List<Zone> choices;
  final ValueChanged<Zone> onChoose;
  const ZoneChoices({super.key, required this.s, required this.choices, required this.onChoose});

  Widget _choice(Zone z) => OutlinedButton(
    key: Key('zones_answer_${z.id}'),
    onPressed: () => onChoose(z),
    // Narrow sides: the longest word of the names must fit half a phone.
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(z.name(s.lang), textAlign: TextAlign.center),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(s['zones_which'], style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (var i = 0; i < choices.length; i += 2) ...[
        TurningPair(_choice(choices[i]), _choice(choices[i + 1])),
        const SizedBox(height: 8),
      ],
    ],
  );
}

/// The name of the zone to find, and the button that hands in the touched place.
class ZoneFind extends StatelessWidget {
  final S s;
  final Zone zone;

  /// The map has been touched.
  final bool touched;
  final VoidCallback onCheck;
  const ZoneFind({super.key, required this.s, required this.zone, required this.touched, required this.onCheck});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(s.f('zones_find', [zone.name(s.lang)]), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(s[touched ? 'zones_find_again' : 'zones_find_touch']),
      const SizedBox(height: 12),
      FilledButton(
        key: const Key('zones_check'),
        onPressed: touched ? onCheck : null,
        child: Padding(padding: const EdgeInsets.all(10), child: Text(s['turning_check'])),
      ),
    ],
  );
}

/// What is said after an answer or at the end.
class ZoneSaid extends StatelessWidget {
  final bool good;
  final String title, about;
  const ZoneSaid({super.key, required this.good, required this.title, required this.about});

  /// After [answer] to the question about [zone].
  ZoneSaid.answer(S s, Zone zone, String answer, {super.key})
    : good = answer == zone.id,
      title = s.f(answer == zone.id ? 'rings_yes' : 'rings_no', [zone.name(s.lang)]),
      about = zone.fact(s.lang);

  /// After a touch for [zone]; [others] is what the finger was on instead, if anything.
  ZoneSaid.found(S s, Zone zone, {super.key, required bool found, List<Zone> others = const []})
    : good = found,
      title = s.f(found ? 'rings_yes' : 'zones_find_no', [zone.name(s.lang)]),
      about = [
        if (!found && others.isNotEmpty) s.f('zones_find_other', [others.map((z) => z.name(s.lang)).join(', ')]),
        zone.fact(s.lang),
      ].join('\n');

  @override
  Widget build(BuildContext context) => Live(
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
        const SizedBox(height: 4),
        Text(about),
      ],
    ),
  );
}

/// The large button to the next question.
class ZoneNext extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const ZoneNext({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('zones_next'),
    onPressed: onPressed,
    child: Padding(padding: const EdgeInsets.all(10), child: Text(label)),
  );
}

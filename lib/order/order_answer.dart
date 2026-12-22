import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../duel/duel.dart';
import '../duel/duel_page.dart' show duelCredits;
import '../l10n.dart';
import '../map_credit.dart';
import '../puzzle.dart' show canvasFont;
import 'order.dart';

const _sea = Color(0xFF3C99A6);
const _land = Color(0xFFD5D8DA);
const _around = Color(0xFFBCC3C6);
const _line = Color(0xFF6E777C);
const _asked = Color(0xFFFFF3C4);
const orderRight = Color(0xFF2E7D32);
const orderWrong = Color(0xFFE65100);
const _neutral = Color(0xFF283593);

/// The right answer of one question, as a list and a map side by side (the map above the list on a narrow screen).
/// With [marks], each place also shows where the class (or one student, [who]) put it: green where that is right,
/// orange where it isn't.
class OrderAnswerView extends StatefulWidget {
  final S s;
  final String lang;
  final String map;
  final String direction;
  final List<OrderPlace> items;

  /// Place id → 1-based position the class or the student gave it.
  final Map<String, int>? marks;

  /// Whose positions [marks] are: null for the class.
  final String? who;

  /// The map to draw on; the default reads the app's own maps. Tests give their own.
  final Future<DuelMap> Function()? loadMap;
  const OrderAnswerView({
    super.key,
    required this.s,
    required this.lang,
    required this.map,
    required this.direction,
    required this.items,
    this.marks,
    this.who,
    this.loadMap,
  });

  @override
  State<OrderAnswerView> createState() => _OrderAnswerViewState();
}

/// Positions, 1-based, of the ids of [order].
Map<String, int> positionsOf(List<String> order) => {for (final (i, id) in order.indexed) id: i + 1};

class _OrderAnswerViewState extends State<OrderAnswerView> {
  DuelMap? _map;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OrderAnswerView old) {
    super.didUpdateWidget(old);
    if (old.map != widget.map) _load();
  }

  Future<void> _load() async {
    final map = await (widget.loadMap ?? () => DuelMap.load(widget.map, small: true))();
    if (mounted) setState(() => _map = map);
  }

  String _markText(int pos) => widget.who == null ? s.f('order_class_pos', [pos]) : '${widget.who}: $pos';

  Widget _list(List<String> right) {
    final byId = {for (final p in widget.items) p.id: p};
    final marks = widget.marks;
    return Column(
      key: const Key('order_answer_list'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, id) in right.indexed)
          ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: _neutral,
              child: Text(
                '${i + 1}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            title: Text(byId[id]!.name(widget.lang), style: const TextStyle(fontSize: 18)),
            subtitle: marks?[id] == null ? null : Text(_markText(marks![id]!)),
            trailing: marks?[id] == null
                ? null
                : Icon(
                    marks![id] == i + 1 ? Icons.check_circle : Icons.cancel,
                    key: Key(marks[id] == i + 1 ? 'order_mark_right' : 'order_mark_wrong'),
                    color: marks[id] == i + 1 ? orderRight : orderWrong,
                  ),
          ),
      ],
    );
  }

  Widget _mapView(List<String> right) {
    final map = _map;
    if (map == null) {
      return const ColoredBox(
        color: _sea,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            child: CustomPaint(
              key: const Key('order_answer_map'),
              painter: _AnswerPainter(
                map,
                widget.items,
                right,
                widget.marks,
                widget.direction,
                s,
                _markText,
                min(1.5, textGrowth(context)),
              ),
            ),
          ),
        ),
        Positioned(right: 4, bottom: 2, child: MapCredit(duelCredits(map.georgia), color: Colors.black87)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final right = OrderQuestion(widget.items).rightOrder(widget.direction);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 720;
        final note = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(s['order_where_note'], style: Theme.of(context).textTheme.bodySmall),
        );
        if (wide) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 440,
                child: Row(
                  key: const Key('order_answer_wide'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: _mapView(right)),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: SingleChildScrollView(child: _list(right))),
                  ],
                ),
              ),
              note,
            ],
          );
        }
        return Column(
          key: const Key('order_answer_narrow'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 300, child: _mapView(right)),
            note,
            _list(right),
          ],
        );
      },
    );
  }
}

/// The numbered circle above the place at [at], its white rim included.
Rect badgeRect(Offset at) => Rect.fromCircle(center: at.translate(0, -18), radius: 14);

/// Where the names go on the answer map: under the place if that is free, else beside or above it, off the numbers
/// and off each other. Where nothing is free, the spot that covers least.
List<Rect> placeLabels(List<Offset> points, List<Size> sizes, Size area) {
  double shared(Rect a, Rect b) => a.overlaps(b) ? a.intersect(b).width * a.intersect(b).height : 0;
  final taken = [
    for (final p in points) ...[badgeRect(p), Rect.fromCircle(center: p, radius: 4)],
  ];
  final placed = <Rect>[];
  for (final (i, p) in points.indexed) {
    final size = sizes[i];
    final side = size.width / 2 + 16;
    Rect? best;
    var least = double.infinity;
    for (final by in [
      Offset(0, max(14, 6 + size.height / 2)),
      Offset(side, 0),
      Offset(-side, 0),
      Offset(side, -18),
      Offset(-side, -18),
      Offset(0, -34 - size.height / 2),
      Offset(0, max(30, 22 + size.height / 2)),
    ]) {
      var spot = Rect.fromCenter(center: p + by, width: size.width, height: size.height);
      // Pushed back in where it would run off the map.
      spot = spot.translate(
        max(0, -spot.left) - max(0, spot.right - area.width),
        max(0, -spot.top) - max(0, spot.bottom - area.height),
      );
      final covers = [...taken, ...placed].fold(0.0, (sum, r) => sum + shared(spot, r));
      if (covers < least) {
        least = covers;
        best = spot;
      }
      if (covers == 0) break;
    }
    placed.add(best!);
  }
  return placed;
}

class _AnswerPainter extends CustomPainter {
  final DuelMap map;
  final List<OrderPlace> items;
  final List<String> right;
  final Map<String, int>? marks;
  final String direction;
  final S s;
  final String Function(int) markText;

  /// How much larger than normal the names are.
  final double growth;
  _AnswerPainter(this.map, this.items, this.right, this.marks, this.direction, this.s, this.markText, this.growth);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _sea);
    final ids = items.map((p) => p.id).toSet();
    final shapes = {for (final sh in map.shapes) sh.id: sh};
    final points = [for (final p in items) duelProject(p.point.dx, p.point.dy)];
    // The view: the places asked and some room around them.
    var box = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    for (final id in ids) {
      final sh = shapes[id];
      if (sh != null) box = box.expandToInclude(sh.focus);
    }
    final margin = map.georgia ? max(0.15, box.longestSide * 0.12) : max(4.0, box.longestSide * 0.12);
    box = box.inflate(margin);
    final scale = min(size.width / box.width, size.height / box.height);
    final window = Rect.fromCenter(center: box.center, width: size.width / scale, height: size.height / scale);
    Offset toScreen(Offset p) => Offset((p.dx - window.left) * scale, (p.dy - window.top) * scale);

    canvas.save();
    canvas.scale(scale);
    canvas.translate(-window.left, -window.top);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = _line
      ..strokeWidth = 1 / scale;
    fill.color = map.georgia ? _around : _land;
    for (final sh in map.land) {
      if (sh.bounds.overlaps(window)) canvas.drawPath(sh.pathFor(scale), fill);
    }
    for (final sh in map.shapes) {
      if (!sh.bounds.overlaps(window)) continue;
      fill.color = ids.contains(sh.id) ? _asked : _land;
      canvas.drawPath(sh.pathFor(scale), fill);
      canvas.drawPath(sh.pathFor(scale), line);
    }
    canvas.restore();

    final guide = Paint()
      ..color = const Color(0xCC1A237E)
      ..strokeWidth = 1.5;
    if (!map.georgia) {
      // The equator and the Greenwich meridian, where they are in view.
      final y = toScreen(duelProject(0, 0)).dy;
      if (y >= 0 && y <= size.height) canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
      final x = toScreen(duelProject(0, 0)).dx;
      if (x >= 0 && x <= size.width) canvas.drawLine(Offset(x, 0), Offset(x, size.height), guide);
    } else {
      // A line of latitude or longitude through each place, the one the order goes by.
      final thin = Paint()
        ..color = const Color(0x881A237E)
        ..strokeWidth = 1;
      final ns = direction == 'ns' || direction == 'sn';
      for (final p in points) {
        final q = toScreen(p);
        if (ns) {
          canvas.drawLine(Offset(0, q.dy), Offset(size.width, q.dy), thin);
        } else {
          canvas.drawLine(Offset(q.dx, 0), Offset(q.dx, size.height), thin);
        }
      }
    }

    final at = [for (final p in points) toScreen(p)];
    final labels = [
      for (final p in items)
        switch ((marks?[p.id], right.indexOf(p.id) + 1)) {
          (final int mark, final pos) when mark != pos => '${p.name(s.lang)} · ${markText(mark)}',
          _ => p.name(s.lang),
        },
    ];
    final names = [for (final l in labels) _painter(l, 12 * growth, color: Colors.black)];
    final spots = placeLabels(at, [for (final n in names) n.size], size);
    for (final (i, p) in items.indexed) {
      final pos = right.indexOf(p.id) + 1;
      final mark = marks?[p.id];
      final colour = mark == null ? _neutral : (mark == pos ? orderRight : orderWrong);
      canvas.drawCircle(at[i], 4, Paint()..color = Colors.black);
      final badge = at[i].translate(0, -18);
      canvas.drawCircle(badge, 13, Paint()..color = colour);
      canvas.drawCircle(
        badge,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      final number = _painter('$pos', 15, color: Colors.white, weight: FontWeight.bold);
      number.paint(canvas, badge - number.size.center(Offset.zero));
    }
    for (final (i, name) in names.indexed) {
      final halo = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white;
      _painter(labels[i], 12 * growth, foreground: halo).paint(canvas, spots[i].topLeft);
      name.paint(canvas, spots[i].topLeft);
    }
  }

  TextPainter _painter(
    String text,
    double size, {
    Color? color,
    Paint? foreground,
    FontWeight weight = FontWeight.w600,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: canvasFont,
        fontSize: size,
        fontWeight: weight,
        color: color,
        foreground: foreground,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(_AnswerPainter old) =>
      old.map != map || old.items != items || old.marks != marks || old.growth != growth || old.direction != direction;
}

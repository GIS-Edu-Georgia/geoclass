import 'dart:math';

import 'package:flutter/material.dart';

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
              painter: _AnswerPainter(map, widget.items, right, widget.marks, widget.direction, s, _markText),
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

class _AnswerPainter extends CustomPainter {
  final DuelMap map;
  final List<OrderPlace> items;
  final List<String> right;
  final Map<String, int>? marks;
  final String direction;
  final S s;
  final String Function(int) markText;
  _AnswerPainter(this.map, this.items, this.right, this.marks, this.direction, this.s, this.markText);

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

    for (final (i, p) in items.indexed) {
      final at = toScreen(points[i]);
      final pos = right.indexOf(p.id) + 1;
      final mark = marks?[p.id];
      final colour = mark == null ? _neutral : (mark == pos ? orderRight : orderWrong);
      canvas.drawCircle(at, 4, Paint()..color = Colors.black);
      final badge = at.translate(0, -18);
      canvas.drawCircle(badge, 13, Paint()..color = colour);
      canvas.drawCircle(
        badge,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      _text(canvas, '$pos', badge, 15, Colors.white, bold: true);
      final label = mark == null || mark == pos ? p.name(s.lang) : '${p.name(s.lang)} · ${markText(mark)}';
      _text(canvas, label, at.translate(0, 14), 12, Colors.black, halo: true);
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset centre,
    double size,
    Color colour, {
    bool bold = false,
    bool halo = false,
  }) {
    TextPainter painter(Paint? fg) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: canvasFont,
          fontSize: size,
          fontWeight: bold ? FontWeight.bold : FontWeight.w600,
          color: fg == null ? colour : null,
          foreground: fg,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (halo) {
      final h = painter(
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white,
      );
      h.paint(canvas, centre - Offset(h.width / 2, h.height / 2));
    }
    final t = painter(null);
    t.paint(canvas, centre - Offset(t.width / 2, t.height / 2));
  }

  @override
  bool shouldRepaint(_AnswerPainter old) =>
      old.map != map || old.items != items || old.marks != marks || old.direction != direction;
}

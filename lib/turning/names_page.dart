import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../puzzle.dart' show canvasFont;
import 'contest.dart';
import 'names_layout.dart';
import 'turning.dart';
import 'turning_parts.dart';

/// How much room a place has at least on average, as the side of a square in pixels at normal text size: with less, the
/// names are easy to read. A map with less is started enlarged only if it has not even [_least].
const _room = 146.0;

/// With this much the names are small, but they don't lie on each other. Then the whole map is seen at the start, so
/// that no mixed name is missed beyond the edge of a phone's screen.
const _least = 64.0;

/// Name carousel: three names round a point change places until each is on its own.
class NamesPage extends StatefulWidget {
  final S s;
  final NamesMap map;
  final TurningLevel level;
  final Random? random;

  /// For a round of a contest: its mixed names, and what the contest puts around them.
  final NamesGame? game;
  final ContestFrame? contest;
  const NamesPage({
    super.key,
    required this.s,
    required this.map,
    required this.level,
    this.random,
    this.game,
    this.contest,
  });
  @override
  State<NamesPage> createState() => NamesPageState();
}

class NamesPageState extends State<NamesPage> with SingleTickerProviderStateMixin {
  late final _random = widget.random ?? Random();
  late NamesGame game = widget.game ?? _mixed();
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 350), value: 1);
  final _view = TransformationController();
  final _stage = GlobalKey();
  final _clock = Stopwatch()..start();
  Size? _size;

  /// Where the names stand now, and what they cover, by place.
  final _placed = _Placed();
  List<Rect> get covered => _placed.boxes;

  /// The whole stage before it is zoomed, in the map's units.
  Rect get stage =>
      Rect.fromCenter(center: map.size.center(Offset.zero), width: _size!.width / _fit, height: _size!.height / _fit);

  /// The picked point.
  int? point;

  /// Where each name comes from, while it moves.
  List<int> _from = const [];
  bool _checked = false;

  S get s => widget.s;
  NamesMap get map => widget.map;
  String _name(int i) => s.lang == 'ka' ? map.names[i].ka : map.names[i].en;

  NamesGame _mixed() =>
      NamesGame.mixed(map.places.length, [for (final p in map.points) p.places], widget.level.turns, _random);

  @override
  void dispose() {
    _move.dispose();
    _view.dispose();
    super.dispose();
  }

  /// Does [change] and lets the names glide to their new places.
  void _change(void Function() change) {
    final before = [...game.at];
    setState(() {
      change();
      _checked = false;
      _from = [for (final name in game.at) before.indexOf(name)];
      if (game.solved) _clock.stop();
    });
    widget.contest?.onChanged();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  void _restart() => _change(() {
    game.restart();
    _clock
      ..reset()
      ..start();
  });

  void _newGame() => setState(() {
    game = _mixed();
    point = null;
    _checked = false;
    _move.value = 1;
    _clock
      ..reset()
      ..start();
  });

  void _pick(int i, {bool show = false}) {
    setState(() => point = i);
    if (show) _show(i);
  }

  // The map in the stage: as large as fits at zoom 1; the viewer zooms from there.
  double get _fit => min((_size!.width - 24) / map.size.width, (_size!.height - 24) / map.size.height);
  Offset _scene(Offset p) => _size!.center(Offset.zero) + (p - map.size.center(Offset.zero)) * _fit;

  Matrix4 _centred(Offset scene, double zoom) {
    double edge(double view, double at) => (view / 2 - at * zoom).clamp(view * (1 - zoom), 0.0);
    return Matrix4.identity()
      ..translateByDouble(edge(_size!.width, scene.dx), edge(_size!.height, scene.dy), 0, 1)
      ..scaleByDouble(zoom, zoom, zoom, 1);
  }

  double get _maxZoom => max(4, _roomyZoom * 2.5);
  double get _firstZoom => _mapRoom >= _least ? 1 : _roomyZoom;
  double get _roomyZoom => max(1, _room / _mapRoom);

  /// The room of a place on the whole map, for the size of the text.
  double get _mapRoom => sqrt(map.size.width * map.size.height / map.places.length) * _fit / textGrowth(context);

  void _zoom(double by) {
    final middle = _view.toScene(_size!.center(Offset.zero));
    _view.value = _centred(middle, (_view.value.getMaxScaleOnAxis() * by).clamp(1, _maxZoom));
  }

  /// Brings a point picked by the buttons onto the screen, with the names around it.
  void _show(int i) {
    final at = _scene(map.points[i].at);
    final seen = MatrixUtils.transformPoint(_view.value, at);
    if (!(Offset.zero & _size!).deflate(min(80, _size!.shortestSide / 3)).contains(seen)) {
      _view.value = _centred(at, _view.value.getMaxScaleOnAxis());
    }
  }

  /// Where a place of the map is on the screen now.
  Offset onScreen(Offset p) => (_stage.currentContext!.findRenderObject()! as RenderBox).localToGlobal(
    MatrixUtils.transformPoint(_view.value, _scene(p)),
  );

  void _touch(TapUpDetails d) {
    if (game.solved || (widget.contest?.over ?? false)) return;
    double far(int i) => (_scene(map.points[i].at) - d.localPosition).distance;
    _pick(List.generate(map.points.length, (i) => i).reduce((a, b) => far(a) <= far(b) ? a : b));
  }

  Widget _map() => LayoutBuilder(
    builder: (context, box) {
      if (_size != box.biggest) {
        final first = _size == null;
        _size = box.biggest;
        void start() => _view.value = _centred(_size!.center(Offset.zero), _firstZoom);
        if (first) {
          start();
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) start();
          });
        }
      }
      return Stack(
        key: _stage,
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _view,
              maxScale: _maxZoom,
              child: TouchSurface(
                child: Semantics(
                  label: s['turning_map'],
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: _touch,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _NamesPainter(
                        map: map,
                        names: [for (final n in game.at) _name(n)],
                        from: _from,
                        right: widget.level == TurningLevel.easy || _checked || game.solved
                            ? {
                                for (final (i, n) in game.at.indexed)
                                  if (i == n) i,
                              }
                            : const {},
                        point: game.solved ? null : point,
                        points: !game.solved,
                        fit: _fit,
                        stage: stage,
                        placed: _placed,
                        view: _view,
                        move: _move,
                        text: MediaQuery.textScalerOf(context),
                        line: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Column(
              children: [
                for (final (icon, key, by) in const [(Icons.add, 'zoom_in', 1.4), (Icons.remove, 'zoom_out', 1 / 1.4)])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: IconButton.filledTonal(
                      key: Key('turning_$key'),
                      tooltip: s[key],
                      icon: Icon(icon),
                      onPressed: () => _zoom(by),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );

  /// The three names in the order they follow each other. The arrows are icons: the font has none.
  Widget _turning(List<int> places) {
    final three = [for (final i in places) _name(game.at[i])];
    return Text.rich(
      key: const Key('turning_now'),
      TextSpan(
        children: [
          TextSpan(text: s.f('turning_now', [''])),
          for (final (i, name) in three.indexed) ...[
            if (i > 0)
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.arrow_forward, size: 16),
                ),
              ),
            TextSpan(
              text: name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
      semanticsLabel: s.f('turning_now', [three.join(', ')]),
      textAlign: TextAlign.center,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = point;
    final count = map.points.length;
    final contest = widget.contest;
    return TurningFrame(
      title: s['game_turning'],
      contest: contest,
      stage: _map(),
      panel: contest != null && contest.over && !game.solved
          ? [contest.result]
          : game.solved
          ? [
              TurningWon(
                s: s,
                title: s['turning_won'],
                moves: game.moves,
                time: contest == null ? _clock.elapsed : null,
              ),
              const SizedBox(height: 12),
              if (contest != null)
                contest.result
              else
                FilledButton.icon(
                  key: const Key('turning_new'),
                  onPressed: _newGame,
                  icon: const Icon(Icons.refresh),
                  label: Text(s['turning_new']),
                ),
            ]
          : [
              Row(
                children: [
                  IconButton(
                    key: const Key('turning_prev'),
                    tooltip: s['turning_point_prev'],
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _pick(p == null ? count - 1 : (p + count - 1) % count, show: true),
                  ),
                  Expanded(
                    child: Live(
                      child: p == null
                          ? Text(s['turning_pick'], textAlign: TextAlign.center)
                          : _turning(map.points[p].places),
                    ),
                  ),
                  IconButton(
                    key: const Key('turning_next'),
                    tooltip: s['turning_point_next'],
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _pick(p == null ? 0 : (p + 1) % count, show: true),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TurnButtons(
                s: s,
                onTurn: p == null || (contest != null && game.moves >= maxContestMoves)
                    ? null
                    : (clockwise) => _change(() => game.turn(p, clockwise: clockwise)),
              ),
              const SizedBox(height: 8),
              TurningTools(
                s: s,
                moves: game.moves,
                onUndo: () => _change(() => point = game.undo()),
                onRestart: _restart,
                onCheck: widget.level == TurningLevel.medium ? () => setState(() => _checked = true) : null,
              ),
              if (widget.level == TurningLevel.easy || _checked)
                Live(child: Text(s.f('turning_right_names', [game.right, game.count]))),
              if (contest != null && game.moves >= maxContestMoves) Live(child: Text(s['turning_limit'])),
            ],
    );
  }
}

/// The names' spots, kept from one frame to the next.
class _Placed {
  Object? key;
  var at = <Offset>[];
  var boxes = <Rect>[];
}

class _NamesPainter extends CustomPainter {
  final NamesMap map;
  final List<String> names; // what is written on each place
  final List<int> from; // where that name comes from
  final Set<int> right;
  final int? point;
  final bool points;
  final double fit;
  final Rect stage;
  final _Placed placed;
  final TransformationController view;
  final Animation<double> move;
  final TextScaler text;
  final Color line;
  _NamesPainter({
    required this.map,
    required this.names,
    required this.from,
    required this.right,
    required this.point,
    required this.points,
    required this.fit,
    required this.stage,
    required this.placed,
    required this.view,
    required this.move,
    required this.text,
    required this.line,
  }) : super(repaint: Listenable.merge([view, move]));

  static const _ink = Color(0xFF1B1F23);
  static const _green = Color(0xFF1B5E20);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2 - map.size.width * fit / 2, size.height / 2 - map.size.height * fit / 2);
    canvas.scale(fit);
    // One pixel of the screen, in the map's units: lines, points and names keep their size when the map is zoomed.
    final px = 1 / (fit * view.value.getMaxScaleOnAxis());
    final picked = point == null ? null : map.points[point!].places;
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = c
      ..strokeWidth = w * px;

    for (final p in map.places) {
      final dim = picked != null && !picked.contains(p.index);
      canvas.drawPath(p.path, Paint()..color = dim ? Color.lerp(p.color, Colors.white, 0.65)! : p.color);
      canvas.drawPath(p.path, stroke(const Color(0xFF5F6B76), 1));
    }
    if (picked != null) {
      for (final i in picked) {
        canvas.drawPath(map.places[i].path, stroke(_ink, 3));
      }
    }
    // The names grow with the map up to a size that is read from the back of a class.
    final room = sqrt(map.size.width * map.size.height / map.places.length) / px;
    // On a small map the points are smaller, or they would hide the names and each other.
    final dot = (room / 12).clamp(7.5, 11.0);
    if (points) {
      for (final (i, p) in map.points.indexed) {
        final on = i == point;
        final r = (on ? dot + 3 : dot) * px;
        canvas.drawCircle(p.at, r, Paint()..color = on ? line : Colors.white);
        canvas.drawCircle(p.at, r, stroke(on ? Colors.white : _ink, 2));
        final arc = Rect.fromCircle(center: p.at, radius: r * 0.5);
        final ink = on ? (line.computeLuminance() > 0.4 ? _ink : Colors.white) : _ink;
        canvas.drawArc(arc, -0.6, 4.6, false, stroke(ink, 2)..strokeCap = StrokeCap.round);
        canvas.drawCircle(p.at + Offset(cos(-0.6), sin(-0.6)) * r * 0.5, r * 0.24, Paint()..color = ink);
      }
    }
    final growth = text.scale(14) / 14;
    final font = (room / 12).clamp(11 * max(1, growth), 26 * max(1, growth)).toDouble();
    final t = Curves.easeInOut.transform(move.value);
    final em = font * px;
    final labels = [
      for (final p in map.places)
        // On a small map long names take two lines.
        _label(names[p.index], em, right.contains(p.index) ? _green : _ink, (room / font).clamp(8.0, 11.0)),
    ];
    _place(labels, em, px, (dot + 3) * px);
    // The lines first: a name is read over them. While the names move there are none.
    if (t == 1) {
      for (final p in map.places) {
        final to = nameLine(placed.boxes[p.index], p.labelAt, em);
        if (to == null) continue;
        for (final (color, width) in const [(Color(0xEEFFFFFF), 4.0), (_ink, 1.5)]) {
          canvas.drawLine(to.$1, to.$2, stroke(color, width)..strokeCap = StrokeCap.round);
          canvas.drawCircle(to.$2, (width / 2 + 1.5) * px, Paint()..color = color);
        }
      }
    }
    for (final (i, label) in labels.indexed) {
      final to = placed.at[i];
      final at = from.isEmpty ? to : Offset.lerp(placed.at[from[i]], to, t)!;
      final corner = at - label.size.center(Offset.zero);
      label.paint(canvas, corner);
      // Drawn, not written: the font has no check mark.
      if (right.contains(i)) {
        _tick(canvas, corner + Offset(label.computeLineMetrics().first.left - em * 0.55, em * 0.6), em);
      }
      label.dispose();
    }
  }

  /// The room of a check mark before a name, in letter sizes.
  static const _tickRoom = 0.95;

  /// Finds the names' spots, unless they are the same as at the last frame.
  void _place(List<TextPainter> labels, double em, double px, double reach) {
    final key = (map, names.join('|'), (right.toList()..sort()).join(','), points, em, px, stage);
    if (placed.key == key) return;
    final sizes = [for (final l in labels) l.size];
    final ticks = [for (var i = 0; i < labels.length; i++) right.contains(i) ? em * _tickRoom : 0.0];
    final whole = view.value.getMaxScaleOnAxis() < 1.05;
    placed
      ..key = key
      ..at = layNames(
        middles: [for (final p in map.places) p.labelAt],
        sizes: sizes,
        ticks: ticks,
        // Small places first: a large one has more room to give way.
        order: [
          for (final p in [...map.places]..sort((a, b) => a.bounds.shortestSide.compareTo(b.bounds.shortestSide)))
            p.index,
        ],
        points: [
          if (points)
            for (final p in map.points) p.at,
        ],
        reach: reach,
        em: em,
        stage: stage.deflate(3 * px),
        // The zoom buttons.
        blocked: [if (whole) Rect.fromLTRB(stage.right - 60 * px, stage.top, stage.right, stage.top + 116 * px)],
      )
      ..boxes = [for (var i = 0; i < labels.length; i++) nameBox(placed.at[i], sizes[i], ticks[i])];
  }

  void _tick(Canvas canvas, Offset at, double size) {
    final path = Path()
      ..moveTo(at.dx - size * 0.32, at.dy)
      ..lineTo(at.dx - size * 0.08, at.dy + size * 0.26)
      ..lineTo(at.dx + size * 0.34, at.dy - size * 0.3);
    for (final (color, width) in const [(Colors.white, 0.42), (_green, 0.2)]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color
          ..strokeWidth = size * width,
      );
    }
  }

  TextPainter _label(String text, double size, Color color, double width) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: canvasFont,
          fontSize: size,
          height: 1.15,
          fontWeight: FontWeight.w700,
          color: color,
          shadows: [
            for (var a = 0; a < 8; a++)
              Shadow(
                color: const Color(0xEEFFFFFF),
                offset: Offset(cos(a * pi / 4), sin(a * pi / 4)) * size * 0.12,
                blurRadius: size * 0.08,
              ),
          ],
        ),
      ),
      textAlign: TextAlign.center,
      textWidthBasis: TextWidthBasis.longestLine,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size * width);
  }

  @override
  bool shouldRepaint(_NamesPainter old) => true;
}

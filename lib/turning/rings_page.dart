import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'contest.dart';
import 'turning.dart';
import 'turning_parts.dart';
import 'turning_setup_page.dart' show srtmCredit;

/// Round map: a round map cut into rings that turn until its roads and rivers join up.
class RingsPage extends StatefulWidget {
  final S s;
  final TurningLevel level;
  final List<RingPlace> places;
  final Random? random;

  /// For a round of a contest: its place, the four to guess from and the turned rings; and what the contest puts
  /// around them.
  final RingsRound? round;
  final ContestFrame? contest;
  const RingsPage({
    super.key,
    required this.s,
    required this.level,
    required this.places,
    this.random,
    this.round,
    this.contest,
  });
  @override
  State<RingsPage> createState() => RingsPageState();
}

class RingsPageState extends State<RingsPage> with SingleTickerProviderStateMixin {
  late final _random = widget.random ?? Random();
  late RingPlace place = widget.round?.place ?? widget.places[_random.nextInt(widget.places.length)];
  late List<RingPlace> choices = widget.round?.choices ?? _choices();
  late RingsGame game = widget.round?.game ?? RingsGame.mixed(widget.level, _random);
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1);
  final _clock = Stopwatch()..start();
  ui.Image? _image;
  final _missing = <String>{};
  Timer? _again;

  /// The ring the buttons and the arrow keys turn; 0 is the inner one.
  int ring = 0;
  bool _checked = false;
  RingPlace? _answer;

  /// Where each ring was drawn before the last change, in steps, and how far a finger has turned the picked one.
  late List<double> _before = _steps;
  double _drag = 0;
  double? _angle;

  S get s => widget.s;
  bool get _over => widget.contest?.over ?? false;
  bool get _full => widget.contest != null && (_over || game.moves >= maxContestMoves);
  List<double> get _steps => [for (final x in game.at) x.toDouble()];
  String _name(RingPlace p) => s.lang == 'ka' ? p.ka : p.en;

  /// The part of the radius the still middle takes.
  double get _core => widget.level.rings == 3 ? 0.34 : 0.28;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _again?.cancel();
    _move.dispose();
    _image?.dispose();
    super.dispose();
  }

  List<RingPlace> _choices() {
    final others = [...widget.places.where((p) => p.id != place.id)]..shuffle(_random);
    return [place, ...others.take(3)]..shuffle(_random);
  }

  Future<void> _load() async {
    final id = place.id;
    final ByteData data;
    try {
      data = await rootBundle.load('assets/rings/$id.webp');
    } catch (_) {
      if (widget.round != null) {
        // Everyone has the same map: no other one will do.
        if (mounted) _again = Timer(const Duration(seconds: 3), _load);
        return;
      }
      // A browser without internet has only the maps it has shown before: try another one.
      _missing.add(id);
      final left = [...widget.places.where((p) => !_missing.contains(p.id))];
      if (!mounted || id != place.id) return;
      if (left.isEmpty) {
        _missing.clear();
        return;
      }
      setState(() {
        place = left[_random.nextInt(left.length)];
        choices = _choices();
      });
      return _load();
    }
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!mounted || id != place.id) {
      image.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
    });
  }

  /// The rings as they are drawn now, in steps.
  List<double> get _shown {
    final t = Curves.easeOut.transform(_move.value);
    final moved = _drag == 0 ? const <int>[] : game.movedBy(ring);
    return [for (final (i, to) in _steps.indexed) ui.lerpDouble(_before[i], to, t)! + (moved.contains(i) ? _drag : 0)];
  }

  void _change(void Function() change) {
    final before = _shown;
    setState(() {
      _before = before;
      _drag = 0;
      _checked = false;
      change();
      if (game.solved) _clock.stop();
    });
    widget.contest?.onChanged();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  void _turn(bool clockwise) {
    if (!game.solved && !_full) _change(() => game.turn(ring, clockwise ? 1 : -1));
  }

  void _pick(int by) {
    if (!game.solved) setState(() => ring = (ring + by).clamp(0, game.at.length - 1));
  }

  void _restart() => _change(() {
    game.restart();
    _clock
      ..reset()
      ..start();
  });

  void _newGame() {
    setState(() {
      place = (widget.places.where((p) => p.id != place.id).toList()..shuffle(_random)).first;
      choices = _choices();
      game = RingsGame.mixed(widget.level, _random);
      ring = 0;
      _checked = false;
      _answer = null;
      _before = _steps;
      _move.value = 1;
      _image?.dispose();
      _image = null;
      _clock
        ..reset()
        ..start();
    });
    _load();
  }

  void _dragStart(Offset at, double radius) {
    final v = at - Offset(radius, radius);
    final r = v.distance / radius;
    if (game.solved || _full || r > 1 || r < _core) return;
    _move.value = 1;
    setState(() {
      ring = ((r - _core) / (1 - _core) * game.at.length).floor().clamp(0, game.at.length - 1);
      _angle = v.direction;
    });
  }

  void _dragTo(Offset at, double radius) {
    final last = _angle;
    if (last == null) return;
    final now = (at - Offset(radius, radius)).direction;
    var by = now - last;
    if (by > pi) by -= 2 * pi;
    if (by < -pi) by += 2 * pi;
    setState(() {
      _angle = now;
      _drag += by / (2 * pi) * game.steps;
    });
  }

  void _dragEnd() {
    if (_angle == null) return;
    _angle = null;
    final by = _drag.round();
    _change(() => game.turn(ring, by));
  }

  Widget _disc() => Padding(
    padding: const EdgeInsets.all(12),
    child: Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, box) {
            final radius = box.maxWidth / 2;
            final scheme = Theme.of(context).colorScheme;
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(true),
                const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(false),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () => _pick(1),
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => _pick(-1),
              },
              child: Focus(
                autofocus: true,
                child: TouchSurface(
                  child: Semantics(
                    label: s['rings_map'],
                    child: GestureDetector(
                      key: const Key('rings_disc'),
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanDown: (d) => _dragStart(d.localPosition, radius),
                      onPanUpdate: (d) => _dragTo(d.localPosition, radius),
                      onPanEnd: (_) => _dragEnd(),
                      onPanCancel: () => _angle = null,
                      child: AnimatedBuilder(
                        animation: _move,
                        builder: (context, _) => CustomPaint(
                          size: Size.infinite,
                          painter: _RingsPainter(
                            image: _image,
                            turned: [for (final x in _shown) x / game.steps * 2 * pi],
                            core: _core,
                            picked: game.solved ? null : ring,
                            linked: game.solved ? const [] : game.movedBy(ring).skip(1).toList(),
                            whole: game.solved && _move.isCompleted,
                            line: scheme.primary,
                            empty: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _choice(RingPlace p) => OutlinedButton(
    key: Key('rings_answer_${p.id}'),
    onPressed: () {
      setState(() => _answer = p);
      widget.contest?.onPick?.call(p.id);
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(_name(p), textAlign: TextAlign.center),
    ),
  );

  List<Widget> _question() {
    final text = Theme.of(context).textTheme;
    final answer = _answer;
    return [
      TurningWon(s: s, title: s['rings_won'], moves: game.moves, time: widget.contest == null ? _clock.elapsed : null),
      const SizedBox(height: 12),
      if (answer == null) ...[
        Text(s['rings_which'], style: text.titleMedium),
        const SizedBox(height: 8),
        // Two in a row, so that a phone shows all four at once.
        for (var i = 0; i < choices.length; i += 2) ...[
          TurningPair(_choice(choices[i]), _choice(choices[i + 1])),
          const SizedBox(height: 8),
        ],
      ] else ...[
        Live(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.f(answer.id == place.id ? 'rings_yes' : 'rings_no', [_name(place)]), style: text.titleMedium),
              const SizedBox(height: 4),
              Text(s.lang == 'ka' ? place.factKa : place.factEn),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (widget.contest case final contest?)
          contest.result
        else
          FilledButton.icon(
            key: const Key('turning_new'),
            onPressed: _newGame,
            icon: const Icon(Icons.refresh),
            label: Text(s['turning_new']),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final linked = game.movedBy(ring).length > 1;
    return TurningFrame(
      title: s['game_rings'],
      contest: widget.contest,
      stage: _disc(),
      panel: [
        if (_over && _answer == null)
          widget.contest!.result
        else if (game.solved)
          ..._question()
        else ...[
          Row(
            children: [
              IconButton(
                key: const Key('rings_in'),
                tooltip: s['rings_in'],
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: ring == 0 ? null : () => _pick(-1),
              ),
              Expanded(
                child: Live(
                  child: Text(
                    s.f(linked ? 'rings_now_linked' : 'rings_now', [ring + 1, game.at.length]),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              IconButton(
                key: const Key('rings_out'),
                tooltip: s['rings_out'],
                icon: const Icon(Icons.add_circle_outline),
                onPressed: ring == game.at.length - 1 ? null : () => _pick(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TurnButtons(s: s, onTurn: _turn),
          const SizedBox(height: 8),
          TurningTools(
            s: s,
            moves: game.moves,
            onUndo: () => _change(() => ring = game.undo() ?? ring),
            onRestart: _restart,
            onCheck: () => setState(() => _checked = true),
          ),
          if (_checked) Live(child: Text(s.f('rings_right', [game.right, game.at.length]))),
          if (_full) Live(child: Text(s['turning_limit'])),
        ],
        const SizedBox(height: 12),
        const MapCredit([osmCredit, srtmCredit], alignment: WrapAlignment.start),
      ],
    );
  }
}

class _RingsPainter extends CustomPainter {
  final ui.Image? image;
  final List<double> turned; // radians, per ring
  final double core;
  final int? picked;
  final List<int> linked;

  /// All is right: no lines between the rings any more.
  final bool whole;
  final Color line, empty;
  _RingsPainter({
    required this.image,
    required this.turned,
    required this.core,
    required this.picked,
    required this.linked,
    required this.whole,
    required this.line,
    required this.empty,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    canvas.translate(size.width / 2, size.height / 2);
    double edge(int i) => radius * (core + (1 - core) * i / turned.length);
    Rect circle(double r) => Rect.fromCircle(center: Offset.zero, radius: r);

    void part(double inner, double outer, double angle) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addOval(circle(outer))
          ..addOval(circle(inner)),
      );
      canvas.rotate(angle);
      final image = this.image;
      if (image == null) {
        canvas.drawRect(circle(radius), Paint()..color = empty);
      } else {
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          circle(radius),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      canvas.restore();
    }

    if (whole) {
      part(0, radius, 0);
    } else {
      part(0, edge(0), 0);
      for (var i = 0; i < turned.length; i++) {
        part(edge(i), edge(i + 1), turned[i]);
      }
    }
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true
      ..color = c
      ..strokeWidth = w;
    if (!whole) {
      for (var i = 0; i < turned.length; i++) {
        canvas.drawCircle(Offset.zero, edge(i), stroke(Colors.white, 3));
        canvas.drawCircle(Offset.zero, edge(i), stroke(const Color(0xFF1B1F23), 1));
      }
      for (final i in [...linked, ?picked]) {
        final on = i == picked;
        for (final r in [edge(i) + 2, edge(i + 1) - 2]) {
          canvas.drawCircle(Offset.zero, r, stroke(Colors.white, on ? 7 : 5));
          canvas.drawCircle(Offset.zero, r, stroke(on ? line : line.withValues(alpha: 0.6), on ? 4 : 2));
        }
      }
    }
    // North, on the part that never turns.
    final k = radius * core * 0.16;
    final at = Offset(0, -edge(0) + k * 1.6);
    canvas.drawCircle(at, k * 1.25, Paint()..color = const Color(0xE6FFFFFF));
    canvas.drawPath(
      Path()
        ..moveTo(at.dx, at.dy - k)
        ..lineTo(at.dx + k * 0.65, at.dy + k * 0.75)
        ..lineTo(at.dx, at.dy + k * 0.35)
        ..lineTo(at.dx - k * 0.65, at.dy + k * 0.75)
        ..close(),
      Paint()..color = const Color(0xFF1B1F23),
    );
  }

  @override
  bool shouldRepaint(_RingsPainter old) => true;
}

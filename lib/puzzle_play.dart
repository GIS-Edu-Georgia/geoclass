import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'a11y.dart';
import 'api.dart';
import 'l10n.dart';
import 'mapping.dart' show formatClock;
import 'models.dart';
import 'puzzle.dart';
import 'queue.dart';

/// The student's side of the puzzle: drag each piece from the tray to its place on the board.
class PuzzlePlay extends StatefulWidget {
  final S s;
  final String lang;
  final String token;
  final Map<String, dynamic> settings;
  final int now; // the server's clock, from the same reply as settings
  final Api api;
  final ValueChanged<String> onStopped;

  /// Outlines already loaded; otherwise the widget loads assets/ge_units.json itself.
  final GeoUnits? units;

  /// For the map tiles; tests pass one that never calls the network.
  final http.Client? tiles;
  const PuzzlePlay({
    super.key,
    required this.s,
    required this.lang,
    required this.token,
    required this.settings,
    required this.now,
    required this.api,
    required this.onStopped,
    this.units,
    this.tiles,
  });
  @override
  State<PuzzlePlay> createState() => _PuzzlePlayState();
}

class _PuzzlePlayState extends State<PuzzlePlay> {
  late Map<String, dynamic> _settings = widget.settings;
  late int _clockOffset = widget.now - deviceSeconds();
  Timer? _poll, _tick, _retry, _flash;
  String _participant = '';
  bool _loaded = false;
  bool _sending = false;

  PuzzleBoard? _board;
  ui.Image? _art;
  bool _mapShown = false;
  bool _artFailed = false;

  // The student's own tray: its order and each piece's turn, so neighbours' screens differ.
  List<int> _tray = const [];
  Map<int, int> _angle = {};
  final _placed = <int>{};
  var _mistakes = 0;
  int? _doneAt; // device seconds, server clock
  final _pending = <Map<String, dynamic>>[];
  String? _message;
  int? _wrongPiece;

  final _boardKey = GlobalKey();
  final _viewer = TransformationController();
  double _fit = 1;
  Size _view = Size.zero; // the board's window
  static const _maxZoom = 8.0;

  final _trayScroll = ScrollController();
  static const _traySizes = [76.0, 120.0, 170.0];
  int _traySize = 0;
  bool _sampleShown = true; // the student can fold the finished picture away from over the board
  bool _sampleSmall = false; // or make it smaller

  S get s => widget.s;
  PuzzleSpec get _spec => PuzzleSpec.fromSettings(_settings);
  String get _storeKey => 'puzzle_${widget.token}';
  int get _serverNow => deviceSeconds() + _clockOffset;
  int? get _endsAt => _settings['endsAt'] as int?;
  int? get _startedAt => _settings['startedAt'] as int?;
  int get _resetAt => _settings['resetAt'] as int? ?? 0;
  int get _left => (_endsAt ?? 0) - _serverNow;
  bool get _running => _endsAt != null && _left > 0;
  bool get _done => _board != null && _placed.length == _board!.pieces.length;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _endsAt != null && _left > -2 && !_done) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    _retry?.cancel();
    _flash?.cancel();
    _viewer.dispose();
    _trayScroll.dispose();
    _art?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final units = widget.units ?? await loadGeoUnits();
    final board = buildBoard(units, _spec);
    final prefs = await SharedPreferences.getInstance();
    _participant = await participantId(widget.token);
    _board = board;
    final saved = prefs.getString(_storeKey);
    if (saved != null) {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      final tray = (data['tray'] as List?)?.cast<int>();
      if (data['resetAt'] == _resetAt && tray != null && tray.every((i) => i >= 0 && i < board.pieces.length)) {
        _tray = tray;
        _angle = {
          for (final e in (data['angle'] as Map<String, dynamic>? ?? const {}).entries)
            int.parse(e.key): e.value as int,
        };
        _placed.addAll((data['placed'] as List).cast<int>());
        _mistakes = data['mistakes'] as int;
        _doneAt = data['doneAt'] as int?;
        _pending.addAll((data['pending'] as List).cast<Map<String, dynamic>>());
      }
    }
    if (_tray.isEmpty && _placed.isEmpty) _deal();
    if (!mounted) return;
    setState(() => _loaded = true);
    _loadArt(board);
    await _save();
    _send();
    _refresh();
  }

  Future<void> _loadArt(PuzzleBoard board) async {
    final (art, map) = await puzzleArt(board, client: widget.tiles);
    if (!mounted || board != _board) {
      art.dispose();
      return;
    }
    setState(() {
      _art?.dispose();
      _art = art;
      _mapShown = map;
      _artFailed = board.spec.look == 'map' && !map;
    });
  }

  /// A fresh tray: the pieces in a random order, each turned at random if the teacher chose turning.
  void _deal() {
    final board = _board!;
    final random = Random();
    _tray = [for (final p in board.pieces) p.index]..shuffle(random);
    final step = board.spec.step;
    _angle = {
      for (final i in _tray)
        if (step > 0) i: (1 + random.nextInt(360 ~/ step - 1)) * step,
    };
  }

  Future<void> _save() async {
    await (await SharedPreferences.getInstance()).setString(
      _storeKey,
      jsonEncode({
        'resetAt': _resetAt,
        'tray': _tray,
        'angle': {for (final e in _angle.entries) '${e.key}': e.value},
        'placed': _placed.toList(),
        'mistakes': _mistakes,
        'doneAt': _doneAt,
        'pending': _pending,
      }),
    );
  }

  /// Asks the server whether the clock changed. Quick while waiting, so everyone starts together.
  Future<void> _refresh() async {
    _poll?.cancel();
    try {
      final data = await widget.api.join(widget.token);
      if (!mounted) return;
      final status = data['status'] as String;
      if (status != 'open') {
        widget.onStopped(status);
        return;
      }
      final settings = data['settings'] as Map<String, dynamic>? ?? const {};
      setState(() {
        _clockOffset = (data['now'] as int? ?? deviceSeconds()) - deviceSeconds();
        final reset = (settings['resetAt'] as int? ?? 0) != _resetAt;
        _settings = settings;
        if (reset) {
          _placed.clear();
          _pending.clear();
          _mistakes = 0;
          _doneAt = null;
          _deal();
        }
      });
      await _save();
    } on ApiError catch (e) {
      if (e.status == 404) {
        widget.onStopped('closed');
        return;
      }
    } on NoConnection {
      // The clock keeps counting on the device.
    }
    if (mounted) {
      _poll = Timer(Duration(seconds: _endsAt == null ? 4 : (_running ? 10 : 15)), _refresh);
    }
  }

  /// Sends in the order played. A placement the server refuses is dropped: it can't be played again.
  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    _retry?.cancel();
    var again = false;
    while (mounted && _pending.isNotEmpty && !again) {
      final item = _pending.first;
      try {
        await widget.api.submit({
          'token': widget.token,
          'submissionId': item['id'],
          'participantId': _participant,
          'answer': {'ok': item['ok'], 'piece': item['piece']},
          'lat': 0,
          'lon': 0,
        });
        _pending.removeAt(0);
      } on NoConnection {
        again = true;
      } on ApiError catch (e) {
        if (e.status == 429 || e.status >= 500) {
          again = true;
        } else if (e.key == 'session_paused' || e.key == 'session_closed') {
          _sending = false;
          if (mounted) widget.onStopped(e.key.replaceFirst('session_', ''));
          return;
        } else {
          _pending.removeAt(0);
        }
      }
      await _save();
      if (mounted) setState(() {});
    }
    _sending = false;
    if (again && mounted) _retry = Timer(const Duration(seconds: 10), _send);
  }

  double get _zoom => _viewer.value.getMaxScaleOnAxis();

  /// Zooms the board round the middle of its window and keeps it inside; 1 shows the whole picture.
  void _zoomTo(double zoom) {
    final z = zoom.clamp(1.0, _maxZoom);
    final middle = _view.center(Offset.zero);
    final at = middle - _viewer.toScene(middle) * z;
    setState(() {
      _viewer.value = Matrix4.identity()
        ..translateByDouble(at.dx.clamp(_view.width * (1 - z), 0.0), at.dy.clamp(_view.height * (1 - z), 0.0), 0, 1)
        ..scaleByDouble(z, z, 1, 1);
    });
  }

  /// Bigger or smaller pieces in the tray. The board's window changes with it, so its zoom is put right after.
  void _resizeTray(int by) {
    setState(() => _traySize = (_traySize + by).clamp(0, _traySizes.length - 1));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _zoomTo(_zoom);
    });
  }

  /// Opens the tray's pieces large, one at a time, from [piece] or the first.
  Future<void> _browse([int? piece]) async {
    if (_tray.isEmpty || _art == null) return;
    final art = _art!.clone(); // the page can close under the dialog, which disposes of this copy itself
    await showDialog<void>(
      context: context,
      builder: (_) => _PieceBrowser(
        s: s,
        pieces: [for (final i in _tray) _board!.pieces[i]],
        start: piece == null ? 0 : max(0, _tray.indexOf(piece)),
        art: art,
        credit: PuzzleCredit(spec: _spec, map: _mapShown),
        name: _spec.names && !_spec.cut ? (p) => p.name(widget.lang) : null,
        angle: (p) => _angle[p.index] ?? 0,
        onTurn: _spec.step == 0
            ? null
            : (p) {
                if (mounted) _turn(p.index);
              },
      ),
    );
  }

  void _turn(int piece) {
    final step = _spec.step;
    if (step == 0 || !_running) return;
    setState(() => _angle[piece] = ((_angle[piece] ?? 0) + step) % 360);
    _save();
  }

  void _say(String? message, {int? wrong}) {
    _flash?.cancel();
    setState(() {
      _message = message;
      _wrongPiece = wrong;
    });
    _flash = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() {
          _message = null;
          _wrongPiece = null;
        });
      }
    });
  }

  /// A piece was let go over the board, its centre at [global].
  void _drop(int index, Offset global) {
    final board = _board!;
    final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !_running || _placed.contains(index)) return;
    final at = box.globalToLocal(global) / _fit;
    final piece = board.pieces[index];
    final tolerance = max(24 / (_fit * _zoom), 0.3 * min(piece.bounds.width, piece.bounds.height));
    final near = (at - piece.center).distance <= tolerance;
    final turned = (_angle[index] ?? 0) % 360 != 0;
    if (near && !turned) {
      setState(() {
        _placed.add(index);
        _tray = [..._tray]..remove(index);
        _pending.add({'id': randomId(), 'ok': true, 'piece': index});
        if (_done) _doneAt = _serverNow;
      });
      _say(null);
    } else {
      setState(() {
        _mistakes++;
        _pending.add({'id': randomId(), 'ok': false, 'piece': index});
      });
      _say(near ? s['puzzle_turn'] : s['puzzle_wrong'], wrong: index);
    }
    _save().then((_) => _send());
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    if (_endsAt == null) return _waiting();
    return Column(
      children: [
        _header(),
        // Over the board, so a message never moves it under the finger.
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: _boardView()),
              if (_message != null || _artFailed || !_running || _done)
                Positioned(top: 0, left: 0, right: 0, child: IgnorePointer(child: _banner())),
            ],
          ),
        ),
        // On a phone held sideways very large text would leave no room for the board itself.
        if (_tray.isNotEmpty && _running)
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: MediaQuery.sizeOf(context).height < 480 ? 1.2 : double.infinity,
            child: _trayView(),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: PuzzleCredit(spec: _spec, map: _mapShown),
        ),
      ],
    );
  }

  Widget _waiting() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.extension, size: 56),
          const SizedBox(height: 16),
          Text(s['mapping_wait'], textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(s['puzzle_wait_body'], textAlign: TextAlign.center),
          const SizedBox(height: 24),
          const CircularProgressIndicator(),
        ],
      ),
    ),
  );

  Widget _header() {
    final theme = Theme.of(context);
    final hurry = _running && !_done && _left <= 30;
    return MediaQuery.withClampedTextScaling(
      // Large already, and on one line on a phone.
      maxScaleFactor: 1.3,
      child: Material(
        color: hurry ? theme.colorScheme.errorContainer : theme.colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(_running ? Icons.timer : Icons.timer_off),
              const SizedBox(width: 8),
              Flexible(
                // The clock is short; the words after it can be longer than a phone.
                flex: _running ? 0 : 1,
                child: Live(
                  on: !_running,
                  child: Text(_running ? formatClock(_left) : s['mapping_time_up'], style: theme.textTheme.titleLarge),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        if (_pending.isNotEmpty) ...[
                          Tooltip(
                            message: s['mapping_waiting_send'],
                            child: const Icon(Icons.cloud_upload_outlined, size: 20),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          s.f('puzzle_placed', [_placed.length, _board!.pieces.length]),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(width: 12),
                        Icon(Icons.close, size: 18, color: theme.colorScheme.error, semanticLabel: s['a11y_mistakes']),
                        Text('$_mistakes', style: theme.textTheme.titleMedium),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner() {
    final theme = Theme.of(context);
    final took = _doneAt == null ? null : max(0, _doneAt! - (_startedAt ?? _doneAt!));
    final text =
        _message ??
        (_done
            ? s.f('puzzle_done', [formatClock(took ?? 0)])
            : !_running
            ? s.f('puzzle_final', [_placed.length, _board!.pieces.length])
            : s['puzzle_map_failed']);
    final bad = _message != null && _wrongPiece != null;
    return Material(
      color: bad ? theme.colorScheme.errorContainer : theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Live(
          child: Text(text, textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
        ),
      ),
    );
  }

  Widget _boardView() {
    final board = _board!;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        _fit = min(box.maxWidth / board.size.width, box.maxHeight / board.size.height);
        _view = box.biggest;
        final size = board.size * _fit;
        return DragTarget<int>(
          onWillAcceptWithDetails: (_) => _running,
          onAcceptWithDetails: (d) {
            final piece = board.pieces[d.data];
            final shown = piece.bounds.size * _fit * _zoom;
            _drop(d.data, d.offset + Offset(shown.width / 2, shown.height / 2));
          },
          // The buttons are inside the target, so a piece let go over them still lands on the board.
          builder: (context, _, _) => Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                transformationController: _viewer,
                maxScale: _maxZoom,
                onInteractionEnd: (_) => setState(() {}),
                child: Center(
                  child: CustomPaint(
                    key: _boardKey,
                    size: size,
                    painter: BoardPainter(
                      board: board,
                      art: _art,
                      placed: {..._placed},
                      lang: widget.lang,
                      background: theme.colorScheme.surfaceContainerHighest,
                      ink: theme.colorScheme.onSurface,
                      scale: _fit,
                    ),
                  ),
                ),
              ),
              Positioned(right: 8, bottom: 8, child: _zoomButtons()),
              if (_spec.sample)
                // Below a banner that stays, such as the one at the end.
                Positioned(right: 8, top: _artFailed || !_running || _done ? 52 : 8, child: _sample()),
            ],
          ),
        );
      },
    );
  }

  /// The finished picture, small in the corner; a tap opens it over the whole screen. As it can lie over the
  /// board, the student can make it smaller still, or fold it into a button.
  Widget _sample() {
    final board = _board!;
    final theme = Theme.of(context);
    if (!_sampleShown) {
      return FilledButton.tonalIcon(
        onPressed: () => setState(() => _sampleShown = true),
        icon: const Icon(Icons.image_outlined),
        label: Text(s['puzzle_sample_show']),
      );
    }
    final fit =
        min(min(240, _view.width * 0.34) / board.size.width, _view.height * 0.3 / board.size.height) *
        (_sampleSmall ? 0.55 : 1);
    Widget button(String tip, IconData icon, VoidCallback onPressed) => IconButton(
      tooltip: s[tip],
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    );
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: theme.colorScheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(
                _sampleSmall ? 'puzzle_sample_bigger' : 'puzzle_sample_smaller',
                _sampleSmall ? Icons.add : Icons.remove,
                () => setState(() => _sampleSmall = !_sampleSmall),
              ),
              button('puzzle_sample_hide', Icons.close, () => setState(() => _sampleShown = false)),
            ],
          ),
          Tooltip(
            message: s['puzzle_sample_open'],
            child: InkWell(
              key: const Key('puzzle_sample_small'),
              onTap: _art == null ? null : _openSample,
              // The map can take a while: its place is kept, so nobody thinks there is no picture.
              child: _art == null
                  ? SizedBox.fromSize(
                      size: board.size * fit,
                      child: const Center(child: CircularProgressIndicator()),
                    )
                  : CustomPaint(size: board.size * fit, painter: SamplePainter(board, _art!)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSample() async {
    final art = _art!.clone(); // the page can close under the dialog, which disposes of this copy itself
    await showDialog<void>(
      context: context,
      builder: (_) => _SampleView(
        s: s,
        board: _board!,
        art: art,
        credit: PuzzleCredit(spec: _spec, map: _mapShown),
      ),
    );
  }

  Widget _zoomButtons() => Material(
    color: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0.9),
    elevation: 2,
    borderRadius: BorderRadius.circular(24),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: s['puzzle_zoom_out'],
          onPressed: _zoom > 1.01 ? () => _zoomTo(_zoom / 1.6) : null,
          icon: const Icon(Icons.zoom_out),
        ),
        IconButton(
          tooltip: s['puzzle_whole'],
          onPressed: _zoom > 1.01 ? () => _zoomTo(1) : null,
          icon: const Icon(Icons.fit_screen),
        ),
        IconButton(
          tooltip: s['puzzle_zoom_in'],
          onPressed: _zoom < _maxZoom - 0.01 ? () => _zoomTo(_zoom * 1.6) : null,
          icon: const Icon(Icons.zoom_in),
        ),
      ],
    ),
  );

  Widget _trayView() {
    final board = _board!;
    final theme = Theme.of(context);
    // Never so tall that the board has no room, as on a phone held sideways.
    final most = max(_traySizes.first, MediaQuery.sizeOf(context).height * 0.25);
    final box = min(_traySizes[_traySize], most);
    final names = _spec.names && !_spec.cut;
    final room = MediaQuery.sizeOf(context).height >= 480;
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _spec.step > 0 ? s['puzzle_hint_turn'] : s['puzzle_hint'],
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: s['puzzle_browse'],
                  onPressed: _art == null ? null : _browse,
                  icon: const Icon(Icons.visibility_outlined),
                ),
                IconButton(
                  tooltip: s['puzzle_pieces_smaller'],
                  onPressed: _traySize > 0 ? () => _resizeTray(-1) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                IconButton(
                  tooltip: s['puzzle_pieces_bigger'],
                  onPressed: _traySize < _traySizes.length - 1 && box < most ? () => _resizeTray(1) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
          SizedBox(
            height: box + (names ? 8 + 32 * (room ? textGrowth(context) : min(1.2, textGrowth(context))) : 16),
            // A mouse drags the tray sideways too, like a finger.
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(dragDevices: PointerDeviceKind.values.toSet(), scrollbars: false),
              child: Scrollbar(
                controller: _trayScroll,
                thumbVisibility: true,
                child: ListView(
                  controller: _trayScroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  children: [for (final i in _tray) _trayPiece(board.pieces[i], box, names)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trayPiece(PuzzlePiece piece, double box, bool names) {
    final angle = _angle[piece.index] ?? 0;
    final b = piece.bounds;
    // Fits by the diagonal when pieces turn, so a turned piece stays in its box.
    final scale = (box - 8) / (_spec.step > 0 ? b.size.longestSide * sqrt2 : b.size.longestSide);
    final thumb = SizedBox(
      width: box,
      height: box,
      child: Center(
        child: PieceView(
          piece: piece,
          art: _art,
          scale: scale,
          angle: angle,
          tint: _wrongPiece == piece.index ? const Color(0x66FF1744) : null,
        ),
      ),
    );
    return Padding(
      key: ValueKey('piece-${piece.index}'),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: names ? max(box, 84) : box,
        child: Column(
          children: [
            Draggable<int>(
              data: piece.index,
              // Up onto the board drags; sideways scrolls the tray.
              affinity: Axis.vertical,
              // Not before the picture is cut, so nobody drags a piece without its map.
              maxSimultaneousDrags: _running && _art != null ? 1 : 0,
              // The piece rides a little above the finger, so the finger doesn't hide where it goes.
              // The board's scale is read when the drag starts: a bigger tray or a zoom changes it after this build.
              dragAnchorStrategy: (_, _, _) => Offset(b.width * _fit * _zoom / 2, b.height * _fit * _zoom / 2 + 28),
              feedback: Opacity(
                opacity: 0.85,
                child: Builder(
                  builder: (_) => PieceView(piece: piece, art: _art, scale: _fit * _zoom, angle: angle),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.25, child: thumb),
              child: Semantics(
                label: names ? piece.name(widget.lang) : s.f('puzzle_piece_n', [_tray.indexOf(piece.index) + 1]),
                button: true,
                child: GestureDetector(
                  onTap: () => _spec.step > 0 ? _turn(piece.index) : _browse(piece.index),
                  child: thumb,
                ),
              ),
            ),
            if (names)
              Text(
                piece.name(widget.lang),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
      ),
    );
  }
}

/// The tray's pieces one at a time, as large as the screen allows, with a further zoom by fingers or wheel.
class _PieceBrowser extends StatefulWidget {
  final S s;
  final List<PuzzlePiece> pieces;
  final int start;
  final ui.Image art;
  final Widget credit;
  final String Function(PuzzlePiece)? name; // null when the teacher hid the names
  final int Function(PuzzlePiece) angle;
  final ValueChanged<PuzzlePiece>? onTurn; // null when pieces don't turn
  const _PieceBrowser({
    required this.s,
    required this.pieces,
    required this.start,
    required this.art,
    required this.credit,
    required this.name,
    required this.angle,
    required this.onTurn,
  });
  @override
  State<_PieceBrowser> createState() => _PieceBrowserState();
}

class _PieceBrowserState extends State<_PieceBrowser> {
  late int _at = widget.start;

  @override
  void dispose() {
    widget.art.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final piece = widget.pieces[_at];
    return Dialog.fullscreen(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    ['${_at + 1} / ${widget.pieces.length}', ?widget.name?.call(piece)].join(' · '),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(tooltip: s['close'], onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final b = piece.bounds.size;
                  // By the diagonal when pieces turn, so a turned piece isn't cut.
                  final scale = widget.onTurn == null
                      ? min((box.maxWidth - 32) / b.width, (box.maxHeight - 32) / b.height)
                      : (box.biggest.shortestSide - 32) / sqrt(b.width * b.width + b.height * b.height);
                  return InteractiveViewer(
                    key: ValueKey(piece.index), // every piece starts unzoomed
                    maxScale: 6,
                    child: Center(
                      child: PieceView(
                        piece: piece,
                        art: widget.art,
                        scale: max(0.01, scale),
                        angle: widget.angle(piece),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton.filledTonal(
                    tooltip: s['puzzle_previous'],
                    onPressed: _at > 0 ? () => setState(() => _at--) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  if (widget.onTurn != null)
                    IconButton.filledTonal(
                      tooltip: s['puzzle_turn_piece'],
                      onPressed: () => setState(() => widget.onTurn!(piece)),
                      icon: const Icon(Icons.rotate_right),
                    ),
                  IconButton.filledTonal(
                    tooltip: s['puzzle_next'],
                    onPressed: _at < widget.pieces.length - 1 ? () => setState(() => _at++) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            widget.credit,
          ],
        ),
      ),
    );
  }
}

/// The finished picture over the whole screen, zoomed by fingers or wheel.
class _SampleView extends StatefulWidget {
  final S s;
  final PuzzleBoard board;
  final ui.Image art;
  final Widget credit;
  const _SampleView({required this.s, required this.board, required this.art, required this.credit});
  @override
  State<_SampleView> createState() => _SampleViewState();
}

class _SampleViewState extends State<_SampleView> {
  @override
  void dispose() {
    widget.art.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    child: SafeArea(
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 16),
              Expanded(child: Text(widget.s['puzzle_sample'], style: Theme.of(context).textTheme.titleMedium)),
              IconButton(
                tooltip: widget.s['close'],
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Expanded(
            child: InteractiveViewer(
              maxScale: 8,
              child: Center(
                child: AspectRatio(
                  aspectRatio: widget.board.size.aspectRatio,
                  child: CustomPaint(
                    key: const Key('puzzle_sample_large'),
                    painter: SamplePainter(widget.board, widget.art),
                  ),
                ),
              ),
            ),
          ),
          widget.credit,
        ],
      ),
    ),
  );
}

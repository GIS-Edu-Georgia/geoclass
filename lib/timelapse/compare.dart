import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import 'frame_map.dart';
import 'timelapse.dart';

/// Two years of one place on one map: [yearA] to the left of a line, [yearB] to the right. The line is dragged on
/// the map, or moved with the slider under it, which a keyboard and a screen reader can use too.
class CompareMap extends StatefulWidget {
  final S s;
  final SiteFrames site;
  final int yearA, yearB;
  const CompareMap({super.key, required this.s, required this.site, required this.yearA, required this.yearB});
  @override
  State<CompareMap> createState() => _CompareMapState();
}

class _CompareMapState extends State<CompareMap> {
  double _at = 0.5;

  void _move(double at) => setState(() => _at = at.clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final a = widget.site.frameOf(widget.yearA), b = widget.site.frameOf(widget.yearB);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final x = box.maxWidth * _at;
              return Stack(
                children: [
                  Positioned.fill(
                    child: FrameMap(
                      site: widget.site,
                      frame: a,
                      layers: [
                        if (b != null)
                          ClipRect(
                            key: const Key('compare_clip'),
                            clipper: RightOf(_at),
                            child: frameLayer(widget.site, b),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: x - 1.5,
                    width: 3,
                    top: 0,
                    bottom: 0,
                    child: const IgnorePointer(child: ColoredBox(color: Colors.white)),
                  ),
                  Positioned(top: 8, left: 8, child: _Year(widget.yearA)),
                  Positioned(top: 8, right: 8, child: _Year(widget.yearB)),
                  Positioned(
                    left: x - 24,
                    width: 48,
                    top: box.maxHeight / 2 - 24,
                    height: 48,
                    // The slider says the same to a screen reader.
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        key: const Key('compare_handle'),
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (d) => _move(_at + d.delta.dx / box.maxWidth),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(blurRadius: 4, color: Colors.black38)],
                          ),
                          child: Icon(Icons.swap_horiz, color: Colors.black87),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Semantics(
          label: widget.s.f('timelapse_compare_line', [widget.yearA, widget.yearB]),
          child: Slider(
            key: const Key('compare_slider'),
            value: _at,
            semanticFormatterCallback: (v) => '${widget.yearA}: ${(v * 100).round()}%',
            onChanged: _move,
          ),
        ),
      ],
    );
  }
}

/// Leaves only what is to the right of [at], a share of the width.
class RightOf extends CustomClipper<Rect> {
  final double at;
  const RightOf(this.at);
  @override
  Rect getClip(Size size) => Rect.fromLTRB(size.width * at, 0, size.width, size.height);
  @override
  bool shouldReclip(RightOf old) => old.at != at;
}

class _Year extends StatelessWidget {
  final int year;
  const _Year(this.year);
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          '$year',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
    ),
  );
}

/// What both pictures are and whose: "1984 · Landsat 5 TM · …" and the notices, each once.
class CompareCaption extends StatelessWidget {
  final SiteFrames site;
  final int yearA, yearB;
  const CompareCaption({super.key, required this.site, required this.yearA, required this.yearB});

  @override
  Widget build(BuildContext context) => Text(
    [
      for (final y in [yearA, yearB])
        if (site.frameOf(y) case final f?) frameLabel(f),
      {site.creditFor(yearA), site.creditFor(yearB)}.join(' · '),
    ].join('\n'),
    key: const Key('compare_caption'),
    style: Theme.of(context).textTheme.bodySmall,
  );
}

/// The comparison on a page of its own, for the class screen: any two years of the place.
class ComparePage extends StatefulWidget {
  final S s;
  final String title;
  final SiteFrames site;
  final int yearA, yearB;
  const ComparePage({
    super.key,
    required this.s,
    required this.title,
    required this.site,
    required this.yearA,
    required this.yearB,
  });
  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  late int _a = widget.yearA, _b = widget.yearB;

  Widget _pick(String key, String label, int value, ValueChanged<int> onPick) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('$label  '),
      Named(
        label,
        child: DropdownButton<int>(
          key: Key(key),
          value: value,
          items: [for (final f in widget.site.frames) DropdownMenuItem(value: f.year, child: Text('${f.year}'))],
          onChanged: (y) => setState(() => onPick(y!)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 32,
              children: [
                _pick('compare_a', s['timelapse_compare_left'], _a, (y) => _a = y),
                _pick('compare_b', s['timelapse_compare_right'], _b, (y) => _b = y),
              ],
            ),
            Expanded(
              child: CompareMap(s: s, site: widget.site, yearA: _a, yearB: _b),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: CompareCaption(site: widget.site, yearA: _a, yearB: _b),
            ),
          ],
        ),
      ),
    );
  }
}

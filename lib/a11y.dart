import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'a11y_io.dart' if (dart.library.js_interop) 'a11y_web.dart';
import 'l10n.dart';

/// Whether the browser asks for less motion. Flutter reads this from Android itself, but not from a browser.
bool get browserWantsLessMotion => prefersReducedMotion();

/// How much larger than normal the text is; never under 1, so fixed heights only grow with it.
double textGrowth(BuildContext context) {
  final k = MediaQuery.textScalerOf(context).scale(14) / 14;
  return k < 1 ? 1 : k;
}

/// A [SegmentedButton]; at large text its choices stand one under the other, each as high as its words need. Beside
/// each other the words would be cut.
class Segments<T> extends StatelessWidget {
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool emptySelectionAllowed, showSelectedIcon;
  final ButtonStyle? style;

  const Segments({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.emptySelectionAllowed = false,
    this.showSelectedIcon = true,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    if (textGrowth(context) <= 1.2) {
      return SegmentedButton<T>(
        segments: segments,
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        emptySelectionAllowed: emptySelectionAllowed,
        showSelectedIcon: showSelectedIcon,
        style: style,
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final x in segments) _choice(x, selected.contains(x.value), colors)],
    );
  }

  Widget _choice(ButtonSegment<T> x, bool on, ColorScheme colors) => MergeSemantics(
    child: Semantics(
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          foregroundColor: on ? colors.onSecondaryContainer : colors.onSurface,
          backgroundColor: on ? colors.secondaryContainer : null,
        ),
        onPressed: onSelectionChanged == null || !x.enabled
            ? null
            : () {
                if (!on) {
                  onSelectionChanged!({x.value});
                } else if (emptySelectionAllowed) {
                  onSelectionChanged!({});
                }
              },
        icon: Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        label: x.label ?? x.icon!,
      ),
    ),
  );
}

/// The app's own text size on top of the phone's: up to twice the normal size, and never smaller than the phone asks.
class BiggerText extends TextScaler {
  final TextScaler system;
  final double by;
  const BiggerText(this.system, this.by);

  @override
  double scale(double fontSize) {
    final own = system.scale(fontSize);
    return math.max(own, math.min(own * by, fontSize * 2));
  }

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) => other is BiggerText && other.system == system && other.by == by;

  @override
  int get hashCode => Object.hash(system, by);
}

/// "Reduce motion" for everything Flutter moves by itself (dialogs, menus, messages): the same shortcut it takes when
/// Android asks for less motion. MediaQuery alone does not reach those.
mixin LessMotionBinding on SemanticsBinding {
  static bool still = false;

  @override
  bool get disableAnimations => still || super.disableAnimations;
}

class AppBinding extends WidgetsFlutterBinding with LessMotionBinding {}

/// A fixed colour of a text that also says what it means; with high contrast the page's own text colour.
Color textColour(BuildContext context, Color usual) =>
    MediaQuery.highContrastOf(context) ? Theme.of(context).colorScheme.onSurface : usual;

/// "Right" in text and thin marks: Colors.green is too pale on a light page (2.65:1).
Color goodColour(BuildContext context) => switch ((Theme.of(context).brightness, MediaQuery.highContrastOf(context))) {
  (Brightness.dark, false) => const Color(0xFF81C784),
  (Brightness.dark, true) => const Color(0xFFA5D6A7),
  (Brightness.light, false) => const Color(0xFF2E7D32),
  (Brightness.light, true) => const Color(0xFF0F4D14),
};

/// "Partly right", for the same reason.
Color halfColour(BuildContext context) => switch ((Theme.of(context).brightness, MediaQuery.highContrastOf(context))) {
  (Brightness.dark, _) => Colors.orange,
  (Brightness.light, false) => const Color(0xFFA84300),
  (Brightness.light, true) => const Color(0xFF6B2A00),
};

/// The name of a box for a part of a coordinate: "Latitude (N), degrees". On the screen only its mark is shown.
String boxName(S s, String title, String mark) =>
    '$title, ${s[switch (mark) {
      '°' => 'a11y_degrees',
      '′' => 'a11y_minutes',
      '″' => 'a11y_seconds',
      _ => 'a11y_metres',
    }]}';

/// Text a screen reader says by itself when it appears or changes: an error, a score, the end of the time.
class Live extends StatelessWidget {
  final Widget child;

  /// False while the text changes too often to be said, as a running clock does.
  final bool on;
  const Live({super.key, required this.child, this.on = true});

  @override
  Widget build(BuildContext context) => Semantics(container: true, liveRegion: on, child: child);
}

/// Gives a control without words of its own (a slider, a colour) a name for screen readers.
class Named extends StatelessWidget {
  final String label;
  final Widget child;
  const Named(this.label, {super.key, required this.child});

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(label: label, child: child),
  );
}

/// Pages change at once, for those who asked for less motion.
class NoTransitions extends PageTransitionsBuilder {
  const NoTransitions();

  @override
  Widget buildTransitions<T>(_, _, _, _, Widget child) => child;
}

/// A clear frame around what the keyboard is on. Material's own mark is a faint tint (1.4:1). It shows after Tab
/// and goes at the first touch or click, so nobody else sees it.
class FocusRing extends StatefulWidget {
  final Widget child;
  const FocusRing({super.key, required this.child});

  @override
  State<FocusRing> createState() => FocusRingState();
}

@visibleForTesting
class FocusRingState extends State<FocusRing> {
  bool _keyboard = false, _waiting = false;
  Rect? rect;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    FocusManager.instance.addListener(_moved);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    FocusManager.instance.removeListener(_moved);
    super.dispose();
  }

  bool _key(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.tab) {
      _keyboard = true;
      _moved();
    }
    return false; // only watched: the key still does its work
  }

  void _pointer(PointerEvent e) {
    if (e is! PointerDownEvent || !_keyboard) return;
    _keyboard = false;
    if (rect != null) setState(() => rect = null);
  }

  void _moved() {
    if (!_keyboard) return;
    _watch();
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Looks after every frame drawn for other reasons (scrolling, a page opening), without asking for any itself.
  void _watch() {
    if (_waiting) return;
    _waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waiting = false;
      if (!mounted || !_keyboard) return;
      final now = _focused();
      if (now != rect) setState(() => rect = now);
      _watch();
    });
  }

  Rect? _focused() {
    final node = FocusManager.instance.primaryFocus;
    var box = node is FocusScopeNode ? null : node?.context?.findRenderObject();
    // A text field: the frame goes around the whole field, not around the letters in it.
    if (node?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      node!.context!.visitAncestorElements((e) {
        if (e.widget is InputDecorator) box = e.findRenderObject();
        return e.widget is! TextField;
      });
    }
    final field = box;
    final own = context.findRenderObject();
    if (field is! RenderBox || !field.attached || !field.hasSize || own is! RenderBox) return null;
    return MatrixUtils.transformRect(field.getTransformTo(own), Offset.zero & field.size);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (rect case final r?)
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(key: const Key('focus_ring'), painter: _Ring(r, scheme.onSurface, scheme.surface)),
            ),
          ),
      ],
    );
  }
}

/// Two lines, dark and light, so one of them stands out on any background, a map too.
class _Ring extends CustomPainter {
  final Rect rect;
  final Color inner, outer;
  const _Ring(this.rect, this.inner, this.outer);

  @override
  void paint(Canvas canvas, Size size) {
    // Kept inside the window: a control over its full width would have its frame outside.
    final r = rect.inflate(2).intersect((Offset.zero & size).deflate(3));
    if (r.width <= 0 || r.height <= 0) return;
    void line(Rect r, Color c, double width) => canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = c,
    );
    line(r, outer, 6);
    line(r, inner, 3);
  }

  @override
  bool shouldRepaint(_Ring old) => old.rect != rect || old.inner != inner || old.outer != outer;
}

/// A surface where the place of a touch matters: a map or a drawn plan.
///
/// With semantics on, the web engine turns a click on anything with a tap action into "tap the middle of it", so an
/// answer would land in the middle of the map. The surface keeps its name and its children, but has no tap of its own.
class TouchSurface extends SingleChildRenderObjectWidget {
  const TouchSurface({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTouchSurface();
}

class _RenderTouchSurface extends RenderProxyBox {
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
  }

  @override
  void assembleSemanticsNode(SemanticsNode node, SemanticsConfiguration config, Iterable<SemanticsNode> children) {
    // Only this node: buttons and markers inside are nodes of their own and stay pressable.
    super.assembleSemanticsNode(node, config.copy()..isBlockingUserActions = true, children);
  }
}

/// What stands at the end of a row in a list: a score or a button.
///
/// With enlarged text it could take the whole row on a phone, and a [ListTile] is not drawn at all then.
class RowEnd extends StatelessWidget {
  final Widget child;
  const RowEnd({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );
}

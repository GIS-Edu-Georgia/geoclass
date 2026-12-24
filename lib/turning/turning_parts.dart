import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import 'contest.dart';

/// The map beside its buttons on a wide screen, above them on a phone. The buttons scroll when enlarged text makes
/// them higher than their part of the screen; the map keeps its size whatever they say.
class TurningLayout extends StatelessWidget {
  final Widget stage;
  final List<Widget> panel;
  const TurningLayout({super.key, required this.stage, required this.panel});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final growth = textGrowth(context);
      final buttons = SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: panel),
      );
      if (box.maxWidth > box.maxHeight * 1.1) {
        return Row(
          children: [
            Expanded(child: stage),
            SizedBox(width: min(320 * growth, box.maxWidth * 0.45), child: buttons),
          ],
        );
      }
      return Column(
        children: [
          Expanded(child: stage),
          SizedBox(height: min(270 * growth, box.maxHeight * 0.5), width: double.infinity, child: buttons),
        ],
      );
    },
  );
}

/// The page around the map and its buttons. In a contest there is no page of its own: the student's screen has its bar,
/// and the contest's own line is first among the buttons.
class TurningFrame extends StatelessWidget {
  final String title;
  final ContestFrame? contest;
  final Widget stage;
  final List<Widget> panel;
  const TurningFrame({super.key, required this.title, this.contest, required this.stage, required this.panel});

  @override
  Widget build(BuildContext context) {
    final contest = this.contest;
    if (contest != null) return TurningLayout(stage: stage, panel: [contest.header, ...panel]);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        top: false,
        child: TurningLayout(stage: stage, panel: panel),
      ),
    );
  }
}

/// Two buttons beside each other while their words fit, else one under the other.
class TurningPair extends StatelessWidget {
  final Widget first, second;
  const TurningPair(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 270 * textGrowth(context)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 8), second],
        );
      }
      return Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: 8),
          Expanded(child: second),
        ],
      );
    },
  );
}

/// The two large buttons that turn what is picked.
class TurnButtons extends StatelessWidget {
  final S s;

  /// Called with true for a clockwise turn; null while nothing is picked.
  final void Function(bool clockwise)? onTurn;
  const TurnButtons({super.key, required this.s, required this.onTurn});

  Widget _button(bool clockwise) => FilledButton.icon(
    key: Key(clockwise ? 'turning_right' : 'turning_left'),
    onPressed: onTurn == null ? null : () => onTurn!(clockwise),
    icon: Icon(clockwise ? Icons.rotate_right : Icons.rotate_left),
    label: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(s[clockwise ? 'turning_right' : 'turning_left']),
    ),
  );

  @override
  Widget build(BuildContext context) => TurningPair(_button(false), _button(true));
}

/// Moves so far, with undo, check and start again.
class TurningTools extends StatelessWidget {
  final S s;
  final int moves;
  final VoidCallback onUndo, onRestart;

  /// Null where the level gives no such help.
  final VoidCallback? onCheck;
  const TurningTools({
    super.key,
    required this.s,
    required this.moves,
    required this.onUndo,
    required this.onRestart,
    this.onCheck,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(s.f('turning_moves', [moves])),
      TextButton.icon(
        key: const Key('turning_undo'),
        onPressed: moves == 0 ? null : onUndo,
        icon: const Icon(Icons.undo),
        label: Text(s['turning_undo']),
      ),
      if (onCheck != null)
        TextButton.icon(
          key: const Key('turning_check'),
          onPressed: onCheck,
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(s['turning_check']),
        ),
      TextButton.icon(
        key: const Key('turning_restart'),
        onPressed: moves == 0 ? null : onRestart,
        icon: const Icon(Icons.restart_alt),
        label: Text(s['turning_restart']),
      ),
    ],
  );
}

/// Said when all is right: how many moves and how long it took.
class TurningWon extends StatelessWidget {
  final S s;
  final String title;
  final int moves;

  /// Null in a contest, where the teacher's clock counts.
  final Duration? time;
  const TurningWon({super.key, required this.s, required this.title, required this.moves, required this.time});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Live(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle, color: goodColour(context)),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: text.titleMedium)),
            ],
          ),
          const SizedBox(height: 4),
          Text(time == null ? s.f('turning_moves', [moves]) : s.f('turning_result', [moves, turningClock(time!)])),
        ],
      ),
    );
  }
}

/// 75 seconds as 1:15.
String turningClock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

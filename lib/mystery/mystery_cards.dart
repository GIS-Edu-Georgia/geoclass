import 'dart:math';

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import 'mystery.dart';

/// All the clue cards, by group. A card is opened by a press; ⓘ says what exactly it asks and where the answer is from.
class MysteryCards extends StatelessWidget {
  final S s;

  /// The cards opened and their answers.
  final Map<String, bool> opened;

  /// Null while no card can be opened.
  final ValueChanged<String>? onOpen;
  const MysteryCards({super.key, required this.s, required this.opened, this.onOpen});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = max(1, box.maxWidth ~/ (230 * textGrowth(context)));
      final width = (box.maxWidth - 8 * (columns - 1)) / columns - 0.01;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final MapEntry(key: group, value: cards) in mysteryCards.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(s['mystery_group_$group'], style: Theme.of(context).textTheme.labelLarge),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final card in cards) SizedBox(width: width, child: _card(context, card))],
            ),
          ],
        ],
      );
    },
  );

  Future<void> _press(BuildContext context, String card) async {
    final choices = mysteryChoices(card);
    if (choices == null) return onOpen!(card);
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s['mystery_card_$card']),
        children: [
          for (final x in choices)
            if (!opened.containsKey('$card:$x'))
              SimpleDialogOption(
                key: Key('mystery_choice_$x'),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                onPressed: () => Navigator.pop(context, x),
                child: Text(s['mystery_$x']),
              ),
        ],
      ),
    );
    if (picked != null) onOpen!('$card:$picked');
  }

  void _about(BuildContext context, String card) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s['mystery_card_$card']),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s['mystery_rule_$card']),
            const SizedBox(height: 12),
            Text(s.f('mystery_source', [mysterySources[card]]), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(s['close']))],
    ),
  );

  Widget _card(BuildContext context, String card) {
    final scheme = Theme.of(context).colorScheme;
    final choices = mysteryChoices(card);
    final question = s['mystery_card_$card'];
    // One answer, or one for each continent or hemisphere asked.
    final answers = [
      for (final key in choices?.map((x) => '$card:$x') ?? [card])
        if (opened[key] case final yes?) (choices == null ? null : s['mystery_${key.split(':').last}'], yes),
    ];
    final canOpen = onOpen != null && answers.length < (choices?.length ?? 1);
    final said = [for (final (x, yes) in answers) '${x == null ? '' : '$x: '}${s[yes ? 'yes' : 'no']}'].join(', ');
    return Material(
      color: answers.isEmpty ? scheme.surfaceContainerHighest : scheme.secondaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: canOpen ? scheme.primary : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              enabled: canOpen,
              label: '$question ${answers.isEmpty ? s['mystery_closed'] : said}',
              excludeSemantics: true,
              onTap: canOpen ? () => _press(context, card) : null,
              child: InkWell(
                key: Key('mystery_card_$card'),
                onTap: canOpen ? () => _press(context, card) : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(question, style: const TextStyle(fontSize: 14, height: 1.2)),
                      if (answers.isNotEmpty)
                        Wrap(
                          spacing: 10,
                          children: [
                            for (final (x, yes) in answers)
                              Text.rich(
                                TextSpan(
                                  children: [
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child: Icon(
                                        yes ? Icons.check_circle : Icons.cancel,
                                        size: 18,
                                        color: yes ? goodColour(context) : scheme.error,
                                      ),
                                    ),
                                    TextSpan(text: ' ${x == null ? '' : '$x: '}${s[yes ? 'yes' : 'no']}'),
                                  ],
                                ),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: Key('mystery_info_$card'),
            tooltip: s.f('mystery_info', [question]),
            icon: const Icon(Icons.info_outline, size: 20),
            onPressed: () => _about(context, card),
          ),
        ],
      ),
    );
  }
}

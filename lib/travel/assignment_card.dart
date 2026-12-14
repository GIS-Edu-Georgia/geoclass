import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../files.dart';
import '../l10n.dart';
import 'assignment.dart';
import 'example_page.dart';
import 'template.dart';

/// The presentation assignment on the student's page, about the place this student picked.
class AssignmentCard extends StatelessWidget {
  final S s;
  final Assignment assignment;
  final String place, country;
  const AssignmentCard({super.key, required this.s, required this.assignment, required this.place, this.country = ''});

  void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy(BuildContext context) async {
    final text = assignment.text(s, place);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) _say(context, s['assignment_copied']);
    } on PlatformException {
      // A browser that doesn't let pages write to the clipboard, such as one inside a QR scanner: copied by hand.
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s['assignment_copy_by_hand']),
          content: SingleChildScrollView(child: SelectableText(text)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s['close']))],
        ),
      );
    }
  }

  Future<void> _pdf(BuildContext context) async {
    try {
      await saveBytes(await assignmentPdf(assignment, s, place), 'geoclass-presentation', 'pdf', 'application/pdf');
    } on Exception {
      if (context.mounted) _say(context, s['assignment_pdf_failed']);
    }
  }

  Future<void> _template(BuildContext context) async {
    try {
      final bytes = await presentationTemplate(assignment, s, place: place, country: country);
      final saved = await saveBytes(bytes, templateName(s), 'pptx', pptxMime);
      if (saved && context.mounted) _say(context, s['template_saved']);
    } on Exception {
      if (context.mounted) _say(context, s['template_failed']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.f('assignment_title', [place]), style: text.titleLarge),
            const SizedBox(height: 4),
            Text(assignment.facts(s), style: text.titleSmall),
            Text(s['assignment_total_note'], style: text.bodySmall),
            const SizedBox(height: 12),
            for (final (i, q) in assignment.questions.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 28, child: Text('${i + 1}.', style: text.titleSmall)),
                    Expanded(child: Text(s['assignment_q_$q'])),
                  ],
                ),
              ),
            if (assignment.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(s['assignment_note'], style: text.titleSmall),
              const SizedBox(height: 4),
              SelectableText(assignment.note),
            ],
            const Divider(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.icon(
                  key: const Key('assignment_template'),
                  onPressed: () => _template(context),
                  icon: const Icon(Icons.file_download),
                  // Two lines on a narrow phone.
                  label: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(s['template_button'])),
                ),
                OutlinedButton.icon(
                  key: const Key('assignment_example'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ExamplePage(s: s))),
                  icon: const Icon(Icons.slideshow),
                  label: Text(s['example_button']),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(s['template_about'], style: text.bodySmall),
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lightbulb_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(s['assignment_ai'], style: text.bodySmall)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.icon(
                  key: const Key('assignment_copy'),
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy),
                  label: Text(s['assignment_copy']),
                ),
                OutlinedButton.icon(
                  key: const Key('assignment_pdf'),
                  onPressed: () => _pdf(context),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: Text(s['assignment_pdf']),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

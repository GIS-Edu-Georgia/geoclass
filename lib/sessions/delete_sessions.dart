import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';

/// Asks before deleting every session in [all], the archived ones too, and gives back the ones to delete, or null.
///
/// The owner's list also has the other teachers' sessions (those with a [SessionInfo.teacherName]). They stay
/// unless the owner ticks them. [backup] saves a file first and says whether it was saved.
class DeleteSessionsDialog extends StatefulWidget {
  final S s;
  final List<SessionInfo> all;
  final Future<bool> Function() backup;
  const DeleteSessionsDialog({super.key, required this.s, required this.all, required this.backup});

  @override
  State<DeleteSessionsDialog> createState() => _DeleteSessionsDialogState();
}

class _DeleteSessionsDialogState extends State<DeleteSessionsDialog> {
  bool _others = false;
  bool _saving = false;
  String? _backupNote;

  S get s => widget.s;

  Future<void> _backup() async {
    setState(() {
      _saving = true;
      _backupNote = null;
    });
    String? note;
    try {
      if (await widget.backup()) note = s['saved'];
    } on Exception {
      note = s['save_failed'];
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _backupNote = note;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final others = widget.all.where((x) => x.teacherName != null).length;
    final chosen = [
      for (final x in widget.all)
        if (_others || x.teacherName == null) x,
    ];
    final answers = chosen.fold(0, (sum, x) => sum + (x.responses ?? 0));
    final archived = chosen.where((x) => x.archived).length;
    return AlertDialog(
      title: Text(s['delete_all']),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.f('delete_all_confirm', [chosen.length, answers, archived]), key: const Key('delete_all_text')),
          if (others > 0)
            CheckboxListTile(
              key: const Key('delete_all_others'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(s.f('delete_all_others', [others])),
              value: _others,
              onChanged: (v) => setState(() => _others = v ?? false),
            ),
          if (_backupNote != null) ...[
            const SizedBox(height: 12),
            Text(_backupNote!, style: Theme.of(context).textTheme.titleSmall),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s['cancel'])),
        TextButton(
          key: const Key('delete_all_backup'),
          onPressed: _saving ? null : _backup,
          child: Text(s['backup_first']),
        ),
        FilledButton(
          key: const Key('delete_all_yes'),
          style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
          onPressed: chosen.isEmpty || _saving ? null : () => Navigator.pop(context, chosen),
          child: Text(s.f('delete_all_yes', [chosen.length])),
        ),
      ],
    );
  }
}

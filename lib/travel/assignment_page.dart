import 'dart:math' show max, min;

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../api.dart';
import '../l10n.dart';
import 'assignment.dart';

/// The teacher writes the presentation assignment, changes the one already sent, or takes it back.
/// Closes with the message to show once the server has it; a failed call keeps what was typed.
class AssignmentPage extends StatefulWidget {
  final S s;
  final Api api;
  final String sessionId;
  final Assignment? sent; // the one students have now
  final DateTime? today; // for tests
  const AssignmentPage({super.key, required this.s, required this.api, required this.sessionId, this.sent, this.today});
  @override
  State<AssignmentPage> createState() => _AssignmentPageState();
}

const _maxSlides = 20, _maxMinutes = 20;
const _dueDays = 60;

class _AssignmentPageState extends State<AssignmentPage> {
  late final _start = widget.sent ?? const Assignment();
  late final _questions = {..._start.questions};
  // Slides above one for each question, so ticking a question adds its slide.
  late int _extra = _start.slides - _start.questions.length;
  late int _minutes = _start.minutes;
  late DateTime? _due = _start.due;
  late final _note = TextEditingController(text: _start.note);
  String? _error;
  bool _busy = false;

  S get s => widget.s;

  int get _fewest => max(1, _questions.length);
  int get _slides => min(_maxSlides, _fewest + _extra);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _call(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? problem;
    try {
      await action();
    } on ApiError catch (e) {
      problem = s[e.key];
    } on NoConnection {
      problem = s['no_connection'];
    }
    if (!mounted) return;
    if (problem == null) {
      Navigator.pop(context, done);
      return;
    }
    setState(() {
      _busy = false;
      _error = s.f('failed', [problem]);
    });
  }

  void _send() {
    if (_questions.isEmpty) {
      setState(() => _error = s['assignment_need_question']);
      return;
    }
    final assignment = Assignment(
      questions: [
        for (final q in assignmentQuestions)
          if (_questions.contains(q)) q,
      ],
      slides: _slides,
      minutes: _minutes,
      due: _due,
      note: _note.text.trim(),
    );
    _call(
      () => widget.api.setAssignment(widget.sessionId, assignment.toJson()),
      s[widget.sent == null ? 'assignment_sent' : 'assignment_saved'],
    );
  }

  Future<void> _takeBack() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s['assignment_take_back']),
        content: Text(s['assignment_take_back_body']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s['close'])),
          FilledButton(
            key: const Key('assignment_take_back_yes'),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s['assignment_take_back']),
          ),
        ],
      ),
    );
    if (sure == true && mounted) {
      await _call(() => widget.api.deleteAssignment(widget.sessionId), s['assignment_taken_back']);
    }
  }

  Widget _question(String q) => CheckboxListTile(
    key: Key('assignment_q_$q'),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    dense: true,
    value: _questions.contains(q),
    title: Text(s['assignment_q_$q']),
    onChanged: (v) => setState(() {
      v! ? _questions.add(q) : _questions.remove(q);
      _error = null;
    }),
  );

  List<Widget> _amount(String label, int value, int least, int most, ValueChanged<int> onChanged) => [
    Text(label),
    Named(
      label,
      child: Slider(
        value: value.toDouble().clamp(least.toDouble(), most.toDouble()),
        min: least.toDouble(),
        max: most.toDouble(),
        divisions: most - least,
        label: '$value',
        onChanged: (v) => onChanged(v.round()),
      ),
    ),
  ];

  /// The next days by name. A list and not the date picker, which has no Georgian without another library.
  Widget _dueField() {
    final now = widget.today ?? DateTime.now();
    final days = [for (var i = 0; i <= _dueDays; i++) DateTime(now.year, now.month, now.day + i)];
    final due = _due;
    return DropdownButtonFormField<DateTime?>(
      itemHeight: null, // as high as its text needs
      key: const Key('assignment_due'),
      initialValue: due,
      isExpanded: true,
      menuMaxHeight: 360,
      decoration: InputDecoration(labelText: s['assignment_due'], border: const OutlineInputBorder()),
      items: [
        DropdownMenuItem(value: null, child: Text(s['assignment_no_due'])),
        // A day already past, from an assignment sent earlier.
        if (due != null && !days.contains(due)) DropdownMenuItem(value: due, child: Text(dayLabel(due, s))),
        for (final d in days) DropdownMenuItem(value: d, child: Text(dayLabel(d, s))),
      ],
      onChanged: (v) => setState(() => _due = v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final sent = widget.sent != null;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(s['assignment'])),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s[sent ? 'assignment_intro_sent' : 'assignment_intro']),
                  const SizedBox(height: 16),
                  Text(s['assignment_basics'], style: text.titleMedium),
                  for (final q in assignmentBasics) _question(q),
                  const SizedBox(height: 8),
                  Text(s['assignment_extras'], style: text.titleMedium),
                  for (final q in assignmentExtras) _question(q),
                  const SizedBox(height: 16),
                  ..._amount(
                    s.f('assignment_slides_count', [_slides]),
                    _slides,
                    _fewest,
                    _maxSlides,
                    (v) => setState(() => _extra = v - _fewest),
                  ),
                  Text(
                    s.f('assignment_total_teacher', [_slides + otherSlides]),
                    key: const Key('assignment_total'),
                    style: text.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  ..._amount(
                    s.f('assignment_minutes_count', [_minutes]),
                    _minutes,
                    1,
                    _maxMinutes,
                    (v) => setState(() => _minutes = v),
                  ),
                  const SizedBox(height: 8),
                  _dueField(),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('assignment_note'),
                    controller: _note,
                    maxLength: maxAssignmentNote,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: s['assignment_note_field'],
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Live(
                        child: Text(_error!, style: TextStyle(color: scheme.error)),
                      ),
                    ),
                  FilledButton.icon(
                    key: const Key('assignment_send'),
                    onPressed: _busy ? null : _send,
                    icon: Icon(sent ? Icons.save : Icons.send),
                    label: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(s[sent ? 'assignment_save' : 'assignment_send']),
                    ),
                  ),
                  if (sent) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('assignment_take_back'),
                      style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                      onPressed: _busy ? null : _takeBack,
                      icon: const Icon(Icons.undo),
                      label: Text(s['assignment_take_back']),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

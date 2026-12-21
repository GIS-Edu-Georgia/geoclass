import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'contact.dart';
import 'l10n.dart';
import 'settings.dart';

/// A date as the app shows it: 2026-12-31.
String dayOf(int seconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  return '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
}

class Teacher {
  final String id, name;
  final int createdAt, expiresAt, sessions;
  final int? revokedAt;
  final bool active;
  const Teacher(this.id, this.name, this.createdAt, this.expiresAt, this.revokedAt, this.active, this.sessions);

  factory Teacher.fromJson(Map<String, dynamic> j) => Teacher(
    j['id'] as String,
    j['name'] as String,
    j['createdAt'] as int,
    j['expiresAt'] as int,
    j['revokedAt'] as int?,
    j['active'] as bool,
    j['sessions'] as int? ?? 0,
  );
}

/// The message the owner sends a new teacher, in both languages, with the key and how long it works. The Georgian
/// part speaks to the teacher formally (თქვენ); the greeting stays „გამარჯობა“.
String keyMessage(String name, String key, int expiresAt, String url) =>
    'გამარჯობა, $name!\n'
    'თქვენი GeoClass მასწავლებლის გასაღები: $key\n'
    'შედით $url-ზე, ჩაწერეთ გასაღები და დააჭირეთ „შესვლას“. გასაღები მოქმედებს ${dayOf(expiresAt)}-მდე. '
    'ნუ გაუზიარებთ სხვას: ვისაც ის აქვს, თქვენს სესიებს ხედავს.\n'
    'დახმარება თუ დაგჭირდებათ, დამიკავშირდით: $supportEmail ან $supportPhone.\n'
    '\n'
    'Hello, $name!\n'
    'Your GeoClass teacher key: $key\n'
    'Open $url, enter the key and press "Sign in". The key works until ${dayOf(expiresAt)}. '
    'Do not share it: whoever has it sees your sessions.\n'
    'If you need help, contact me at $supportEmail or $supportPhone.';

/// A key that still works but ends within 14 days, so the owner can extend it in time.
bool endsSoon(Teacher t, DateTime now) {
  if (t.revokedAt != null || !t.active) return false;
  final left = t.expiresAt - now.millisecondsSinceEpoch ~/ 1000;
  return left <= const Duration(days: 14).inSeconds;
}

/// The owner's list of teachers: add one with a validity, see until when each works, revoke or extend.
class TeachersPage extends StatefulWidget {
  final Settings settings;
  const TeachersPage({super.key, required this.settings});
  @override
  State<TeachersPage> createState() => _TeachersPageState();
}

class _TeachersPageState extends State<TeachersPage> {
  List<Teacher>? _teachers;
  String? _error;

  S get s => widget.settings.s;
  Api get _api => Api(teacherKey: widget.settings.teacherKey);

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _problem(Object e) => s.f('failed', [e is ApiError ? s[e.key] : s['no_connection']]);

  Future<void> _load() async {
    try {
      final list = await _api.teachers();
      if (mounted) {
        setState(() {
          _teachers = list.map(Teacher.fromJson).toList();
          _error = null;
        });
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = _problem(e));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } on Exception catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_problem(e))));
    }
  }

  Future<void> _add() async {
    final picked = await showDialog<(String, int, String)>(
      context: context,
      builder: (_) => ValidityDialog(s: s, askName: true),
    );
    if (picked == null) return;
    await _run(() async {
      final (teacher, key) = await _api.createTeacher(picked.$1, picked.$2, picked.$3);
      if (mounted) await _showKey(Teacher.fromJson(teacher), key);
    });
  }

  /// Asks for the address, then has the server send the letter: the new [key], or without it the end date.
  Future<void> _mail(BuildContext ctx, Teacher t, {String? key}) async {
    final to = await showDialog<String>(
      context: ctx,
      builder: (_) => MailToDialog(s: s),
    );
    if (to == null || !ctx.mounted) return;
    final messenger = ScaffoldMessenger.of(ctx);
    try {
      await _api.mailTeacher(t.id, to, key: key);
      messenger.showSnackBar(SnackBar(content: Text(s.f('mail_sent', [to]))));
    } on Exception catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_problem(e))));
    }
  }

  Future<void> _showKey(Teacher t, String key) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final message = keyMessage(t.name, key, t.expiresAt, publicUrl);
      Future<void> copy(String text) async {
        await Clipboard.setData(ClipboardData(text: text));
        if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(s['cite_copied'])));
      }

      return AlertDialog(
        title: Text(s.f('teacher_key_for', [t.name])),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s['teacher_key_once']),
                const SizedBox(height: 12),
                SelectableText(key, style: const TextStyle(fontFamily: 'monospace')),
                const SizedBox(height: 16),
                Text(s['teacher_message'], style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(message),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(onPressed: () => copy(key), icon: const Icon(Icons.key), label: Text(s['teacher_copy_key'])),
          TextButton.icon(
            onPressed: () => copy(message),
            icon: const Icon(Icons.copy),
            label: Text(s['teacher_copy_message']),
          ),
          TextButton.icon(
            onPressed: () => _mail(ctx, t, key: key),
            icon: const Icon(Icons.mail_outline),
            label: Text(s['teacher_mail']),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(s['close'])),
        ],
      );
    },
  );

  Future<void> _extend(Teacher t) async {
    final picked = await showDialog<(String, int, String)>(
      context: context,
      builder: (_) => ValidityDialog(s: s, askName: false),
    );
    if (picked == null) return;
    await _run(() => _api.updateTeacher(t.id, {'amount': picked.$2, 'unit': picked.$3}));
  }

  String _state(Teacher t) {
    if (t.revokedAt != null) return s['teacher_revoked'];
    if (!t.active) return s.f('teacher_expired', [dayOf(t.expiresAt)]);
    if (endsSoon(t, DateTime.now())) return s.f('teacher_ends_soon', [dayOf(t.expiresAt)]);
    return s.f('teacher_until', [dayOf(t.expiresAt)]);
  }

  @override
  Widget build(BuildContext context) {
    final teachers = _teachers;
    return Scaffold(
      appBar: AppBar(title: Text(s['teachers'])),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add),
        label: Text(s['teacher_add']),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _error != null
                ? Center(child: Text(_error!))
                : teachers == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      Text(s['teachers_note'], style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      if (teachers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text(s['teachers_none'])),
                        ),
                      for (final t in teachers)
                        Card(
                          child: ListTile(
                            leading: endsSoon(t, DateTime.now())
                                ? Icon(Icons.schedule, color: Theme.of(context).colorScheme.error)
                                : Icon(t.active ? Icons.person : Icons.person_off),
                            title: Text(t.name),
                            subtitle: Text(
                              '${_state(t)} · ${s.f('teacher_sessions', [t.sessions])}',
                              style: endsSoon(t, DateTime.now())
                                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                                  : null,
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) => switch (v) {
                                'extend' => _extend(t),
                                'mail' => _mail(context, t),
                                'revoke' => _run(() => _api.updateTeacher(t.id, {'revoked': true})),
                                _ => _run(() => _api.updateTeacher(t.id, {'revoked': false})),
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'extend', child: Text(s['teacher_extend'])),
                                if (t.active) PopupMenuItem(value: 'mail', child: Text(s['teacher_mail_end'])),
                                if (t.revokedAt == null)
                                  PopupMenuItem(value: 'revoke', child: Text(s['teacher_revoke']))
                                else
                                  PopupMenuItem(value: 'restore', child: Text(s['teacher_unrevoke'])),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Asks for how long a key works (a number of days, months or years) and, for a new teacher, their name.
/// Returns (name, amount, unit).
class ValidityDialog extends StatefulWidget {
  final S s;
  final bool askName;
  const ValidityDialog({super.key, required this.s, required this.askName});
  @override
  State<ValidityDialog> createState() => _ValidityDialogState();
}

class _ValidityDialogState extends State<ValidityDialog> {
  final _name = TextEditingController();
  final _amount = TextEditingController(text: '30');
  String _unit = 'day';

  S get s => widget.s;

  int? get _number {
    final n = int.tryParse(_amount.text.trim());
    final max = switch (_unit) {
      'day' => 1825,
      'month' => 60,
      _ => 5,
    };
    return n != null && n >= 1 && n <= max ? n : null;
  }

  bool get _ok => _number != null && (!widget.askName || _name.text.trim().isNotEmpty);

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.askName ? s['teacher_add'] : s['teacher_extend']),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.askName) ...[
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 100,
              decoration: InputDecoration(labelText: s['teacher_name'], border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(labelText: s['teacher_valid_for'], border: const OutlineInputBorder()),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _unit,
                items: [
                  for (final u in const ['day', 'month', 'year']) DropdownMenuItem(value: u, child: Text(s['unit_$u'])),
                ],
                onChanged: (v) => setState(() => _unit = v ?? 'day'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(s['teacher_valid_note'], style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(s['cancel'])),
      FilledButton(
        onPressed: _ok ? () => Navigator.pop(context, (_name.text.trim(), _number!, _unit)) : null,
        child: Text(widget.askName ? s['create'] : s['save']),
      ),
    ],
  );
}

/// The address a letter goes to: one plain address, as the server takes it (mailAddress in worker/src/mail.ts).
class MailToDialog extends StatefulWidget {
  final S s;
  const MailToDialog({super.key, required this.s});
  @override
  State<MailToDialog> createState() => _MailToDialogState();
}

class _MailToDialogState extends State<MailToDialog> {
  static final _address = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$');
  final _to = TextEditingController();

  S get s => widget.s;
  String get _value => _to.text.trim();
  bool get _ok => _value.length <= 254 && _address.hasMatch(_value);

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(s['teacher_mail']),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _to,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: s['mail_to'], border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _ok ? Navigator.pop(context, _value) : null,
          ),
          const SizedBox(height: 8),
          Text(s.f('mail_from', [supportEmail]), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(s['cancel'])),
      FilledButton(onPressed: _ok ? () => Navigator.pop(context, _value) : null, child: Text(s['send_mail'])),
    ],
  );
}

import 'package:flutter/material.dart';

import '../a11y.dart';
import '../api.dart';
import '../l10n.dart';

/// A game the teacher has put together and keeps: what the setup page sends for a session, and what its list was
/// chosen from.
class MountainTemplate {
  final String id, name;

  /// Null in a list.
  final Map<String, dynamic>? data;
  const MountainTemplate(this.id, this.name, [this.data]);

  factory MountainTemplate.fromJson(Map<String, dynamic> j) =>
      MountainTemplate(j['id'] as String, j['name'] as String, j['data'] as Map<String, dynamic>?);
}

/// The teacher's templates on the server (worker/src/templates.ts).
class MountainTemplateApi {
  final Api api;
  const MountainTemplateApi(this.api);

  static MountainTemplate _one(Map<String, dynamic> j) =>
      MountainTemplate.fromJson(j['template'] as Map<String, dynamic>);

  Future<List<MountainTemplate>> list() async => [
    for (final t in (await api.request('GET', 'templates?game=mountains'))['templates'] as List)
      MountainTemplate.fromJson(t as Map<String, dynamic>),
  ];
  Future<MountainTemplate> get(String id) async => _one(await api.request('GET', 'templates/$id'));
  Future<MountainTemplate> create(String name, Map<String, dynamic> data) async =>
      _one(await api.request('POST', 'templates', {'game': 'mountains', 'name': name, 'data': data}));
  Future<MountainTemplate> save(MountainTemplate t, Map<String, dynamic> data) async =>
      _one(await api.request('PATCH', 'templates/${t.id}', {'data': data}));
  Future<void> delete(String id) => api.request('DELETE', 'templates/$id');
}

String templateError(S s, Object e) => s.f('failed', [e is ApiError ? s[e.key] : s['no_connection']]);

Future<String?> askTemplateName(BuildContext context, S s) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(s: s),
  );
  return name == null || name.trim().isEmpty ? null : name.trim();
}

class _NameDialog extends StatefulWidget {
  final S s;
  const _NameDialog({required this.s});
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.s['mountains_template_save']),
    content: TextField(
      key: const Key('mountains_template_name'),
      controller: _name,
      autofocus: true,
      maxLength: 80,
      decoration: InputDecoration(labelText: widget.s['emergency_template_name']),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.s['cancel'])),
      FilledButton(
        key: const Key('mountains_template_ok'),
        onPressed: () => Navigator.pop(context, _name.text),
        child: Text(widget.s['save']),
      ),
    ],
  );
}

/// The teacher's templates: one is pressed to open it in the setup page.
class MountainTemplatesPage extends StatefulWidget {
  final S s;
  final MountainTemplateApi templates;
  const MountainTemplatesPage({super.key, required this.s, required this.templates});
  @override
  State<MountainTemplatesPage> createState() => _MountainTemplatesPageState();
}

class _MountainTemplatesPageState extends State<MountainTemplatesPage> {
  List<MountainTemplate>? _list;
  String? _error;
  bool _busy = false;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  /// Does something and shows the list as it is then.
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      final list = await widget.templates.list();
      if (mounted) setState(() => _list = list);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = templateError(s, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(MountainTemplate t) async {
    setState(() => _busy = true);
    try {
      final whole = await widget.templates.get(t.id);
      if (mounted) Navigator.pop(context, whole);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = templateError(s, e);
      });
    }
  }

  Future<void> _delete(MountainTemplate t) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.f('emergency_delete_template', [t.name])),
        content: Text(s['mountains_template_delete']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s['cancel'])),
          FilledButton(
            key: const Key('mountains_template_delete'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s['delete']),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await _run(() => widget.templates.delete(t.id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(s['mountains_templates'])),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null) ...[
                Live(
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _run(() async {}),
                  child: Text(s['mountains_template_again']),
                ),
              ],
              if (_list == null && _error == null) const Center(child: CircularProgressIndicator()),
              if (_list?.isEmpty ?? false)
                Padding(padding: const EdgeInsets.all(16), child: Text(s['mountains_template_none'])),
              for (final t in _list ?? const <MountainTemplate>[])
                ListTile(
                  key: Key('mountains_template_${t.id}'),
                  leading: const Icon(Icons.bookmark_outline),
                  title: Text(t.name),
                  onTap: _busy ? null : () => _open(t),
                  trailing: IconButton(
                    key: Key('mountains_template_delete_${t.id}'),
                    tooltip: '${s['delete']}: ${t.name}',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy ? null : () => _delete(t),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

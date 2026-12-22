import 'package:flutter/material.dart';

import 'a11y.dart';
import 'api.dart';
import 'l10n.dart';
import 'settings.dart';
import 'teachers_page.dart' show plainAddress;

/// A teacher without a key asks for one: name, email and, if they like, a phone. The owner approves it in the
/// teachers list and the key comes by email (worker/src/index.ts, requestKey).
class KeyRequestPage extends StatefulWidget {
  final Settings settings;

  /// The server; tests pass their own.
  final Api? api;
  const KeyRequestPage({super.key, required this.settings, this.api});
  @override
  State<KeyRequestPage> createState() => _KeyRequestPageState();
}

class _KeyRequestPageState extends State<KeyRequestPage> {
  static final _phoneRe = RegExp(r'^\+?[0-9][0-9 ()-]{2,28}$');
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false, _done = false;
  String? _error;

  S get s => widget.settings.s;

  String get _phoneText => _phone.text.trim();
  bool get _ok =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 100 &&
      plainAddress(_email.text.trim()) &&
      (_phoneText.isEmpty || _phoneRe.hasMatch(_phoneText));

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.api ?? Api()).requestKey(
        _name.text.trim(),
        _email.text.trim(),
        phone: _phoneText.isEmpty ? null : _phoneText,
      );
      if (mounted) setState(() => _done = true);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = s.f('failed', [s[e.key]]));
    } on Exception {
      if (mounted) setState(() => _error = s.f('failed', [s['no_connection']]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {TextInputType? type, int? maxLength}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: type,
      maxLength: maxLength,
      autocorrect: false,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      onChanged: (_) => setState(() {}),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(s['key_request_title'])),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: _done
                ? [
                    Icon(Icons.mark_email_read_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(s['key_request_done'], textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => Navigator.pop(context), child: Text(s['close'])),
                  ]
                : [
                    Text(s['key_request_intro']),
                    const SizedBox(height: 16),
                    _field(_name, s['key_request_name'], type: TextInputType.name, maxLength: 100),
                    _field(_email, s['key_request_email'], type: TextInputType.emailAddress),
                    _field(_phone, s['key_request_phone'], type: TextInputType.phone),
                    Text(s['key_request_privacy'], style: Theme.of(context).textTheme.bodySmall),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Live(
                        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _ok && !_busy ? _send : null, child: Text(s['key_request_send'])),
                  ],
          ),
        ),
      ),
    ),
  );
}

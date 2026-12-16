import 'package:flutter/material.dart';

import '../l10n.dart';
import 'duel.dart';

/// The right answers for the teacher, on a phone or in another window, while the class looks at the big screen. The
/// code of the game is enough: the order of the places comes from it, so nothing is sent between the two.
class DuelAnswersPage extends StatefulWidget {
  final S s;
  final String lang;
  const DuelAnswersPage({super.key, required this.s, required this.lang});
  @override
  State<DuelAnswersPage> createState() => _DuelAnswersPageState();
}

class _DuelAnswersPageState extends State<DuelAnswersPage> {
  final _text = TextEditingController();
  bool _wrong = false;
  DuelMap? _map;
  DuelDeck? _deck;

  /// The places drawn so far, the first at number 1.
  final _items = <int>[];

  /// The number the big screen shows.
  int _at = 1;

  S get s => widget.s;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final code = DuelCode.parse(_text.text);
    if (code == null) {
      setState(() => _wrong = true);
      return;
    }
    FocusScope.of(context).unfocus();
    final map = await DuelMap.load(code.map, small: code.small);
    if (!mounted) return;
    setState(() {
      _map = map;
      _deck = DuelDeck(code.seed, map.asked.length);
      _items.clear();
      _at = 1;
    });
  }

  String _name(int number) {
    final deck = _deck!;
    while (_items.length < number) {
      if (_items.isNotEmpty) deck.next();
      _items.add(deck.item);
    }
    return _map!.asked[_items[number - 1]].name(widget.lang)!;
  }

  void _go(int step) => setState(() => _at = _at + step < 1 ? 1 : _at + step);

  Widget _enter() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(s['duel_answers_how']),
      const SizedBox(height: 16),
      TextField(
        key: const Key('duel_code_field'),
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 32, letterSpacing: 4),
        decoration: InputDecoration(
          labelText: s['duel_code'],
          border: const OutlineInputBorder(),
          errorText: _wrong ? s['duel_code_wrong'] : null,
        ),
        onChanged: (_) {
          if (_wrong) setState(() => _wrong = false);
        },
        onSubmitted: (_) => _open(),
      ),
      const SizedBox(height: 16),
      FilledButton(key: const Key('duel_code_open'), onPressed: _open, child: Text(s['duel_answers_show'])),
    ],
  );

  Widget _answers() {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                color: scheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text('№ $_at', key: const Key('duel_answer_number'), style: text.headlineSmall),
                      const SizedBox(height: 8),
                      Text(
                        _name(_at),
                        key: const Key('duel_answer'),
                        textAlign: TextAlign.center,
                        style: text.displaySmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(s['duel_answers_next'], style: text.titleSmall),
              for (var n = _at + 1; n <= _at + 6; n++)
                ListTile(
                  key: Key('duel_answer_$n'),
                  dense: true,
                  leading: Text('№ $n', style: text.bodyLarge),
                  title: Text(_name(n), style: text.bodyLarge),
                  onTap: () => setState(() => _at = n),
                ),
              const SizedBox(height: 8),
              Text(s['duel_answers_follow'], style: text.bodySmall),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              IconButton.outlined(
                key: const Key('duel_answer_back'),
                tooltip: s['duel_answers_back'],
                onPressed: _at > 1 ? () => _go(-1) : null,
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('duel_answer_next'),
                  onPressed: () => _go(1),
                  icon: const Icon(Icons.arrow_forward),
                  label: Padding(padding: const EdgeInsets.all(14), child: Text(s['next'])),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(s['duel_answers'])),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _deck == null ? _enter() : _answers(),
        ),
      ),
    ),
  );
}

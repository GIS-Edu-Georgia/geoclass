import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api.dart';

/// The link between the big screen and the teacher's phone, through the server (worker/src/duel.ts). Each side
/// leaves its latest message and waits for the other's. The server keeps them in memory only.
class DuelLink extends ChangeNotifier {
  final Api api;
  final String room;

  /// 'screen' or 'phone'.
  final String side;
  final void Function(Map<String, dynamic> message) onMessage;

  DuelLink({required this.api, required this.room, required this.side, required this.onMessage});

  static String newRoom() {
    final random = Random.secure();
    return base64Url.encode([for (var i = 0; i < 16; i++) random.nextInt(256)]).replaceAll('=', '');
  }

  /// What the QR code holds. Not at "/", which an installed Android app would open instead of the browser.
  static String url(String room) => '$publicUrl/duel#/duel/$room';

  /// With nobody on the other side for so long, the calls stop until this side has something to say.
  static const _idle = Duration(minutes: 10);
  static const _retry = Duration(seconds: 2);

  /// Whether the other side is there.
  bool peer = false;

  /// A translation key, null when all is well.
  String? error;

  String? _mine;
  bool _unsent = false, _sending = false, _listening = false, _closed = false;
  String? _seen;
  DateTime _alone = DateTime.now();

  /// Leaves this side's message; the same one again is not sent.
  void put(Map<String, dynamic> message) {
    final text = jsonEncode(message);
    if (text == _mine) return;
    _mine = text;
    _unsent = true;
    unawaited(_send());
    open();
  }

  /// Starts to listen, or goes on after a long time alone.
  void open() {
    _alone = DateTime.now();
    if (!_listening) unawaited(_listen());
  }

  void _status(bool peer, String? error) {
    if (_closed || (peer == this.peer && error == this.error)) return;
    this.peer = peer;
    this.error = error;
    notifyListeners();
  }

  /// One at a time, so that the latest message is the one that stays.
  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_unsent && !_closed) {
        _unsent = false;
        await api.request('POST', 'duel/$room/$side', jsonDecode(_mine!));
      }
    } catch (_) {
      // The listening side has the same trouble: it reports it, and sends again when it is over.
      _unsent = true;
    } finally {
      _sending = false;
    }
  }

  Future<void> _listen() async {
    _listening = true;
    while (!_closed && DateTime.now().difference(_alone) < _idle) {
      try {
        final seen = _seen;
        final got = await api.request('GET', 'duel/$room/$side${seen == null ? '' : '?seen=$seen'}');
        if (_closed) break;
        final there = got['peer'] == true;
        if (there) _alone = DateTime.now();
        if (_mine != null && got['mine'] != true) _unsent = true;
        if (_unsent) unawaited(_send());
        _status(there, null);
        final rev = got['rev'] as String?;
        if (rev != seen) {
          _seen = rev;
          if (got['value'] case final Map<String, dynamic> value) onMessage(value);
        }
      } on ApiError catch (e) {
        _status(false, e.status == 401 && e.key != 'key_expired' ? 'key_wrong' : e.key);
        // A wrong key doesn't get better by trying, and every try counts (AUTH_MAX_FAILURES in worker/src/index.ts).
        if (e.status == 401) break;
        await Future<void>.delayed(_retry);
      } catch (_) {
        _status(false, 'no_connection');
        await Future<void>.delayed(_retry);
      }
    }
    _listening = false;
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'connection.dart';
import 'models.dart';
import 'nicknames.dart';

const _productionUrl = 'https://geoclass.qgis.ge';
const _apiBase = String.fromEnvironment('API_BASE');

/// Where the app is reachable. On web that is the page's own origin.
String get publicUrl => _apiBase.isNotEmpty ? _apiBase : (kIsWeb ? Uri.base.origin : _productionUrl);

/// The server answered with an error. `key` is a translation key or error code.
class ApiError implements Exception {
  final int status;
  final String key;

  /// The whole answer: a refused move in Mystery Country brings the newest state with it.
  final Map<String, dynamic> data;
  ApiError(this.status, this.key, [this.data = const {}]);
  @override
  String toString() => key;
}

/// The server could not be reached at all.
class NoConnection implements Exception {}

class Polled {
  final SessionInfo session;
  final List<Map<String, dynamic>>? rows; // null when nothing changed
  Polled(this.session, this.rows);
}

class Api {
  final String? teacherKey;
  final http.Client _client;
  Api({this.teacherKey, http.Client? client}) : _client = client ?? http.Client();

  Future<Map<String, dynamic>> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$publicUrl/api/$path'));
    request.headers['Content-Type'] = 'application/json';
    if (teacherKey != null) request.headers['Authorization'] = 'Bearer $teacherKey';
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 15)),
      );
    } on TimeoutException {
      Connection.lost();
      throw NoConnection();
    } on http.ClientException {
      Connection.lost();
      throw NoConnection();
    }

    Map<String, dynamic> data = const {};
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      // Not the server's JSON: a Wi-Fi sign-in page or a proxy answered instead.
      if (response.statusCode < 400) {
        Connection.lost();
        throw NoConnection();
      }
    }
    Connection.reached();
    if (response.statusCode >= 400) {
      throw ApiError(response.statusCode, data['error'] as String? ?? 'internal', data);
    }
    return data;
  }

  /// A call with no method of its own here (the templates, lib/emergency/emergency.dart).
  Future<Map<String, dynamic>> request(String method, String path, [Object? body]) => _send(method, path, body);

  /// Sends bytes as they are (a photo), not JSON.
  Future<Map<String, dynamic>> sendBytes(String path, Uint8List bytes, String contentType) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$publicUrl/api/$path'),
            headers: {'Content-Type': contentType, if (teacherKey != null) 'Authorization': 'Bearer $teacherKey'},
            body: bytes,
          )
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      Connection.lost();
      throw NoConnection();
    } on http.ClientException {
      Connection.lost();
      throw NoConnection();
    }
    Map<String, dynamic> data = const {};
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      // Not the server's JSON: a Wi-Fi sign-in page or a proxy answered instead.
      if (response.statusCode < 400) {
        Connection.lost();
        throw NoConnection();
      }
    }
    Connection.reached();
    if (response.statusCode >= 400) throw ApiError(response.statusCode, data['error'] as String? ?? 'internal');
    return data;
  }

  // Student
  Future<Map<String, dynamic>> join(String token) => _send('POST', 'join', {'token': token});
  Future<Map<String, dynamic>> submit(Map<String, dynamic> submission) => _send('POST', 'submit', submission);

  /// Mystery Country: a move of [team], made when [n] moves had been seen. Sending it again with the same [moveId]
  /// doesn't make it twice. Returns the status and the settings after it, as join does.
  Future<Map<String, dynamic>> play(String token, int team, String moveId, int n, Map<String, dynamic> move) =>
      _send('POST', 'play', {'token': token, 'team': team, 'moveId': moveId, 'n': n, 'move': move});

  /// Deletes this device's answers in the session; returns how many there were.
  /// Sets this student's nickname in the session, or with null goes back to the one made from the id.
  Future<String?> setNickname(String token, String participantId, String? nickname) async =>
      (await _send('POST', 'nickname', {'token': token, 'participantId': participantId, 'nickname': nickname}))['nickname']
          as String?;

  Future<int> forget(String token, String participantId) async =>
      ((await _send('POST', 'forget', {'token': token, 'participantId': participantId}))['deleted'] as num).toInt();

  // Teacher
  Future<void> checkKey() => _send('GET', 'me');

  /// Who this key is: {role: 'owner' | 'teacher', name, expiresAt}.
  Future<Map<String, dynamic>> me() => _send('GET', 'me');

  // Owner only: teacher accounts.
  Future<List<Map<String, dynamic>>> teachers() async =>
      ((await _send('GET', 'teachers'))['teachers'] as List).cast<Map<String, dynamic>>();

  /// A new teacher with a key valid for [amount] days, months or years ([unit]). The key is given only this once.
  Future<(Map<String, dynamic>, String)> createTeacher(String name, int amount, String unit, {String? email}) async {
    final data = await _send('POST', 'teachers', {'name': name, 'amount': amount, 'unit': unit, 'email': ?email});
    return (data['teacher'] as Map<String, dynamic>, data['key'] as String);
  }

  Future<void> updateTeacher(String id, Map<String, dynamic> changes) => _send('PATCH', 'teachers/$id', changes);

  /// A teacher without a key asks for one (no key needed). The owner approves it in the teachers list.
  Future<void> requestKey(String name, String email, {String? phone}) =>
      _send('POST', 'key-requests', {'name': name, 'email': email, 'phone': ?phone});

  /// The waiting key requests. Owner only.
  Future<List<KeyRequest>> keyRequests() async {
    final data = await _send('GET', 'key-requests');
    return [for (final r in data['requests'] as List) KeyRequest.fromJson(r as Map<String, dynamic>)];
  }

  /// Makes the teacher from a request and mails them the key (worker/src/index.ts, approveKeyRequest). Owner only.
  Future<void> approveKeyRequest(String id, int amount, String unit) =>
      _send('POST', 'key-requests/$id/approve', {'amount': amount, 'unit': unit});

  /// Deletes a request; nobody is mailed. Owner only.
  Future<void> refuseKeyRequest(String id) => _send('DELETE', 'key-requests/$id');

  /// The server mails a teacher their new [key] (it checks the key is theirs) or, without one, their key's end date,
  /// from GIS GEORGIA's Gmail (worker/src/mail.ts). Owner only.
  Future<void> mailTeacher(String id, String to, {String? key}) =>
      _send('POST', 'teachers/$id/mail', {'to': to, 'key': ?key});

  /// The owner's resource page: this account's Cloudflare usage against the free limits (worker/src/usage.ts).
  Future<Map<String, dynamic>> usage({bool fresh = false}) => _send('GET', fresh ? 'usage?fresh=1' : 'usage');

  /// The owner's usage statistics for the last [days] days, or all time when null (worker/src/stats.ts).
  Future<Map<String, dynamic>> stats({int? days}) => _send('GET', 'stats?days=${days ?? 'all'}');

  Future<List<SessionInfo>> sessions() async {
    final data = await _send('GET', 'sessions');
    return [for (final s in data['sessions'] as List) SessionInfo.fromJson(s as Map<String, dynamic>)];
  }

  Future<(SessionInfo, String)> createSession(
    String name,
    String game, {
    List<CoordTask>? tasks,
    List<Map<String, dynamic>>? evidence,
    Map<String, dynamic>? cards,
    List<Map<String, dynamic>>? plates,
    Map<String, dynamic>? puzzle,
    Map<String, dynamic>? layout,
    String? answers, // evidence and cards: 'online' (checked on the server, the default) or 'offline'
    Map<String, dynamic>? fields, // a game module's settings (lib/games), sent as they are
  }) async {
    final data = await _send('POST', 'sessions', {
      'name': name,
      'game': game,
      'tasks': ?(evidence ?? tasks?.map((t) => t.toJson()).toList()),
      'cards': ?cards,
      'plates': ?(plates == null ? null : {'deck': plates}),
      'puzzle': ?puzzle,
      'layout': ?layout,
      'answers': ?answers,
      ...?fields,
    });
    return (SessionInfo.fromJson(data['session'] as Map<String, dynamic>), data['token'] as String);
  }

  Future<void> updateSession(String id, Map<String, dynamic> changes) => _send('PATCH', 'sessions/$id', changes);
  Future<void> deleteSession(String id) => _send('DELETE', 'sessions/$id');

  /// Deletes these sessions at once, except any that aren't this teacher's; returns how many there were.
  Future<int> deleteSessions(List<String> ids) async =>
      ((await _send('POST', 'sessions/delete', {'ids': ids}))['deleted'] as num).toInt();
  Future<void> resetResponses(String id) => _send('DELETE', 'sessions/$id/responses');
  Future<void> setTimer(String id, {required int seconds, List<double>? center, double? zoom}) => _send('POST', 'sessions/$id/timer', {
        'seconds': seconds,
        'center': ?center,
        'zoom': ?zoom,
      });
  /// The plates game: moves everyone to a plate (the deck's length is the end) and shows or hides its answer.
  Future<SessionInfo> setPlate(String id, {required int at, required bool revealed}) async {
    final data = await _send('POST', 'sessions/$id/plate', {'at': at, 'revealed': revealed});
    return SessionInfo.fromJson(data['session'] as Map<String, dynamic>);
  }

  /// Mystery Country: the teacher's move, as [play].
  Future<SessionInfo> playAsTeacher(String id, String moveId, int n, Map<String, dynamic> move) async {
    final data = await _send('POST', 'sessions/$id/play', {'moveId': moveId, 'n': n, 'move': move});
    return SessionInfo.fromJson(data['session'] as Map<String, dynamic>);
  }

  /// The travel game: sends the presentation assignment (lib/travel/assignment.dart), or changes the one sent.
  Future<void> setAssignment(String id, Map<String, dynamic> assignment) => _send('POST', 'sessions/$id/assignment', assignment);
  Future<void> deleteAssignment(String id) => _send('DELETE', 'sessions/$id/assignment');

  Future<String> newToken(String id) async => (await _send('POST', 'sessions/$id/token'))['token'] as String;

  Future<Polled> poll(String id, int? rev) async {
    final data = await _send('GET', 'sessions/$id/responses${rev == null ? '' : '?rev=$rev'}');
    final session = SessionInfo.fromJson(data['session'] as Map<String, dynamic>);
    if (data['changed'] != true) return Polled(session, null);
    final rows = (data['responses'] as List).cast<Map<String, dynamic>>();
    rememberNicknames(
      (data['nicknames'] as Map<String, dynamic>? ?? const {}).cast<String, String>(),
      forIds: rows.map((r) => r['participantId'] as String),
    );
    return Polled(session, rows);
  }

  Future<void> setHidden(String responseId, bool hidden) => _send('PATCH', 'responses/$responseId', {'hidden': hidden});
  Future<void> setAccepted(String responseId, bool accepted) =>
      _send('PATCH', 'responses/$responseId', {'accepted': accepted});
  Future<void> deleteResponse(String responseId) => _send('DELETE', 'responses/$responseId');

  Future<Map<String, dynamic>> backup({String? sessionId}) =>
      _send('GET', 'backup${sessionId == null ? '' : '?session=$sessionId'}');
  Future<void> restore(Map<String, dynamic> file) => _send('POST', 'restore', file);
}

/// A teacher's request for a key, waiting for the owner.
class KeyRequest {
  final String id, name, email;
  final String? phone;
  final int createdAt;
  const KeyRequest(this.id, this.name, this.email, this.phone, this.createdAt);

  factory KeyRequest.fromJson(Map<String, dynamic> j) =>
      KeyRequest(j['id'] as String, j['name'] as String, j['email'] as String, j['phone'] as String?, j['createdAt'] as int);
}

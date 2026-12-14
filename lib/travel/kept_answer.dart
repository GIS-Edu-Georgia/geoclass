import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The student's own travel answer, kept on the device so the page still shows it after it is opened again.
class KeptAnswer {
  final String place, country, reason, transport, company;
  final double lat, lon;

  /// False while it waits in the queue for a connection.
  final bool sent;

  /// The answer the server still has while a change to it waits: it comes back if the change is refused.
  final KeptAnswer? previous;

  const KeptAnswer({
    required this.place,
    required this.country,
    required this.reason,
    required this.transport,
    required this.company,
    required this.lat,
    required this.lon,
    this.sent = false,
    this.previous,
  });

  KeptAnswer get asSent => KeptAnswer(
    place: place,
    country: country,
    reason: reason,
    transport: transport,
    company: company,
    lat: lat,
    lon: lon,
    sent: true,
  );

  Map<String, dynamic> toJson() => {
    'place': place,
    'country': country,
    'reason': reason,
    'transport': transport,
    'company': company,
    'lat': lat,
    'lon': lon,
    'sent': sent,
    'previous': previous?.toJson(),
  };

  factory KeptAnswer.fromJson(Map<String, dynamic> j) => KeptAnswer(
    place: j['place'] as String,
    country: j['country'] as String,
    reason: j['reason'] as String,
    transport: j['transport'] as String,
    company: j['company'] as String,
    lat: (j['lat'] as num).toDouble(),
    lon: (j['lon'] as num).toDouble(),
    sent: j['sent'] as bool,
    previous: j['previous'] == null ? null : KeptAnswer.fromJson(j['previous'] as Map<String, dynamic>),
  );

  // Ends with the token, so starting over (forgetSessionOnDevice) removes it with the rest of the session.
  static String _key(String token) => 'travel_$token';

  /// Null if nothing is kept, or if the teacher has cleared the answers since ([resetAt] changed).
  static Future<KeptAnswer?> load(String token, int resetAt) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(token));
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return data['resetAt'] == resetAt ? KeptAnswer.fromJson(data['answer'] as Map<String, dynamic>) : null;
    } on Object {
      return null; // a damaged save: the form starts again, and the server still has the answer
    }
  }

  static Future<void> save(String token, int resetAt, KeptAnswer? answer) async {
    final prefs = await SharedPreferences.getInstance();
    answer == null
        ? await prefs.remove(_key(token))
        : await prefs.setString(_key(token), jsonEncode({'resetAt': resetAt, 'answer': answer.toJson()}));
  }
}

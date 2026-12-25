import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../settings.dart';
import '../turning/turning_session_page.dart';
import '../zones/zones_play.dart';
import '../zones/zones_setup_page.dart';
import 'game.dart';

/// Which zone is it, as a contest on phones; on one screen it opens from the create page without a session
/// (sessions/create_session_page.dart).
class ZonesGame extends GameModule {
  const ZonesGame();

  @override
  String get id => 'zones';
  @override
  IconData get icon => Icons.forest;
  @override
  bool get timed => true;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) => Navigator.of(
    context,
  ).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => ZonesSetupPage(s: s, contest: true)));

  /// The clock and the leaderboard are the same as for the turned games.
  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      TurningSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => ZonesPlay(ctx: ctx);
}

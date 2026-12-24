import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../settings.dart';
import '../turning/turning_play.dart';
import '../turning/turning_session_page.dart';
import '../turning/turning_setup_page.dart';
import 'game.dart';

/// Name carousel as a contest on phones; on one screen it opens from the create page without a session
/// (sessions/create_session_page.dart).
class TurningGame extends GameModule {
  const TurningGame();

  /// Round map, or else Name carousel.
  bool get rings => false;

  @override
  String get id => 'turning';
  @override
  IconData get icon => Icons.sync;
  @override
  bool get timed => true;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) =>
      Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => TurningSetupPage(s: s, rings: rings, contest: true),
        ),
      );

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      TurningSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => TurningPlay(ctx: ctx, rings: rings);
}

/// Round map, the same way.
class RingsGameModule extends TurningGame {
  const RingsGameModule();
  @override
  bool get rings => true;
  @override
  String get id => 'rings';
  @override
  IconData get icon => Icons.track_changes;
}

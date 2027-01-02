import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../settings.dart';
import '../spin/spin_play.dart';
import '../spin/spin_session_page.dart';
import '../spin/spin_setup_page.dart';
import 'game.dart';

/// How fast the Earth's rotation carries a place, on the globe.
class SpinGame extends GameModule {
  const SpinGame();

  @override
  String get id => 'spin';
  @override
  IconData get icon => Icons.threesixty;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) =>
      Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => SpinSetupPage(s: s)));

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      SpinSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => SpinPlay(ctx: ctx);
}

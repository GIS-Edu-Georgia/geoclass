import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../mystery/mystery_play.dart';
import '../mystery/mystery_session_page.dart';
import '../mystery/mystery_setup_page.dart';
import '../settings.dart';
import 'game.dart';

/// Mystery Country with a phone for each team. The one-screen way opens from the create page without a session
/// (sessions/create_session_page.dart). Nothing comes as an answer here: the server keeps the game itself.
class MysteryGame extends GameModule {
  const MysteryGame();

  @override
  String get id => 'mystery';
  @override
  IconData get icon => Icons.question_mark;
  @override
  bool get hasSetup => true;
  @override
  bool get nicknames => false;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) => Navigator.of(
    context,
  ).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => MysterySetupPage(s: s, screen: false)));

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      MysterySessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => MysteryPlay(ctx: ctx);

  // The points and the cards stay on the screen during a pause, and the phone goes on by itself after it.
  @override
  Widget playStopped(PlayContext ctx, String status) => MysteryPlay(ctx: ctx, status: status);
}

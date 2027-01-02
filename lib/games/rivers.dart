import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../rivers/build_play.dart';
import '../rivers/drop_play.dart';
import '../rivers/rivers_play.dart';
import '../rivers/rivers_session_page.dart';
import '../rivers/rivers_setup_page.dart';
import '../settings.dart';
import 'game.dart';

/// The river system on the relief map of Georgia: sources, mouths, tributaries, main rivers and the divide to find,
/// a drop of water to follow to the sea, or a system to put together.
class RiversGame extends GameModule {
  const RiversGame();

  @override
  String get id => 'rivers';
  @override
  IconData get icon => Icons.water;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) =>
      Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => RiversSetupPage(s: s)));

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      RiversSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => switch (ctx.settings['mode']) {
    'drop' => DropPlay(ctx: ctx),
    'build' => BuildPlay(ctx: ctx),
    _ => RiversPlay(ctx: ctx),
  };
}

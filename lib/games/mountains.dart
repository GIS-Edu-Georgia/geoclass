import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../mountains/mountains_play.dart';
import '../mountains/mountains_session_page.dart';
import '../mountains/mountains_setup_page.dart';
import '../settings.dart';
import 'game.dart';

/// Mountains of Georgia: names put to their places on a map without names, or summits, glaciers and ranges shown and named
/// from memory.
class MountainsGame extends GameModule {
  const MountainsGame();

  @override
  String get id => 'mountains';
  @override
  IconData get icon => Icons.landscape;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) =>
      Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => MountainsSetupPage(s: s, lang: lang),
        ),
      );

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      MountainsSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => MountainsPlay(ctx: ctx);
}

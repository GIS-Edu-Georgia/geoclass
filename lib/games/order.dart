import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../order/order_play.dart';
import '../order/order_session_page.dart';
import '../order/order_setup_page.dart';
import '../settings.dart';
import 'game.dart';

/// Put in order: a few countries, regions or municipalities, sorted by where they lie. This module is the phones
/// mode; the big-screen mode opens from the create page without a session (sessions/create_session_page.dart).
class OrderGame extends GameModule {
  const OrderGame();

  @override
  String get id => 'order';
  @override
  IconData get icon => Icons.swap_vert;
  @override
  bool get hasSetup => true;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) =>
      Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => OrderSetupPage(s: s, lang: lang, screen: false),
        ),
      );

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      OrderSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => OrderPlay(ctx: ctx);
}

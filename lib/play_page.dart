import 'package:flutter/material.dart';

import 'games/registry.dart';
import 'l10n.dart';
import 'privacy_info.dart';
import 'settings.dart';
import 'settings_page.dart';
import 'turning/turning_setup_page.dart';
import 'zones/zones_setup_page.dart';

/// The one-screen games for a visitor with neither a teacher's key nor a session: `geoclass.qgis.ge/play`.
/// Nothing is sent or stored, as when a teacher opens them from the create page.
class PlayPage extends StatelessWidget {
  final Settings settings;
  const PlayPage({super.key, required this.settings});

  Widget _page(String game, S s) => switch (game) {
    'zones' => ZonesSetupPage(s: s),
    _ => TurningSetupPage(s: s, rings: game == 'rings'),
  };

  Widget _card(BuildContext context, String game, S s) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('play_$game'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _page(game, s))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(gameModule(game)!.icon, size: 36, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text(s['game_$game'], style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(s['play_$game'], style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final s = settings.s;
      return Scaffold(
        appBar: AppBar(
          title: Text(s['app_title']),
          actions: [
            PrivacyInfoButton(s: s),
            IconButton(
              tooltip: s['settings'],
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(settings: settings, teacherTools: false))),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(s['play_title'], style: Theme.of(context).textTheme.headlineSmall),
                    ),
                    const SizedBox(height: 8),
                    Text(s['play_intro']),
                    const SizedBox(height: 16),
                    for (final game in const ['turning', 'rings', 'zones']) ...[
                      _card(context, game, s),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';
import 'map_credit.dart';
import 'state_border.dart';

/// Where the maps and the boundaries come from, and what they are not: a legal definition.
class MapDataPage extends StatelessWidget {
  final S s;
  const MapDataPage({super.key, required this.s});

  static const paragraphs = [
    'mapdata_osm',
    'mapdata_border',
    'mapdata_erm',
    'mapdata_units',
    'mapdata_aim',
    'mapdata_licence',
  ];

  /// The sources in use now, with the page of each.
  static const sources = {
    'mapdata_src_osm': osmCopyright,
    'mapdata_src_erm': ermLicence,
    'mapdata_src_topo': 'https://opentopomap.org/about',
    'mapdata_src_ne': 'https://www.naturalearthdata.com/about/terms-of-use/',
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s['mapdata_short'])),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(s['mapdata_title'], style: text.headlineSmall),
                const SizedBox(height: 16),
                _OccupiedCard(s),
                const SizedBox(height: 20),
                for (final p in paragraphs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(s[p], style: text.bodyLarge),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(ermStatement, style: text.bodySmall),
                ),
                const Divider(),
                Text(s['mapdata_sources'], style: text.titleMedium),
                for (final MapEntry(:key, :value) in sources.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s[key]),
                    subtitle: Text(value.replaceFirst('https://', '')),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => launchUrl(Uri.parse(value)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the law of Georgia says about the occupied territories, apart from the outlines on the map.
class _OccupiedCard extends StatelessWidget {
  final S s;
  const _OccupiedCard(this.s);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: const Key('occupied_territories'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(s['occupied_title'], style: theme.textTheme.titleMedium),
            ),
            for (final p in const ['occupied_maps', 'occupied_law', 'occupied_outlines'])
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(s[p], style: theme.textTheme.bodyLarge),
              ),
            const SizedBox(height: 8),
            MergeSemantics(
              child: Semantics(
                link: true,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s['occupied_link'],
                    style: TextStyle(
                      color: colors.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: colors.primary,
                    ),
                  ),
                  subtitle: Text(s['occupied_article']),
                  trailing: Icon(Icons.open_in_new, size: 18, color: colors.primary),
                  onTap: () => launchUrl(Uri.parse('https://matsne.gov.ge/${s.lang}/document/view/19132')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

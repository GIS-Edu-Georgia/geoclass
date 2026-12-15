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

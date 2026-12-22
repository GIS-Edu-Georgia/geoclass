import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// One source of a map and the page its licence asks to link to.
typedef Credit = ({String text, String url});

const osmCopyright = 'https://www.openstreetmap.org/copyright';

const Credit osmCredit = (text: '© OpenStreetMap contributors', url: osmCopyright);

/// The wording OpenTopoMap asks for: the data (OpenStreetMap and the SRTM heights) apart from the map style.
const topoCredits = <Credit>[
  (text: 'Map data: © OpenStreetMap contributors, SRTM', url: osmCopyright),
  (text: 'Map style: © OpenTopoMap (CC-BY-SA)', url: 'https://opentopomap.org/about'),
];

/// The colour plates mix both sources. Always the two together: one alone would hint at what the plate hides.
const plateCredits = <Credit>[
  (text: 'Outlines: © OpenStreetMap contributors', url: osmCopyright),
  (text: 'Natural Earth', url: 'https://www.naturalearthdata.com/about/terms-of-use/'),
];

/// The credits of a map or a drawing, each a link to its source. Wraps on narrow screens.
class MapCredit extends StatelessWidget {
  final List<Credit> credits;
  final WrapAlignment alignment;
  final Color? color;
  const MapCredit(this.credits, {super.key, this.alignment = WrapAlignment.center, this.color});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: color);
    return Wrap(
      alignment: alignment,
      spacing: 8,
      children: [
        for (final c in credits)
          // A node of its own: else a page with no other button becomes one big link to the source.
          Semantics(
            container: true,
            link: true,
            child: InkWell(
              onTap: () => launchUrl(Uri.parse(c.url)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  c.text,
                  style: style?.copyWith(decoration: TextDecoration.underline, decorationColor: style.color),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

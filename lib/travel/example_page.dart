import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../l10n.dart';

/// The filled example presentation about Lisbon, only to look at. Its files are in web/presentation, made by
/// tool/presentation/build.js, and come from the site so they don't make the Android app bigger.
class ExamplePage extends StatelessWidget {
  final S s;
  const ExamplePage({super.key, required this.s});

  static const slides = 11;

  @override
  Widget build(BuildContext context) {
    final lang = s.lang == 'en' ? 'en' : 'ka';
    return Scaffold(
      appBar: AppBar(title: Text(s['example_button'])),
      body: SafeArea(
        top: false,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: slides + 1,
          itemBuilder: (context, i) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: i == 0
                    ? SizedBox(width: double.infinity, child: _intro(context, lang))
                    : _slide(context, lang, i),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _intro(BuildContext context, String lang) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(s['example_title'], style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      Text(s['example_about']),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        key: const Key('example_download'),
        onPressed: () => launchUrl(
          Uri.parse('$publicUrl/presentation/GeoClass_Example_${lang.toUpperCase()}.pptx'),
          mode: LaunchMode.externalApplication,
        ),
        icon: const Icon(Icons.file_download),
        label: Text(s['example_download']),
      ),
    ],
  );

  Widget _slide(BuildContext context, String lang, int n) => AspectRatio(
    aspectRatio: 16 / 9,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: () => showDialog<void>(context: context, builder: (ctx) => _large(ctx, lang, n)),
          child: _picture(lang, n),
        ),
      ),
    ),
  );

  Widget _picture(String lang, int n) => Image.network(
    '$publicUrl/presentation/$lang/$n.jpg',
    semanticLabel: s.f('example_slide', [n, slides]),
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(s['example_offline'], textAlign: TextAlign.center),
      ),
    ),
  );

  /// One slide over the whole screen, to zoom into on a phone.
  Widget _large(BuildContext context, String lang, int n) => Dialog.fullscreen(
    child: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(maxScale: 5, child: Center(child: _picture(lang, n))),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton.filledTonal(
            onPressed: () => Navigator.pop(context),
            tooltip: s['close'],
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    ),
  );
}

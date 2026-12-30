import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_version.dart';
import 'l10n.dart';
import 'reload_io.dart' if (dart.library.js_interop) 'reload_web.dart';
import 'update.dart';

final playUrl = Uri.parse('https://play.google.com/store/apps/details?id=ge.qgis.geoclass');

/// Whether anyone can install the app from Play. In closed testing the page above opens for testers only, so the
/// site's first page doesn't lead there. Turn this on when Google has let the app into production.
const playReleased = false;

/// Settings → Updating the app: this version, and how to get the newest one in a browser and from Play.
class UpdatePage extends StatefulWidget {
  final S s;

  /// These stand in for kIsWeb, [newerVersion] and [reloadPage] in tests.
  final bool? web;
  final Future<String?> Function()? check;
  final VoidCallback? refresh;
  const UpdatePage({super.key, required this.s, this.web, this.check, this.refresh});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  String? _newer;

  S get s => widget.s;
  bool get _web => widget.web ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    if (_web) {
      (widget.check ?? newerVersion)().then((v) {
        if (mounted) setState(() => _newer = v);
      });
    }
  }

  Widget _where(IconData icon, String title, List<String> steps) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s[title], style: Theme.of(context).textTheme.titleMedium),
              for (final k in steps) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s[k])),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final browser = [
      _where(Icons.computer, 'update_computer', ['update_computer_1', 'update_computer_2', 'update_computer_3']),
      _where(Icons.phone_android, 'update_phone', ['update_phone_1', 'update_phone_2']),
    ];
    final play = _where(Icons.shop_outlined, 'update_android', ['update_android_1', 'update_android_2']);
    return Scaffold(
      appBar: AppBar(title: Text(s['update_title'])),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.f('update_version', [appVersion.split('+').first]), style: text.titleLarge),
                if (_newer case final v?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(s.f('update_newer', [v]), style: TextStyle(color: scheme.primary)),
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _web
                      ? FilledButton.icon(
                          key: const Key('update_now'),
                          onPressed: widget.refresh ?? reloadPage,
                          icon: const Icon(Icons.refresh),
                          label: Text(s['update_now']),
                        )
                      : FilledButton.icon(
                          key: const Key('update_play'),
                          onPressed: () => launchUrl(playUrl, mode: LaunchMode.externalApplication),
                          icon: const Icon(Icons.open_in_new),
                          label: Text(s['update_play']),
                        ),
                ),
                const SizedBox(height: 24),
                // What this reader uses comes first.
                if (_web) ...[...browser, play] else ...[play, ...browser],
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s['update_warn'], style: text.titleMedium),
                        const SizedBox(height: 8),
                        Text(s['update_warn_game']),
                        const SizedBox(height: 8),
                        Text(s['update_warn_data']),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

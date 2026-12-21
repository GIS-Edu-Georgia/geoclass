import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api.dart' show publicUrl;
import 'app_version.dart';
import 'l10n.dart';
import 'reload_io.dart' if (dart.library.js_interop) 'reload_web.dart';

/// How often an open page asks the site for its version.
const updateCheckEvery = Duration(minutes: 30);

/// Coming back to the tab asks too, but not more often than this.
const _backAfter = Duration(minutes: 5);

/// Whether version [a], such as `1.5.1+18`, is later than [than].
bool isNewer(String a, {required String than}) {
  List<int>? numbers(String v) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)\+(\d+)$').firstMatch(v);
    return m == null ? null : [for (var i = 1; i <= 4; i++) int.parse(m[i]!)];
  }

  final x = numbers(a), y = numbers(than);
  if (x == null || y == null) return false;
  for (var i = 0; i < 4; i++) {
    if (x[i] != y[i]) return x[i] > y[i];
  }
  return false;
}

/// The site's version if it is later than this app's, such as `1.6.0`; null if not, or if the site can't say.
Future<String?> newerVersion({http.Client? client, String current = appVersion}) async {
  final c = client ?? http.Client();
  try {
    // Written by the Flutter build. Without a query: the service worker would keep a copy for each.
    final res = await c.get(Uri.parse('$publicUrl/version.json')).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final site = jsonDecode(res.body) as Map<String, dynamic>;
    final version = site['version'] as String;
    return isNewer('$version+${site['build_number']}', than: current) ? version : null;
  } on Object {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// Under the home page on the site: says that a new version is out, with a button that loads the page again. Never by
/// itself, and not over a game or a session: those pages lie on top of the home page.
class UpdateNotice extends StatefulWidget {
  final S s;
  final Widget child;

  /// These stand in for kIsWeb, [newerVersion] and [reloadPage] in tests.
  final bool? web;
  final Future<String?> Function()? check;
  final VoidCallback? refresh;
  const UpdateNotice({super.key, required this.s, required this.child, this.web, this.check, this.refresh});

  @override
  State<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<UpdateNotice> {
  Timer? _timer, _wait;
  AppLifecycleListener? _life;
  bool _newer = false;

  @override
  void initState() {
    super.initState();
    // Play shows the Android app's new version later than the site has it, so only the site asks.
    if (!(widget.web ?? kIsWeb)) return;
    _timer = Timer.periodic(updateCheckEvery, (_) => _check());
    _life = AppLifecycleListener(
      onResume: () {
        if (_wait?.isActive != true) _check();
      },
    );
    _check();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _wait?.cancel();
    _life?.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_newer) return;
    _wait?.cancel();
    _wait = Timer(_backAfter, () {});
    final version = await (widget.check ?? newerVersion)();
    if (version != null && mounted) setState(() => _newer = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        // As in ConnectionBar: the bar takes the bottom safe area, and the page keeps its place in the tree.
        Expanded(
          child: MediaQuery.removePadding(context: context, removeBottom: _newer, child: widget.child),
        ),
        if (_newer)
          Material(
            key: const Key('update_notice'),
            color: scheme.primaryContainer,
            child: MediaQuery.withClampedTextScaling(
              // It must not cover the game.
              maxScaleFactor: 1.3,
              child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.system_update_alt, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(s['update_out'], style: TextStyle(color: scheme.onPrimaryContainer)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('update_refresh'),
                      onPressed: widget.refresh ?? reloadPage,
                      child: Text(s['refresh']),
                    ),
                  ],
                ),
              ),
            )),
          ),
      ],
    );
  }
}

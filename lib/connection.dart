import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api.dart' show publicUrl;
import 'l10n.dart';

/// Whether the server answered the last request (lib/api.dart, lib/terrain/dem_loader.dart). Any answer counts,
/// an error too; only no answer at all (no network, a timeout) is a lost connection.
class Connection {
  static final online = ValueNotifier<bool>(true);
  static void reached() => online.value = true;
  static void lost() => online.value = false;
}

/// Asks the server's health check whether it can be reached.
Future<bool> serverReachable() async {
  try {
    final res = await http.get(Uri.parse('$publicUrl/api/health')).timeout(const Duration(seconds: 8));
    return res.statusCode < 500;
  } on Object {
    return false;
  }
}

/// Under every screen while the server can't be reached: says so, asks to connect, and checks again every 10
/// seconds and on the button.
class ConnectionBar extends StatefulWidget {
  final S s;
  final Widget child;

  /// Stands in for [serverReachable] in tests.
  final Future<bool> Function()? check;
  const ConnectionBar({super.key, required this.s, required this.child, this.check});

  @override
  State<ConnectionBar> createState() => _ConnectionBarState();
}

class _ConnectionBarState extends State<ConnectionBar> {
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    Connection.online.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    Connection.online.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  void _changed() {
    if (Connection.online.value) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 10), (_) => _check());
    }
    if (mounted) setState(() {});
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    if (mounted) setState(() {});
    final ok = await (widget.check ?? serverReachable)();
    _checking = false;
    if (ok) {
      Connection.reached();
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // On a phone the whole message took a quarter of the screen, over the game.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    // With the keyboard open the bar would sit under it, and the page would shrink by both: it waits.
    final show = !Connection.online.value && MediaQuery.viewInsetsOf(context).bottom == 0;
    return Column(
      children: [
        // The bar takes the bottom safe area, so the page doesn't pad for it again.
        Expanded(
          // Always wrapped, so the page's place in the tree doesn't move when the bar comes or goes.
          child: MediaQuery.removePadding(context: context, removeBottom: show, child: widget.child),
        ),
        if (show)
          Material(
            key: const Key('connection_bar'),
            color: scheme.errorContainer,
            child: MediaQuery.withClampedTextScaling(
              // It must not cover the game.
              maxScaleFactor: 1.3,
              child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                child: Row(
                  children: [
                    Icon(Icons.wifi_off, color: scheme.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s[narrow ? 'connection_lost_short' : 'connection_lost'],
                        style: (narrow ? text.bodySmall : text.bodyMedium)?.copyWith(color: scheme.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      key: const Key('connection_retry'),
                      onPressed: _checking ? null : _check,
                      child: Text(s['retry']),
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

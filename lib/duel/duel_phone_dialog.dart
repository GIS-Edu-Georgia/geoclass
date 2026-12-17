import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../l10n.dart';
import 'duel_link.dart';

/// The QR code for the teacher's phone, on the big screen. It closes by itself once the phone is there.
class DuelPhoneDialog extends StatefulWidget {
  final S s;
  final DuelLink link;
  const DuelPhoneDialog({super.key, required this.s, required this.link});
  @override
  State<DuelPhoneDialog> createState() => _DuelPhoneDialogState();
}

class _DuelPhoneDialogState extends State<DuelPhoneDialog> {
  /// Opened again with the phone already there (to connect another): it stays.
  late bool _was;

  @override
  void initState() {
    super.initState();
    _was = widget.link.peer;
    widget.link.addListener(_changed);
  }

  @override
  void dispose() {
    widget.link.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (widget.link.peer && !_was) {
      _was = true;
      Navigator.of(context).pop();
    } else {
      setState(() => _was = widget.link.peer);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final screen = MediaQuery.sizeOf(context);
    final side = (screen.shortestSide - 260).clamp(180.0, 420.0);
    final error = widget.link.error;
    return AlertDialog(
      scrollable: true,
      title: Text(s['duel_phone']),
      content: SizedBox(
        width: side < 320 ? 320 : side,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // White in both themes: phones read dark-on-light best.
            SizedBox.square(
              dimension: side,
              child: QrImageView(
                key: const Key('duel_qr'),
                data: DuelLink.url(widget.link.room),
                backgroundColor: Colors.white,
                padding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 12),
            Text(s['duel_phone_how'], textAlign: TextAlign.center),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                s[error],
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s['close']))],
    );
  }
}

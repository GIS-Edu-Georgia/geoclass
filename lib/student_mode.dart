import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/scanner.dart';

import 'api.dart';
import 'l10n.dart';
import 'main.dart' show joinToken;
import 'settings.dart';
import 'student_page.dart';

/// What a scanned or pasted text says: the session token, or why it is not one.
sealed class JoinInput {
  const JoinInput();
}

class JoinSession extends JoinInput {
  final String token;
  const JoinSession(this.token);
}

/// Not a session: [reason] is a translation key.
class JoinRejected extends JoinInput {
  final String reason;
  const JoinRejected(this.reason);
}

/// Tokens are 32 random bytes in base64url (43 characters); a little room either way.
final _bareToken = RegExp(r'^[A-Za-z0-9_-]{20,64}$');

/// Reads the link of a session's QR code (`https://geoclass.qgis.ge/#/join/<token>`), the same link as text, the
/// `#/join/<token>` part, or the token alone. A link to any other site is refused, even with a `#/join/` in it: the
/// app only opens sessions of its own server.
JoinInput parseJoinInput(String raw, {String? server}) {
  final text = raw.trim();
  if (text.isEmpty) return const JoinRejected('join_empty');
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(text)) {
    final uri = Uri.tryParse(text);
    final home = Uri.parse(server ?? publicUrl);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http') || uri.host.isEmpty) {
      return const JoinRejected('join_not_session');
    }
    if (uri.host.toLowerCase() != home.host.toLowerCase() || (uri.hasPort && uri.port != home.port)) {
      return const JoinRejected('join_other_site');
    }
    final token = joinToken(text);
    return token == null ? const JoinRejected('join_not_session') : JoinSession(token);
  }
  final route = text.startsWith('#') ? '/$text' : text;
  final token = joinToken(route) ?? (_bareToken.hasMatch(text) ? text : null);
  return token == null ? const JoinRejected('join_not_session') : JoinSession(token);
}

/// The in-app scanner is for the phone apps; on the web a student opens the link itself, or scans with the camera app.
bool get scannerAvailable =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// The session page, in place of the page that found the token. The name is what the web shows after the `#`, as in
/// the teacher's link.
Route<void> _sessionRoute(Settings settings, String token) => MaterialPageRoute(
  settings: RouteSettings(name: '/join/$token'),
  builder: (_) => StudentPage(settings: settings, token: token),
);

/// Students' first screen: scan the teacher's QR code, or paste the link. No account, no key.
class StudentModePage extends StatefulWidget {
  final Settings settings;

  /// Tests replace the camera; see [ScanPage.camera].
  final ScanCameraBuilder? camera;
  const StudentModePage({super.key, required this.settings, this.camera});
  @override
  State<StudentModePage> createState() => _StudentModePageState();
}

class _StudentModePageState extends State<StudentModePage> {
  final _link = TextEditingController();
  String? _error;

  S get s => widget.settings.s;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _open() {
    switch (parseJoinInput(_link.text)) {
      case JoinSession(:final token):
        setState(() => _error = null);
        Navigator.of(context).push(_sessionRoute(widget.settings, token));
      case JoinRejected(:final reason):
        setState(() => _error = reason);
    }
  }

  void _scan() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ScanPage(settings: widget.settings, camera: widget.camera),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s['student_mode_title'])),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  s[scannerAvailable ? 'student_mode_intro' : 'student_mode_intro_web'],
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                if (scannerAvailable) ...[
                  FilledButton.icon(
                    key: const Key('student_scan'),
                    onPressed: _scan,
                    icon: const Icon(Icons.qr_code_scanner, size: 28),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(s['scan_qr'], style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(s['join_steps'], style: theme.textTheme.bodyMedium),
                ] else
                  Text(s['join_steps_web'], style: theme.textTheme.bodyMedium),
                const SizedBox(height: 28),
                Text(s['join_by_link'], style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('student_link'),
                  controller: _link,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  textInputAction: TextInputAction.go,
                  decoration: InputDecoration(
                    labelText: s['join_link_label'],
                    hintText: s['join_link_hint'],
                    border: const OutlineInputBorder(),
                    errorText: _error == null ? null : s[_error!],
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _open(),
                ),
                const SizedBox(height: 12),
                OutlinedButton(key: const Key('student_open'), onPressed: _open, child: Text(s['join_open'])),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds the camera part of the scanner, which calls `onCode` with the text of each code it reads. `retry` is set
/// when a wrong code was read: the camera reads again from then on.
typedef ScanCameraBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onCode, ValueListenable<int> retry);

/// Scans the teacher's QR code and opens the session in its place. The camera is asked for only here, after the
/// student is told why; nothing is kept of what it sees.
class ScanPage extends StatefulWidget {
  final Settings settings;

  /// Replaces the real camera in tests. `null`: the device camera, through zxing.
  final ScanCameraBuilder? camera;
  const ScanPage({super.key, required this.settings, this.camera});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  /// The camera is on only after the student read why it is needed and tapped to go on.
  bool _cameraOn = false;

  /// A session is being opened: further codes, or the same one read again, do nothing.
  bool _opening = false;
  String? _problem;
  Timer? _clearProblem;
  final _retry = ValueNotifier<int>(0);

  /// The camera could not start: its own message fills the screen, without the hint under it.
  final _cameraFailed = ValueNotifier<bool>(false);

  S get s => widget.settings.s;

  @override
  void dispose() {
    _clearProblem?.cancel();
    _retry.dispose();
    _cameraFailed.dispose();
    super.dispose();
  }

  void _onCode(String text) {
    if (_opening || !mounted) return;
    switch (parseJoinInput(text)) {
      case JoinSession(:final token):
        _opening = true;
        _clearProblem?.cancel();
        setState(() => _problem = null);
        Navigator.of(context).pushReplacement(_sessionRoute(widget.settings, token));
      case JoinRejected():
        setState(() => _problem = 'scan_wrong_code');
        _clearProblem?.cancel();
        // Read again after a moment, so the same wrong code is not reported many times a second.
        _clearProblem = Timer(const Duration(milliseconds: 1500), () {
          if (!mounted || _opening) return;
          setState(() => _problem = null);
          _retry.value++;
        });
    }
  }

  Widget _why(ThemeData theme) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(24),
        children: [
          Icon(Icons.photo_camera_outlined, size: 64, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(s['scan_why'], style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('scan_allow'),
            onPressed: () => setState(() => _cameraOn = true),
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(s['scan_allow']),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s['scan_type_instead'])),
        ],
      ),
    ),
  );

  Widget _banner(ThemeData theme, String text, {bool error = false, bool busy = false}) => Material(
    color: error ? theme.colorScheme.errorContainer : theme.colorScheme.surfaceContainerHigh,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          if (busy)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(error ? Icons.error_outline : Icons.center_focus_weak, color: error ? theme.colorScheme.error : null),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: error ? theme.colorScheme.onErrorContainer : theme.colorScheme.onSurface),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final camera = widget.camera ?? _zxingCamera;
    return Scaffold(
      appBar: AppBar(title: Text(s['scan_title'])),
      body: !_cameraOn
          ? _why(theme)
          : Stack(
              fit: StackFit.expand,
              children: [
                camera(context, _onCode, _retry),
                ValueListenableBuilder(
                  valueListenable: _cameraFailed,
                  builder: (context, failed, _) => failed
                      ? const SizedBox.shrink()
                      : Positioned(
                          left: 16,
                          right: 16,
                          bottom: 24,
                          child: SafeArea(
                            child: _opening
                                ? _banner(theme, s['scan_opening'], busy: true)
                                : _problem != null
                                ? _banner(theme, s[_problem!], error: true)
                                : _banner(theme, s['scan_aim']),
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _zxingCamera(BuildContext context, ValueChanged<String> onCode, ValueListenable<int> retry) =>
      _ZxingCamera(s: s, onCode: onCode, retry: retry, failed: _cameraFailed);
}

/// The device camera, decoding QR codes only, one at a time.
class _ZxingCamera extends StatefulWidget {
  final S s;
  final ValueChanged<String> onCode;
  final ValueListenable<int> retry;
  final ValueNotifier<bool> failed;
  const _ZxingCamera({required this.s, required this.onCode, required this.retry, required this.failed});
  @override
  State<_ZxingCamera> createState() => _ZxingCameraState();
}

class _ZxingCameraState extends State<_ZxingCamera> {
  // `once`: after a code, decoding waits for resume(), so one code is one report.
  final _controller = ScannerController(formats: {BarcodeFormat.qrCode}, detection: DetectionMode.once);

  @override
  void initState() {
    super.initState();
    widget.retry.addListener(_resume);
    _controller.addListener(_onState);
  }

  void _onState() => widget.failed.value = _controller.value.status == ScannerStatus.error;

  @override
  void dispose() {
    widget.retry.removeListener(_resume);
    _controller.removeListener(_onState);
    _controller.dispose();
    super.dispose();
  }

  void _resume() => _controller.resume();

  void _onDetect(BarcodeCapture capture) {
    if (capture.barcodes.isEmpty) return;
    widget.onCode(capture.barcodes.first.text);
  }

  Widget _error(BuildContext context, ScannerException error) {
    final s = widget.s;
    final theme = Theme.of(context);
    final text = switch (error) {
      CameraPermissionException() => s['scan_denied'],
      CameraNotFoundException() || CameraUnsupportedException() => s['scan_no_camera'],
      CameraInUseException() => s['scan_camera_busy'],
      CameraFailureException() => s['scan_failed'],
    };
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.no_photography_outlined, size: 56, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(text, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(onPressed: _controller.start, child: Text(s['retry'])),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s['scan_type_instead'])),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      BarcodeScanner(controller: _controller, onDetect: _onDetect, errorBuilder: _error);
}

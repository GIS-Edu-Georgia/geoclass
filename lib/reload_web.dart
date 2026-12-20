import 'dart:js_interop';

@JS('location.reload')
external void _reload();

/// Loads the page again. The service worker (web/sw.js) asks the server first, so the new version comes.
void reloadPage() => _reload();

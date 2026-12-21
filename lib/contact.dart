import 'l10n.dart';

/// Where teachers write or call GIS GEORGIA for a key or for help.
const supportEmail = 'aigroegsig@gmail.com';
const supportPhone = '+995 579 32 06 18';

/// A letter to GIS GEORGIA asking for a teacher key, opened in the teacher's own mail app. Spaces are written as
/// %20, not +: mail apps show a + as it is.
Uri keyRequestUri(S s) => Uri(
  scheme: 'mailto',
  path: supportEmail,
  query:
      'subject=${Uri.encodeComponent(s['key_request_subject'])}'
      '&body=${Uri.encodeComponent(s['key_request_body'])}',
);

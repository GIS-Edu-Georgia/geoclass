import 'dart:convert';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';

/// Saves a file and says whether it was saved: false when the student or teacher closed Android's dialog.
///
/// A browser downloads it. On Android the system asks where to save, with Downloads and Google Drive to pick from:
/// the library's plain saveFile puts it in the app's own folder, which no other app can open since Android 11.
Future<bool> saveBytes(Uint8List bytes, String name, String extension, String mime) async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final saved = await FileSaver.instance.saveAs(
      name: name,
      bytes: bytes,
      fileExtension: extension,
      mimeType: MimeType.custom,
      customMimeType: mime,
    );
    return saved != null;
  }
  await FileSaver.instance.saveFile(
    name: name,
    bytes: bytes,
    fileExtension: extension,
    mimeType: MimeType.custom,
    customMimeType: mime,
  );
  return true;
}

Future<bool> saveText(String text, String name, String extension, String mime) =>
    saveBytes(utf8.encode(text), name, extension, mime);

Future<bool> saveJsonBackup(Map<String, dynamic> backup, String label) {
  final date = DateTime.now().toIso8601String().substring(0, 10);
  return saveText(
    const JsonEncoder.withIndent(' ').convert(backup),
    'geoclass-backup-$label-$date',
    'json',
    'application/json',
  );
}

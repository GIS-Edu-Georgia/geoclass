import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/state_border.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // On its own in this file: the border is read once for the whole run.
  test('a border that could not be read is read again for the next map', () async {
    final bytes = ByteData.sublistView(File('assets/ge_border.json').readAsBytesSync());
    var failing = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => failing ? null : bytes,
    );
    await expectLater(loadStateBorder(), throwsA(anything));
    failing = false;
    expect(await loadStateBorder(), hasLength(4));
  });
}

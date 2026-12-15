import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/puzzle_session_page.dart';
import 'package:geoclass/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The teacher's page against a pretend server: no network, no real key.
void main() {
  testWidgets('the teacher turns the finished picture on in a session made without it', (tester) async {
    final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
    final changes = <Map<String, dynamic>>[];
    var current = {...const PuzzleSpec(kind: 'municipalities', area: 'ge_guria', seed: 1).toJson(), 'sample': false};
    Map<String, dynamic> session() => {
      'id': 's1',
      'name': 'Puzzle',
      'game': 'puzzle',
      'status': 'open',
      'rev': changes.length + 1,
      'archived': false,
      'settings': current,
      'createdAt': 1,
      'now': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    };
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        changes.add(jsonDecode(request.body) as Map<String, dynamic>);
        current = {...current, ...changes.last};
      }
      return http.Response(
        jsonEncode({'changed': true, 'session': session(), 'responses': []}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    final settings = Settings();
    await tester.runAsync(settings.load);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: PuzzleSessionPage(
            settings: settings,
            session: SessionInfo.fromJson(session()),
            units: units,
            loadMap: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }, () => client);

    final toggle = find.byKey(const Key('puzzle_sample'));
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(changes.single, {'sample': true});
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

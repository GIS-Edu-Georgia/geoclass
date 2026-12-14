import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _session(String id, {String? by, bool archived = false, int answers = 2}) => {
  'id': id,
  'name': 'Session $id',
  'game': 'travel',
  'status': 'open',
  'rev': 1,
  'createdAt': 100,
  'archived': archived,
  'teacherName': by,
  'responses': answers,
};

void main() {
  late List<Map<String, dynamic>> sessions;
  late List<List<dynamic>> deletes;
  late int status;

  Future<S> open(WidgetTester tester, List<Map<String, dynamic>> list, {Size size = const Size(1000, 900)}) async {
    sessions = list;
    deletes = [];
    status = 200;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await settings.setTeacherKey('k');
    await tester.pumpWidget(MaterialApp(home: HomePage(settings: settings)));
    await tester.pumpAndSettle();
    return settings.s;
  }

  void withServer(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    await http.runWithClient(
      () => body(tester),
      () => MockClient((r) async {
        if (r.url.path.endsWith('/sessions/delete')) {
          if (status != 200) return http.Response('{"error":"internal"}', status);
          final ids = (jsonDecode(r.body) as Map)['ids'] as List;
          deletes.add(ids);
          sessions = [
            for (final x in sessions)
              if (!ids.contains(x['id'])) x,
          ];
          return http.Response(jsonEncode({'deleted': ids.length}), 200);
        }
        return http.Response.bytes(utf8.encode(jsonEncode({'sessions': sessions})), 200);
      }),
    );
  });

  final button = find.byKey(const Key('delete_all')), yes = find.byKey(const Key('delete_all_yes'));

  withServer('cancel deletes nothing; yes deletes all, the archived too', (tester) async {
    final s = await open(tester, [_session('a'), _session('b', archived: true, answers: 3)]);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(s.f('delete_all_confirm', [2, 5, 1])), findsOneWidget);
    expect(find.byKey(const Key('delete_all_others')), findsNothing);
    await tester.tap(find.text(s['cancel']));
    await tester.pumpAndSettle();
    expect(deletes, isEmpty);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(deletes, [
      ['a', 'b'],
    ]);
    expect(find.text(s['no_sessions']), findsOneWidget);
    expect(find.text(s.f('delete_all_done', [2])), findsOneWidget);
    expect(tester.widget<IconButton>(button).onPressed, isNull);
  });

  withServer("the owner's: other teachers' sessions stay unless ticked", (tester) async {
    await open(tester, [_session('a'), _session('b', by: 'Nino')], size: const Size(360, 640));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(deletes, [
      ['a'],
    ]);

    // Only another teacher's is left: nothing to delete until it is ticked.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(yes).onPressed, isNull);
    await tester.tap(find.byKey(const Key('delete_all_others')));
    await tester.pump();
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(deletes.last, ['b']);
  });

  withServer('a server error is said and the sessions stay', (tester) async {
    final s = await open(tester, [_session('a')]);
    status = 500;
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(find.text(s.f('failed', [s['internal']])), findsOneWidget);
    expect(find.text('Session a'), findsOneWidget);
  });
}

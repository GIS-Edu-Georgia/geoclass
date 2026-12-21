import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/key_request_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/teachers_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An Api whose server is [answer]; every request it gets is kept in [seen].
(Api, List<http.Request>) fakeApi(http.Response Function(http.Request r) answer, {String? key}) {
  final seen = <http.Request>[];
  final api = Api(
    teacherKey: key,
    client: MockClient((r) async {
      seen.add(r);
      return answer(r);
    }),
  );
  return (api, seen);
}

void main() {
  test('the app asks for a key, and the owner lists, approves and refuses requests', () async {
    final (api, seen) = fakeApi((r) {
      if (r.method == 'GET') {
        return http.Response(
          jsonEncode({
            'requests': [
              {'id': 'k1', 'name': 'Nino', 'email': 'nino@school.ge', 'phone': null, 'createdAt': 1},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{"ok":true,"teacher":{}}', 200);
    }, key: 'owner');
    await api.requestKey('Nino', 'nino@school.ge', phone: '555');
    await api.requestKey('Eka', 'eka@school.ge');
    final list = await api.keyRequests();
    await api.approveKeyRequest('k1', 3, 'month');
    await api.refuseKeyRequest('k1');
    expect(seen.map((r) => '${r.method} ${r.url.path}'), [
      'POST /api/key-requests',
      'POST /api/key-requests',
      'GET /api/key-requests',
      'POST /api/key-requests/k1/approve',
      'DELETE /api/key-requests/k1',
    ]);
    expect(jsonDecode(seen[0].body), {'name': 'Nino', 'email': 'nino@school.ge', 'phone': '555'});
    expect(jsonDecode(seen[1].body), {'name': 'Eka', 'email': 'eka@school.ge'});
    expect(list.single.email, 'nino@school.ge');
    expect(list.single.phone, isNull);
    expect(jsonDecode(seen[3].body), {'amount': 3, 'unit': 'month'});
  });

  testWidgets('the request form needs a name and an address, takes a phone if given, and says what happens next', (
    tester,
  ) async {
    final settings = Settings();
    final s = settings.s;
    final (api, seen) = fakeApi((_) => http.Response('{"ok":true}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: KeyRequestPage(settings: settings, api: api),
      ),
    );
    FilledButton send() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, s['key_request_send']));
    expect(send().onPressed, isNull);

    await tester.enterText(find.widgetWithText(TextField, s['key_request_name']), 'Nino Beridze');
    await tester.enterText(find.widgetWithText(TextField, s['key_request_email']), 'nino@school');
    await tester.pump();
    expect(send().onPressed, isNull); // not an address yet
    await tester.enterText(find.widgetWithText(TextField, s['key_request_email']), ' nino@school.ge ');
    await tester.pump();
    expect(send().onPressed, isNotNull);
    await tester.enterText(find.widgetWithText(TextField, s['key_request_phone']), 'call me');
    await tester.pump();
    expect(send().onPressed, isNull); // a phone, if any, must look like one
    await tester.enterText(find.widgetWithText(TextField, s['key_request_phone']), '+995 555 12 34 56');
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, s['key_request_send']));
    await tester.pumpAndSettle();
    expect(jsonDecode(seen.single.body), {
      'name': 'Nino Beridze',
      'email': 'nino@school.ge',
      'phone': '+995 555 12 34 56',
    });
    expect(find.text(s['key_request_done']), findsOneWidget);
  });

  testWidgets('the request form says why when the server refuses', (tester) async {
    final settings = Settings();
    final (api, _) = fakeApi((_) => http.Response('{"error":"too_many_requests"}', 429));
    await tester.pumpWidget(
      MaterialApp(
        home: KeyRequestPage(settings: settings, api: api),
      ),
    );
    await tester.enterText(find.widgetWithText(TextField, settings.s['key_request_name']), 'Nino');
    await tester.enterText(find.widgetWithText(TextField, settings.s['key_request_email']), 'nino@school.ge');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, settings.s['key_request_send']));
    await tester.pumpAndSettle();
    expect(find.textContaining(settings.s['too_many_requests']), findsOneWidget);
  });

  testWidgets('a request fits a phone with text twice as large', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final settings = Settings()..teacherKey = 'owner';
    final json = {'content-type': 'application/json; charset=utf-8'};
    final (api, _) = fakeApi(
      (r) => r.url.path == '/api/teachers'
          ? http.Response('{"teachers":[]}', 200, headers: json)
          : http.Response(
              '{"requests":[{"id":"k1","name":"Nino","email":"nino@school.ge","phone":"555","createdAt":1797800000}]}',
              200,
              headers: json,
            ),
      key: 'owner',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TeachersPage(settings: settings, api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, settings.s['key_request_approve']), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the owner sees the requests above the teachers and approves one for three months, or refuses one', (
    tester,
  ) async {
    final settings = Settings()..teacherKey = 'owner';
    final s = settings.s;
    var requests = [
      {'id': 'k1', 'name': 'Nino', 'email': 'nino@school.ge', 'phone': '555', 'createdAt': 1797800000},
      {'id': 'k2', 'name': 'Eka', 'email': 'eka@school.ge', 'phone': null, 'createdAt': 1797800000},
    ];
    final (api, seen) = fakeApi((r) {
      final json = {'content-type': 'application/json; charset=utf-8'};
      if (r.url.path == '/api/key-requests' && r.method == 'GET') {
        return http.Response(jsonEncode({'requests': requests}), 200, headers: json);
      }
      if (r.url.path == '/api/teachers') return http.Response('{"teachers":[]}', 200, headers: json);
      requests = requests.where((x) => !r.url.path.contains(x['id']! as String)).toList();
      return http.Response('{"ok":true,"teacher":{}}', 200, headers: json);
    }, key: 'owner');
    await tester.pumpWidget(
      MaterialApp(
        home: TeachersPage(settings: settings, api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(s.f('key_requests_title', [2])), findsOneWidget);
    expect(find.textContaining('nino@school.ge'), findsOneWidget);
    expect(find.textContaining('555'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, s['key_request_approve']).first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, s['teacher_name']), findsNothing); // the name comes from the request
    await tester.tap(find.widgetWithText(FilledButton, s['create']));
    await tester.pumpAndSettle();
    final approve = seen.firstWhere((r) => r.url.path == '/api/key-requests/k1/approve');
    expect(jsonDecode(approve.body), {'amount': 3, 'unit': 'month'});
    expect(find.text(s.f('key_request_sent', ['nino@school.ge'])), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, s['key_request_refuse']));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, s['key_request_refuse']));
    await tester.pumpAndSettle();
    expect(seen.where((r) => r.method == 'DELETE').single.url.path, '/api/key-requests/k2');
    expect(find.text(s.f('key_requests_title', [2])), findsNothing);
  });

  test('a teacher comes with their address, if there is one', () {
    final t = Teacher.fromJson({
      'id': 't',
      'name': 'Nino',
      'email': 'nino@school.ge',
      'createdAt': 0,
      'expiresAt': 1,
      'revokedAt': null,
      'active': true,
    });
    expect(t.email, 'nino@school.ge');
    expect(
      Teacher.fromJson({
        'id': 't',
        'name': 'N',
        'createdAt': 0,
        'expiresAt': 1,
        'revokedAt': null,
        'active': true,
      }).email,
      isNull,
    );
  });

  testWidgets('the address dialog starts from the teacher’s address', (tester) async {
    final s = S('en');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<String>(
              context: context,
              builder: (_) => MailToDialog(s: s, initial: 'nino@school.ge'),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'nino@school.ge'), findsOneWidget);
  });
}

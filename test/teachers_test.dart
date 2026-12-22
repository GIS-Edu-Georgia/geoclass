import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/contact.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/teachers_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('the message to a new teacher has the key, the site and the end date in both languages', () {
    final end = DateTime(2026, 12, 31, 12).millisecondsSinceEpoch ~/ 1000;
    final m = keyMessage('Nino', 'KEY-123', end, 'https://geoclass.qgis.ge');
    expect('KEY-123'.allMatches(m).length, 2);
    expect('2026-12-31'.allMatches(m).length, 2);
    expect(m, contains('გამარჯობა, Nino!'));
    expect(m, contains('Hello, Nino!'));
    expect(m, contains('https://geoclass.qgis.ge'));
    // The Georgian part speaks to the teacher formally (თქვენ), with the greeting as it is.
    expect(m, contains('თქვენი GeoClass მასწავლებლის გასაღები: KEY-123'));
    expect(m, contains('შედით https://geoclass.qgis.ge-ზე, ჩაწერეთ გასაღები და დააჭირეთ „შესვლას“.'));
    expect(m, contains('ნუ გაუზიარებთ სხვას: ვისაც ის აქვს, თქვენს სესიებს ხედავს.'));
    expect(m, isNot(contains('გამარჯობათ')));
    for (final informal in ['შენი', 'შენს', 'შედი ', 'ჩაწერე ', 'დააჭირე ', 'გაუზიარებ ']) {
      expect(m, isNot(contains(informal)), reason: informal);
    }
  });

  test('the message to a new teacher says where to ask for help, in both languages', () {
    final m = keyMessage('Nino', 'KEY-123', 0, 'https://geoclass.qgis.ge');
    expect(m, contains('დახმარება თუ დაგჭირდებათ, დამიკავშირდით: aigroegsig@gmail.com ან +995 579 32 06 18.'));
    expect(m, contains('If you need help, contact me at aigroegsig@gmail.com or +995 579 32 06 18.'));
  });

  test('a key counts as ending soon from 14 days before its end, while it still works', () {
    final now = DateTime(2027, 1, 1, 12);
    int inDays(double d) => now.add(Duration(minutes: (d * 24 * 60).round())).millisecondsSinceEpoch ~/ 1000;
    Teacher t(double days, {bool revoked = false, bool active = true}) =>
        Teacher('id', 'Nino', 0, inDays(days), revoked ? 1 : null, active, 0);
    expect(endsSoon(t(13.9), now), isTrue);
    expect(endsSoon(t(14), now), isTrue);
    expect(endsSoon(t(14.1), now), isFalse);
    expect(endsSoon(t(-1, active: false), now), isFalse); // already over: shown as expired instead
    expect(endsSoon(t(3, revoked: true), now), isFalse);
  });

  test('asking for a key opens a letter to GIS GEORGIA with the subject and what to fill in', () {
    for (final lang in ['ka', 'en']) {
      final s = S(lang);
      final u = keyRequestUri(s);
      expect(u.scheme, 'mailto');
      expect(u.path, supportEmail);
      expect(Uri.decodeComponent(u.query), contains(s['key_request_subject']));
      expect(Uri.decodeComponent(u.query), contains(s['key_request_body']));
    }
    // Only what is needed: name and email, and a phone if the teacher wants.
    expect(
      S('ka')['key_request_body'],
      'სახელი და გვარი:\nელფოსტა:\nტელეფონი (არასავალდებულო, თუ რამის დაზუსტება დაგვჭირდება):\n',
    );
    for (final lang in ['ka', 'en']) {
      final u = keyRequestUri(S(lang));
      expect(u.query, isNot(contains('+')), reason: 'spaces must be %20 for mail apps');
    }
  });

  test('the app asks the server to mail a key, or without one the end date, to one address', () async {
    final seen = <http.Request>[];
    final api = Api(
      teacherKey: 'owner',
      client: MockClient((r) async {
        seen.add(r);
        return http.Response('{"ok":true}', 200);
      }),
    );
    await api.mailTeacher('t1', 'nino@school.ge', key: 'KEY-123');
    await api.mailTeacher('t1', 'nino@school.ge');
    expect(seen.map((r) => '${r.method} ${r.url.path}'), ['POST /api/teachers/t1/mail', 'POST /api/teachers/t1/mail']);
    expect(jsonDecode(seen[0].body), {'to': 'nino@school.ge', 'key': 'KEY-123'});
    expect(jsonDecode(seen[1].body), {'to': 'nino@school.ge'});
  });

  testWidgets('the address dialog takes one plain address and says where the letter comes from', (tester) async {
    String? picked;
    final s = S('ka');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showDialog<String>(
              context: context,
              builder: (_) => MailToDialog(s: s),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining(supportEmail), findsOneWidget);
    FilledButton send() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, s['send_mail']));
    for (final bad in ['', 'nino', 'nino@school', 'nino@school.ge, x@y.ge']) {
      await tester.enterText(find.byType(TextField), bad);
      await tester.pump();
      expect(send().onPressed, isNull, reason: bad);
    }
    await tester.enterText(find.byType(TextField), ' nino@school.ge ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, s['send_mail']));
    await tester.pumpAndSettle();
    expect(picked, 'nino@school.ge');
  });

  test('every answer the server can give about a letter has words in both languages', () {
    for (final lang in ['ka', 'en']) {
      final s = S(lang);
      for (final k in ['bad_email', 'wrong_key', 'mail_not_configured', 'mail_auth', 'mail_failed']) {
        expect(s[k], isNot(k), reason: '$lang $k');
      }
    }
  });

  testWidgets('a new teacher may get an address; a wrong one stops the dialog, and a request starts at three months', (
    tester,
  ) async {
    (String, int, String, String?)? picked;
    final s = S('en');
    Future<void> open(Widget dialog) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked = await showDialog<(String, int, String, String?)>(context: context, builder: (_) => dialog),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(ValidityDialog(s: s, askName: true));
    FilledButton create() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, s['create']));
    await tester.enterText(find.widgetWithText(TextField, s['teacher_name']), 'Nino');
    await tester.enterText(find.widgetWithText(TextField, s['teacher_email']), 'nino@');
    await tester.pump();
    expect(create().onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, s['teacher_email']), 'nino@school.ge');
    await tester.pump();
    await tester.tap(find.text(s['create']));
    await tester.pumpAndSettle();
    expect(picked, ('Nino', 30, 'day', 'nino@school.ge'));

    await open(ValidityDialog(s: s, askName: false, amount: 3, unit: 'month', createLabel: true));
    await tester.tap(find.text(s['create']));
    await tester.pumpAndSettle();
    expect(picked, ('', 3, 'month', null));
  });

  test('dates are shown as year-month-day', () {
    expect(dayOf(DateTime(2027, 3, 5, 9).millisecondsSinceEpoch ~/ 1000), '2027-03-05');
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('the validity dialog has room for the number at 200% on a 320 px phone, $lang', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final s = S(lang);
      await tester.pumpWidget(MaterialApp(home: ValidityDialog(s: s, askName: true)));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.widgetWithText(TextField, s['teacher_valid_for'])).width, greaterThan(150));
    });
  }

  testWidgets('the validity dialog needs a name and a validity of at most five years', (tester) async {
    (String, int, String, String?)? picked;
    final s = S('en');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showDialog<(String, int, String, String?)>(
              context: context,
              builder: (_) => ValidityDialog(s: s, askName: true),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    FilledButton create() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, s['create']));
    expect(create().onPressed, isNull); // no name yet

    await tester.enterText(find.widgetWithText(TextField, s['teacher_name']), 'Nino');
    await tester.pump();
    expect(create().onPressed, isNotNull); // 30 days by default

    expect(find.bySemanticsLabel('${s['teacher_valid_for']}\n${s['unit_day']}'), findsOneWidget);
    await tester.tap(find.text(s['unit_day']));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s['unit_year']).last);
    await tester.pumpAndSettle();
    expect(create().onPressed, isNull); // 30 years is too long
    await tester.enterText(find.widgetWithText(TextField, s['teacher_valid_for']), '2');
    await tester.pump();
    await tester.tap(find.text(s['create']));
    await tester.pumpAndSettle();
    expect(picked, ('Nino', 2, 'year', null));
  });
}

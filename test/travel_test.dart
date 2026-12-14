import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/student_page.dart';
import 'package:geoclass/travel/assignment.dart';
import 'package:geoclass/travel/assignment_page.dart';
import 'package:geoclass/travel/kept_answer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _en = S('en'), _ka = S('ka');
const _lisbon = KeptAnswer(
  place: 'Lisbon',
  country: 'PT',
  reason: 'The ocean',
  transport: 'plane',
  company: 'class',
  lat: 38.7,
  lon: -9.1,
  sent: true,
);
final _assignment = Assignment(due: DateTime(2026, 12, 18), note: 'Bring a map');

/// The session as the server would give it to a student.
class _Server {
  String status = 'open';
  Map<String, dynamic> settings = {};
  bool offline = false;
  String? refuse; // the error a submit gets
  final submitted = <Map<String, dynamic>>[];

  late final client = MockClient((request) async {
    if (offline) throw http.ClientException('offline');
    http.Response reply(Object body, int code) =>
        http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json; charset=utf-8'});
    if (request.url.path.endsWith('/join')) {
      return reply({'name': 'VII a', 'game': 'travel', 'status': status, 'settings': settings, 'now': 0}, 200);
    }
    if (request.url.path.endsWith('/submit')) {
      if (status != 'open') return reply({'error': 'session_$status'}, 409);
      if (refuse != null) return reply({'error': refuse}, 400);
      submitted.add(jsonDecode(request.body) as Map<String, dynamic>);
      return reply({'ok': true, 'duplicate': false}, 201);
    }
    return reply({'error': 'not_found'}, 404);
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
    final cache = Directory.systemTemp.createTempSync('geoclass-tiles-');
    addTearDown(() => cache.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
  });

  group('assignment', () {
    test('goes to the server and comes back the same', () {
      final back = Assignment.of({'assignment': jsonDecode(jsonEncode(_assignment.toJson()))})!;
      expect(back.toJson(), _assignment.toJson());
      expect(back.toJson(), {
        'questions': ['why', 'where', 'differs', 'cost', 'route'],
        'slides': 5,
        'minutes': 3,
        'due': '2026-12-18',
        'note': 'Bring a map',
      });
    });

    test('the slides are for the questions, at least one each; an older assignment with fewer gets more', () {
      final old = Assignment.of({
        'assignment': {'questions': assignmentBasics, 'slides': 3, 'minutes': 3},
      })!;
      expect((old.slides, old.totalSlides), (5, 9));
      const a = Assignment(questions: ['why', 'cost', 'sights'], slides: 7);
      expect([for (var i = 0; i < 3; i++) a.slidesOf(i)], [3, 2, 2]);
    });

    test('none, or one that cannot be read, is null', () {
      expect(Assignment.of(const {}), isNull);
      expect(Assignment.of(const {'assignment': 'x'}), isNull);
      expect(Assignment.of(const {'assignment': {}}), isNull);
    });

    test('the copied text has the place, the facts, the questions, the note and the AI advice', () {
      final ka = _assignment.text(_ka, 'ლისაბონი');
      expect(
        ka,
        startsWith(
          'მოამზადე პატარა პრეზენტაცია: ლისაბონი\n5 სლაიდი კითხვებისთვის · სულ 9 სლაიდი · 3 წუთი · ვადა: პარასკევი, 18 დეკემბერი\n',
        ),
      );
      expect(ka, contains('1. რატომ აირჩიე ეს ადგილი?'));
      expect(ka, contains('5. როგორ მოხვდები იქ?'));
      expect(ka, contains('მასწავლებლის შენიშვნა:\nBring a map'));
      expect(
        ka,
        endsWith(
          'მასალისა და ინფორმაციის მოსაძიებლად შეგიძლია გამოიყენო AI ასისტენტი. AI ზოგჯერ ცდება, ამიტომ ფასები და '
          'ფაქტები სხვა წყაროებშიც გადაამოწმე. პირადი ინფორმაცია არ ჩაწერო. ტექსტი შენი სიტყვებით დაწერე და ბოლო '
          'სლაიდზე წყაროები მიუთითე.',
        ),
      );
      final en = const Assignment(questions: ['why'], slides: 1, minutes: 1).text(_en, 'Lisbon');
      expect(en, startsWith('Prepare a short presentation: Lisbon\n1 question slide · 5 slides in total · 1 minute\n'));
      expect(en, isNot(contains(_en['assignment_note'])));
    });

    test('every text is in both languages', () {
      final ka = S.keys['ka']!, en = S.keys['en']!;
      for (final k in [...ka.keys, ...en.keys].where((k) => k.contains('assignment') || k.startsWith('travel_'))) {
        expect(ka[k], isNotNull, reason: k);
        expect(en[k], isNotNull, reason: k);
        expect(ka[k], isNot(en[k]), reason: k);
      }
      for (final q in assignmentQuestions) {
        expect(ka['assignment_q_$q'], isNotNull, reason: q);
      }
    });

    testWidgets('the PDF is made with every question, a long note and letters of other alphabets', (tester) async {
      final long = Assignment(
        questions: assignmentQuestions,
        due: DateTime(2026, 12, 18),
        note: 'წაიკითხე რუკა. ' * 66,
      );
      for (final s in [_en, _ka]) {
        for (final place in ['ლისაბონი', 'Đà Nẵng', 'Одеса', '東京 🗼']) {
          final pdf = await tester.runAsync(() => assignmentPdf(long, s, place));
          expect(latin1.decode(pdf!.sublist(0, 5)), '%PDF-', reason: place);
          final out = Platform.environment['PDF_OUT'];
          if (out != null) File('$out/${s.lang}-${place.hashCode}.pdf').writeAsBytesSync(pdf);
        }
      }
    });
  });

  group('teacher', () {
    Future<(List<http.Request>, List<String?>)> open(WidgetTester tester, {Assignment? sent, int status = 200}) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final requests = <http.Request>[];
      final closed = <String?>[];
      final api = Api(
        teacherKey: 'k',
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(jsonEncode(status == 200 ? {} : {'error': 'bad_assignment'}), status);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => closed.add(
                await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) =>
                        AssignmentPage(s: _en, api: api, sessionId: 's1', sent: sent, today: DateTime(2026, 12, 14, 9)),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (requests, closed);
    }

    testWidgets('sends the five main questions, 5 slides and 3 minutes unless changed', (tester) async {
      final (requests, closed) = await open(tester);
      expect(find.byKey(const Key('assignment_take_back')), findsNothing);
      await tester.tap(find.byKey(const Key('assignment_send')));
      await tester.pumpAndSettle();
      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/sessions/s1/assignment');
      expect(requests.single.headers['Authorization'], 'Bearer k');
      expect(jsonDecode(requests.single.body), const Assignment().toJson());
      expect(closed, [_en['assignment_sent']]);
    });

    testWidgets('changes questions, due date and note', (tester) async {
      final (requests, _) = await open(tester);
      await tester.tap(find.byKey(const Key('assignment_q_why')));
      await tester.tap(find.byKey(const Key('assignment_q_class')));
      await tester.tap(find.byKey(const Key('assignment_due')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Friday, 18 December').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('assignment_note')), '  Work in pairs ');
      await tester.tap(find.byKey(const Key('assignment_send')));
      await tester.pumpAndSettle();
      final body = jsonDecode(requests.single.body) as Map;
      expect(body['questions'], ['where', 'differs', 'cost', 'route', 'class']);
      expect(body['due'], '2026-12-18');
      expect(body['note'], 'Work in pairs');
    });

    testWidgets('needs a question, and a failed call keeps the page open', (tester) async {
      final (requests, closed) = await open(tester, status: 400);
      for (final q in assignmentBasics) {
        await tester.tap(find.byKey(Key('assignment_q_$q')));
      }
      await tester.tap(find.byKey(const Key('assignment_send')));
      await tester.pumpAndSettle();
      expect(find.text(_en['assignment_need_question']), findsOneWidget);
      expect(requests, isEmpty);

      await tester.tap(find.byKey(const Key('assignment_q_cost')));
      await tester.enterText(find.byKey(const Key('assignment_note')), 'kept');
      await tester.tap(find.byKey(const Key('assignment_send')));
      await tester.pumpAndSettle();
      expect(find.textContaining(_en['bad_assignment']), findsOneWidget);
      expect(find.text('kept'), findsOneWidget);
      expect(closed, isEmpty);
    });

    testWidgets('the question slides follow the ticked questions, and the total is shown', (tester) async {
      final (requests, _) = await open(tester);
      expect(find.text('Question slides: 5'), findsOneWidget);
      expect(find.text(_en.f('assignment_total_teacher', [9])), findsOneWidget);
      await tester.tap(find.byKey(const Key('assignment_q_sights')));
      await tester.pump();
      expect(find.text('Question slides: 6'), findsOneWidget);
      expect(find.text(_en.f('assignment_total_teacher', [10])), findsOneWidget);
      // Never fewer slides than questions.
      expect(tester.widget<Slider>(find.byType(Slider).first).min, 6);
      for (final q in [...assignmentBasics]) {
        await tester.tap(find.byKey(Key('assignment_q_$q')));
      }
      await tester.pump();
      expect(find.text('Question slides: 1'), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider).first).onChanged!(3);
      await tester.pump();
      await tester.tap(find.byKey(const Key('assignment_send')));
      await tester.pumpAndSettle();
      expect(jsonDecode(requests.single.body), containsPair('slides', 3));
    });

    testWidgets('opens the one sent before, even past its date, and takes it back after asking', (tester) async {
      final old = Assignment(
        questions: const ['sights'],
        slides: 7,
        minutes: 4,
        due: DateTime(2026, 12, 1),
        note: 'Old note',
      );
      final (requests, closed) = await open(tester, sent: old);
      expect(find.text('Old note'), findsOneWidget);
      expect(find.text('Question slides: 7'), findsOneWidget);
      expect(find.text('Tuesday, 1 December'), findsOneWidget);
      await tester.tap(find.byKey(const Key('assignment_take_back')));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await tester.tap(find.byKey(const Key('assignment_take_back_yes')));
      await tester.pumpAndSettle();
      expect(requests.single.method, 'DELETE');
      expect(closed, [_en['assignment_taken_back']]);
    });
  });

  group('student', () {
    final settings = Settings()..lang = 'en';

    /// Opens the QR link: a fresh page, as after a reload. What is on the device stays.
    Future<void> open(WidgetTester tester, _Server server) async {
      // Wide: the test font's square letters make the map's attribution line longer than a phone.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudentPage(key: UniqueKey(), settings: settings, token: 'token-1'),
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      }, () => server.client);
    }

    Future<void> later(WidgetTester tester, Duration time) async {
      await tester.pump(time);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    Future<void> keep([KeptAnswer answer = _lisbon, int resetAt = 0]) => KeptAnswer.save('token-1', resetAt, answer);
    final place = find.byKey(const Key('travel_place'));
    final title = find.text('Prepare a short presentation: Lisbon');
    final form = find.text(_en['student_where']);
    Future<void> end(WidgetTester tester) => tester.pumpWidget(const SizedBox());

    testWidgets('without an assignment the form comes first, and the answer after opening the link again', (
      tester,
    ) async {
      final server = _Server();
      await open(tester, server);
      expect(form, findsOneWidget);
      await keep();
      await open(tester, server);
      expect(form, findsNothing);
      expect(find.text(_en['sent_title']), findsOneWidget);
      expect(find.text(_en['sent_body']), findsOneWidget);
      expect(tester.widget<Text>(place).data, startsWith('Lisbon'));
      expect(find.text('The ocean'), findsOneWidget);
      expect(title, findsNothing);
      await end(tester);
    });

    testWidgets('an assignment appears, changes and goes while the page is open', (tester) async {
      final server = _Server();
      await keep();
      await open(tester, server);
      server.settings = {'assignment': _assignment.toJson()};
      await later(tester, const Duration(seconds: 16));
      expect(title, findsOneWidget);
      expect(find.text('5 question slides · 9 slides in total · 3 minutes · due: Friday, 18 December'), findsOneWidget);
      expect(find.text('Bring a map'), findsOneWidget);
      expect(find.text(_en['assignment_ai']), findsOneWidget);
      expect(place, findsOneWidget);

      server.settings = {'assignment': const Assignment(slides: 9).toJson()};
      await later(tester, const Duration(seconds: 16));
      expect(find.text('9 question slides · 13 slides in total · 3 minutes'), findsOneWidget);
      server.settings = {};
      await later(tester, const Duration(seconds: 16));
      expect(title, findsNothing);
      expect(place, findsOneWidget);
      await end(tester);
    });

    testWidgets('a student who has not answered sees only the form', (tester) async {
      final server = _Server()..settings = {'assignment': _assignment.toJson()};
      await open(tester, server);
      expect(form, findsOneWidget);
      expect(find.text(_en['assignment_ai']), findsNothing);
      await end(tester);
    });

    testWidgets('the answer and the assignment stay after a reload: online, offline and when closed', (tester) async {
      final server = _Server()..settings = {'assignment': _assignment.toJson()};
      await keep();
      await open(tester, server);
      expect(title, findsOneWidget);
      server.offline = true;
      await open(tester, server);
      expect(title, findsOneWidget);
      expect(place, findsOneWidget);
      server
        ..offline = false
        ..status = 'closed';
      await open(tester, server);
      expect(find.text(_en['session_closed']), findsOneWidget);
      expect(title, findsOneWidget);
      expect(place, findsOneWidget);
      expect(find.text(_en['change_answer']), findsNothing);
      await end(tester);
    });

    testWidgets('a closed or paused session with no answer shows the message as before', (tester) async {
      final server = _Server()..status = 'closed';
      await open(tester, server);
      expect(find.text(_en['session_closed']), findsOneWidget);
      expect(form, findsNothing);
      server.status = 'paused';
      await open(tester, server);
      expect(find.text(_en['session_paused']), findsOneWidget);
      expect(find.text(_en['retry']), findsOneWidget);
      server.status = 'open';
      await tester.tap(find.text(_en['retry']));
      await later(tester, Duration.zero);
      expect(form, findsOneWidget);
      await end(tester);
    });

    testWidgets('the teacher’s reset starts everyone again', (tester) async {
      final server = _Server();
      await keep();
      await open(tester, server);
      server.settings = {'resetAt': 5};
      await later(tester, const Duration(seconds: 16));
      expect(form, findsOneWidget);
      expect(await KeptAnswer.load('token-1', 5), isNull);
      await open(tester, server);
      expect(form, findsOneWidget);
      await end(tester);
    });

    testWidgets('changing the answer starts from the one given, replaces it and can be left', (tester) async {
      final server = _Server();
      await keep();
      await open(tester, server);
      await tester.tap(find.text(_en['change_answer']));
      await tester.pump();
      expect(find.text('The ocean'), findsOneWidget);
      await tester.tap(find.byKey(const Key('travel_keep')));
      await tester.pump();
      expect(place, findsOneWidget);

      await tester.tap(find.text(_en['change_answer']));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Lisbon'), 'Porto');
      await tester.tap(find.text(_en['submit']));
      for (var i = 0; i < 5; i++) {
        await later(tester, Duration.zero);
      }
      expect(server.submitted.single['answer'], {
        'place': 'Porto',
        'country': 'PT',
        'reason': 'The ocean',
        'transport': 'plane',
        'company': 'class',
      });
      expect(tester.widget<Text>(place).data, startsWith('Porto'));
      await open(tester, server);
      expect(tester.widget<Text>(place).data, startsWith('Porto'));
      expect(find.text(_en['sent_title']), findsOneWidget);
      await end(tester);
    });

    testWidgets('a change made offline waits; refused for good, the earlier answer comes back', (tester) async {
      final server = _Server();
      await keep();
      await open(tester, server);
      await tester.tap(find.text(_en['change_answer']));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Lisbon'), 'Porto');
      server.offline = true;
      await tester.tap(find.text(_en['submit']));
      for (var i = 0; i < 5; i++) {
        await later(tester, Duration.zero);
      }
      expect(find.text(_en['queued_title']), findsOneWidget);
      expect(tester.widget<Text>(place).data, startsWith('Porto'));
      await open(tester, server);
      expect(find.text(_en['queued_title']), findsOneWidget);

      server
        ..offline = false
        ..refuse = 'bad_answer';
      await open(tester, server);
      await later(tester, Duration.zero);
      expect((await KeptAnswer.load('token-1', 0))!.place, 'Lisbon');
      await end(tester);
    });

    testWidgets('copies the assignment', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      final server = _Server()..settings = {'assignment': _assignment.toJson()};
      await keep();
      await open(tester, server);
      await tester.tap(find.byKey(const Key('assignment_copy')));
      await tester.pump();
      expect(copied, _assignment.text(_en, 'Lisbon'));
      expect(find.text(_en['assignment_copied']), findsOneWidget);

      // A browser that refuses: the text is shown to copy by hand.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.setData' ? throw PlatformException(code: 'copy_fail') : null,
      );
      await tester.tap(find.byKey(const Key('assignment_copy')));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(find.text(_en['assignment_copy_by_hand']), findsOneWidget);
      expect(find.text(_assignment.text(_en, 'Lisbon')), findsOneWidget);
      await end(tester);
    });
  });
}

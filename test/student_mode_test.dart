import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/student_mode.dart';
import 'package:geoclass/student_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _token = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCd';

/// Counts the session pages opened, which tells a double navigation apart from a single one.
class _Pushes extends NavigatorObserver {
  final names = <String?>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => names.add(route.settings.name);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => names.add(newRoute?.settings.name);
}

/// A camera that "reads" whatever the test tells it to.
class _FakeCamera {
  ValueChanged<String>? onCode;
  var retries = 0;
  ValueListenable<int>? _retry;
  Widget build(BuildContext context, ValueChanged<String> onCode, ValueListenable<int> retry) {
    this.onCode = onCode;
    if (!identical(retry, _retry)) {
      _retry = retry;
      retry.addListener(() => retries++);
    }
    return const ColoredBox(
      color: Colors.black,
      child: Center(child: Text('camera')),
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('parseJoinInput', () {
    String? token(String text) => switch (parseJoinInput(text)) {
      JoinSession(:final token) => token,
      JoinRejected() => null,
    };
    String? reason(String text) => switch (parseJoinInput(text)) {
      JoinSession() => null,
      JoinRejected(:final reason) => reason,
    };

    test('reads the link of the QR code, as the teacher shares it', () {
      expect(token('https://geoclass.qgis.ge/#/join/$_token'), _token);
      expect(token('  https://geoclass.qgis.ge/#/join/$_token\n'), _token);
      expect(token('https://GeoClass.qgis.ge/#/join/$_token'), _token);
    });

    test('reads the route part and the token alone', () {
      expect(token('#/join/$_token'), _token);
      expect(token('/#/join/$_token'), _token);
      expect(token(_token), _token);
    });

    test('refuses other sites, even with a join part in them', () {
      expect(reason('https://example.com/#/join/$_token'), 'join_other_site');
      expect(reason('https://geoclass.qgis.ge.example.com/#/join/$_token'), 'join_other_site');
      expect(reason('https://geoclass.qgis.ge:8443/#/join/$_token'), 'join_other_site');
    });

    test('refuses codes that are not sessions', () {
      expect(reason(''), 'join_empty');
      expect(reason('   '), 'join_empty');
      expect(reason('https://geoclass.qgis.ge/'), 'join_not_session');
      expect(reason('https://geoclass.qgis.ge/#/areas'), 'join_not_session');
      expect(reason('WIFI:S:school;T:WPA;P:secret;;'), 'join_not_session');
      expect(reason('geo:41.7,44.8'), 'join_not_session');
      expect(reason('mailto:a@b.c'), 'join_not_session');
      expect(reason('hello world'), 'join_not_session');
      expect(reason('short'), 'join_not_session');
      expect(reason('#/join/'), 'join_not_session');
    });

    test('follows the server the app talks to', () {
      final local = parseJoinInput('http://localhost:8788/#/join/$_token', server: 'http://localhost:8788');
      expect(local, isA<JoinSession>());
      expect(
        parseJoinInput('https://geoclass.qgis.ge/#/join/$_token', server: 'http://localhost:8788'),
        isA<JoinRejected>(),
      );
    });
  });

  testWidgets('the first screen asks teacher or student; the teacher side still has the key', (tester) async {
    final settings = Settings();
    await tester.pumpWidget(MaterialApp(home: HomePage(settings: settings)));
    expect(find.byKey(const Key('mode_student')), findsOneWidget);
    expect(find.byKey(const Key('mode_teacher')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mode_teacher')));
    await tester.pumpAndSettle();
    expect(find.text(settings.s['key_title']), findsOneWidget);
    expect(find.text(settings.s['key_enter']), findsOneWidget);
    expect(find.byKey(const Key('key_request')), findsOneWidget); // a teacher without a key can ask for one
    expect(find.byKey(const Key('key_request_form')), findsOneWidget); // or ask in the app

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mode_student')));
    await tester.pumpAndSettle();
    expect(find.byType(StudentModePage), findsOneWidget);
    expect(find.byKey(const Key('student_scan')), findsOneWidget);
  });

  testWidgets('a pasted link opens the session; a wrong one says why', (tester) async {
    final settings = Settings();
    final pushes = _Pushes();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentModePage(settings: settings),
        navigatorObservers: [pushes],
      ),
    );
    await tester.enterText(find.byKey(const Key('student_link')), 'https://example.com/#/join/$_token');
    await tester.ensureVisible(find.byKey(const Key('student_open')));
    await tester.tap(find.byKey(const Key('student_open')));
    await tester.pump();
    expect(find.text(settings.s['join_other_site']), findsOneWidget);
    expect(find.byType(StudentPage), findsNothing);

    await tester.enterText(find.byKey(const Key('student_link')), 'https://geoclass.qgis.ge/#/join/$_token');
    await tester.ensureVisible(find.byKey(const Key('student_open')));
    await tester.tap(find.byKey(const Key('student_open')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StudentPage), findsOneWidget);
    expect(pushes.names.last, '/join/$_token');
  });

  testWidgets('the scanner explains the camera first, and opens one session however often the code is read', (
    tester,
  ) async {
    final settings = Settings();
    final camera = _FakeCamera();
    final pushes = _Pushes();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentModePage(settings: settings, camera: camera.build),
        navigatorObservers: [pushes],
      ),
    );
    await tester.tap(find.byKey(const Key('student_scan')));
    await tester.pumpAndSettle();
    // No camera before the student read why and tapped on.
    expect(find.text('camera'), findsNothing);
    expect(find.text(settings.s['scan_why']), findsOneWidget);
    await tester.tap(find.byKey(const Key('scan_allow')));
    await tester.pump();
    expect(find.text('camera'), findsOneWidget);
    expect(find.text(settings.s['scan_aim']), findsOneWidget);

    // A code of something else: a message, then the camera reads again.
    camera.onCode!('WIFI:S:school;T:WPA;P:secret;;');
    await tester.pump();
    expect(find.text(settings.s['scan_wrong_code']), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.text(settings.s['scan_wrong_code']), findsNothing);
    expect(camera.retries, 1);

    // The right code, read three times in a row by the camera: one session page.
    final before = pushes.names.length;
    camera.onCode!('https://geoclass.qgis.ge/#/join/$_token');
    camera.onCode!('https://geoclass.qgis.ge/#/join/$_token');
    camera.onCode!('https://geoclass.qgis.ge/#/join/$_token');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(pushes.names.sublist(before), ['/join/$_token']);
    expect(find.byType(StudentPage), findsOneWidget);
    // pushReplacement: once the page is in, the scanner (and its camera) is gone.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ScanPage), findsNothing);
  });

  testWidgets('a session link given to the app opens the student page (Android App Link, web link)', (tester) async {
    final settings = Settings();
    await tester.pumpWidget(App(settings: settings));
    expect(find.byKey(const Key('mode_student')), findsOneWidget);
    // What Android sends when a verified link is opened while the app runs (singleTop).
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        const MethodCall('pushRoute', 'https://geoclass.qgis.ge/#/join/$_token'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StudentPage), findsOneWidget);
  });
}

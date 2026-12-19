import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/connection.dart';
import 'package:geoclass/cards.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/photos.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/terrain/dem_loader.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  setUp(() => Connection.online.value = true);
  tearDown(() => Connection.online.value = true);

  test('a request that gets no answer marks the connection lost; any answer marks it back', () async {
    var up = false;
    final api = Api(
      client: MockClient((_) async {
        if (!up) throw http.ClientException('offline');
        return http.Response('{"ok":true}', 200);
      }),
    );
    await expectLater(api.request('GET', 'health'), throwsA(isA<NoConnection>()));
    expect(Connection.online.value, isFalse);
    up = true;
    await api.request('GET', 'health');
    expect(Connection.online.value, isTrue);
  });

  test('an error answer is still an answer: the connection is there', () async {
    Connection.online.value = false;
    final api = Api(client: MockClient((_) async => http.Response('{"error":"not_found"}', 404)));
    await expectLater(api.request('GET', 'x'), throwsA(isA<ApiError>()));
    expect(Connection.online.value, isTrue);
  });

  test('terrain data that cannot be fetched marks the connection lost', () async {
    final loader = DemLoader(base: 'https://x.test', client: MockClient((_) async => throw http.ClientException('x')));
    await expectLater(loader.catalog(), throwsA(isA<DemError>()));
    expect(Connection.online.value, isFalse);
  });

  testWidgets('the bar shows while there is no connection, asks to connect, and checks again', (tester) async {
    var checks = 0;
    var reachable = false;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => ConnectionBar(
          s: s,
          check: () async {
            checks++;
            return reachable;
          },
          child: child!,
        ),
        home: const Scaffold(body: Text('page')),
      ),
    );
    expect(find.byKey(const Key('connection_bar')), findsNothing);
    Connection.lost();
    await tester.pump();
    expect(find.byKey(const Key('connection_bar')), findsOneWidget);
    expect(s['connection_lost'], isNot('connection_lost'));
    expect(find.text(s['connection_lost']), findsOneWidget);
    expect(find.text('page'), findsOneWidget);

    // Every 10 seconds on its own.
    await tester.pump(const Duration(seconds: 10));
    expect(checks, 1);
    expect(find.byKey(const Key('connection_bar')), findsOneWidget);

    // And at once from the button.
    reachable = true;
    await tester.tap(find.byKey(const Key('connection_retry')));
    await tester.pump();
    expect(checks, 2);
    expect(find.byKey(const Key('connection_bar')), findsNothing);

    // No more checks while connected.
    await tester.pump(const Duration(seconds: 30));
    expect(checks, 2);
  });

  test('a page that is not the server (a Wi-Fi sign-in page) is no connection', () async {
    final api = Api(client: MockClient((_) async => http.Response('<html>Sign in to Wi-Fi</html>', 200)));
    await expectLater(api.request('GET', 'health'), throwsA(isA<NoConnection>()));
    expect(Connection.online.value, isFalse);
  });

  test('the photo and card lists feed the bar too', () async {
    var up = false;
    final client = MockClient((_) async {
      if (!up) throw http.ClientException('offline');
      return http.Response('[]', 404);
    });
    await http.runWithClient(() async {
      await expectLater(loadPhotos(), throwsA(isA<NoConnection>()));
      expect(Connection.online.value, isFalse);
      up = true;
      await loadPhotos();
      expect(Connection.online.value, isTrue);
      up = false;
      await expectLater(loadCardPairs(), throwsA(isA<NoConnection>()));
      expect(Connection.online.value, isFalse);
      up = true;
      await loadCardPairs();
      expect(Connection.online.value, isTrue);
    }, () => client);
  });

  testWidgets('the app shows the bar on its screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await tester.runAsync(settings.load);
    await tester.pumpWidget(App(settings: settings));
    expect(find.byKey(const Key('connection_bar')), findsNothing);
    Connection.lost();
    await tester.pump();
    expect(find.byKey(const Key('connection_bar')), findsOneWidget);
    Connection.reached();
    await tester.pump();
    expect(find.byKey(const Key('connection_bar')), findsNothing);
  });

  testWidgets('the bar takes the bottom safe area from the page, and steps aside for the keyboard', (tester) async {
    late MediaQueryData seen;
    Widget app(EdgeInsets insets) => MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 800),
        padding: const EdgeInsets.only(bottom: 24),
        viewPadding: const EdgeInsets.only(bottom: 24),
        viewInsets: insets,
      ),
      child: MaterialApp(
        builder: (context, child) => ConnectionBar(s: s, check: () async => false, child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.of(context);
            return const Scaffold(body: Text('page'));
          },
        ),
      ),
    );
    Connection.lost();
    await tester.pumpWidget(app(EdgeInsets.zero));
    expect(find.byKey(const Key('connection_bar')), findsOneWidget);
    // The bar sits on the safe area: the page doesn't pad for it again.
    expect(seen.padding.bottom, 0);
    expect(seen.viewPadding.bottom, 0);

    // The keyboard would cover the bar, and the page would shrink by both: the bar waits until it closes.
    await tester.pumpWidget(app(const EdgeInsets.only(bottom: 300)));
    expect(find.byKey(const Key('connection_bar')), findsNothing);
    expect(seen.viewInsets.bottom, 300);
    expect(seen.padding.bottom, 24);
    Connection.reached();
    await tester.pump();
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('on a phone the bar stays small: it must not cover the game ($lang)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = S(lang);
      // The app's own fonts: the test font is far wider.
      await tester.runAsync(() async {
        for (final font in ['Roboto', 'NotoSansGeorgian']) {
          await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', fontFamilyFallback: const ['NotoSansGeorgian']),
          builder: (context, child) => ConnectionBar(s: s, check: () async => false, child: child!),
          home: const Scaffold(body: Text('page')),
        ),
      );
      Connection.lost();
      await tester.pump();
      expect(s['connection_lost_short'], isNot('connection_lost_short'));
      expect(find.text(s['connection_lost_short']), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('connection_bar'))).height, lessThanOrEqualTo(96));
      Connection.reached();
      await tester.pump();
    });
  }
}

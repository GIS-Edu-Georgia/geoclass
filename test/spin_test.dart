import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/map/globe_view.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/nicknames.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/spin/spin.dart';
import 'package:geoclass/spin/spin_play.dart';
import 'package:geoclass/spin/spin_session_page.dart';
import 'package:geoclass/spin/spin_setup_page.dart';
import 'package:geoclass/state_border.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

class _Plain extends ImageProvider<_Plain> {
  final ui.Image image;
  _Plain(this.image);
  @override
  Future<_Plain> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_Plain key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: image.clone())));
}

void main() {
  const s = S('ka');
  final places = parseSpinPlaces(File('assets/spin/places.json').readAsStringSync());
  late ui.Image picture;

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadStateBorder();
    picture = await createTestImage(width: 4, height: 4);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
  });

  void size(WidgetTester t, Size v) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = v;
    addTearDown(t.view.reset);
  }

  Map<String, dynamic> session(List<Map<String, dynamic>> tasks, {bool show = true, bool lat = false}) => {
    'kinds': ['speed', 'find', 'order'],
    'level': 'normal',
    'lat': lat,
    'show': show,
    'tasks': tasks,
  };
  const four = ['oslo', 'quito', 'rome', 'cairo'];

  Future<List<Map<String, dynamic>>> play(
    WidgetTester t,
    Map<String, dynamic> settings,
    Map<String, dynamic> Function(Map<String, dynamic> body) reply, {
    String lang = 'ka',
  }) async {
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((r) async {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        sent.add(body);
        return http.Response(
          jsonEncode({'ok': true, 'duplicate': false, ...reply(body)}),
          201,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: SpinPlay(
              load: () async => places,
              tile: (base, z, x, y, _) => _Plain(picture),
              ctx: PlayContext(
                s: S(lang),
                lang: lang,
                token: 'tok',
                settings: settings,
                now: 0,
                resetAt: 0,
                api: api,
                onStopped: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return sent;
  }

  GlobeView globe(WidgetTester t) => t.widget<GlobeView>(find.byType(GlobeView));
  GlobeViewState view(WidgetTester t) => t.state<GlobeViewState>(find.byType(GlobeView));
  Future<void> press(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.pump();
    await t.tap(find.byKey(Key(key)));
    await t.pumpAndSettle();
  }

  test('the speed, and the latitude of a speed', () {
    // As on the server (worker/test/spin.test.ts).
    for (final (lat, kmh) in const [(0.0, 1674.4), (15.0, 1617.7), (30.0, 1451.3), (60.0, 839.3), (90.0, 0.0)]) {
      expect(kmhAt(lat), closeTo(kmh, 0.06));
      expect(kmhAt(-lat), closeTo(kmh, 0.06));
      expect(latitudeOf(kmhAt(lat)), closeTo(lat, 0.01));
    }
    expect(latitudeOf(1690), closeTo(0, 0.01));
    expect(places['tbilisi']!.kmh.round(), 1252);
  });

  test('places and latitudes in words', () {
    expect(latitudeText(s, 41.69), '41.7° ჩრდ. განედი');
    expect(latitudeText(s, -33.87), '33.9° სამხ. განედი');
    expect(latitudeText(s, 0.01), 'ეკვატორი');
    for (final p in places.values) {
      expect(p.ka, matches(RegExp(r'^[ა-ჰ -]+$')));
    }
    expect(gameModule('spin'), isNotNull);
    expect(pickableGames(), contains('spin'));
  });

  testWidgets('a speed: chosen, sent and explained', (t) async {
    size(t, const Size(1200, 800));
    final sent = await play(
      t,
      session([
        {'kind': 'speed', 'place': 'tbilisi'},
        {'kind': 'find', 'kmh': 840},
      ]),
      (b) => {'score': 92, 'off': 47},
    );
    expect(find.text('რა სიჩქარით ატარებს დედამიწის ბრუნვა ამ ადგილს: თბილისი?'), findsOneWidget);
    // Turned to the place, which is named; nothing says how fast it is or, unless the teacher wanted it, where.
    expect(view(t).camera.centre, places['tbilisi']!.at);
    expect(globe(t).marks.single.label, 'თბილისი');
    expect(globe(t).parallels.any((p) => p.lat == places['tbilisi']!.lat), isFalse);
    expect(t.widget<FilledButton>(find.byKey(const Key('spin_answer'))).onPressed, isNull);

    await t.tap(find.byKey(const Key('spin_slider')));
    await t.pumpAndSettle();
    expect(find.text('850 კმ/სთ'), findsOneWidget);
    await press(t, 'spin_more');
    await press(t, 'spin_answer');
    expect(sent.single['answer'], {'kmh': 860});
    expect((sent.single['round'], sent.single['lat'], sent.single['lon']), (0, 0, 0));
    expect(find.text('92 ქულა'), findsOneWidget);
    expect(find.text('თბილისი: 1252 კმ/სთ, ანუ წამში 348 მეტრი.'), findsOneWidget);
    expect(find.text('შენი პასუხი: 860 კმ/სთ. სხვაობა: 47 კმ/სთ.'), findsOneWidget);
    expect(globe(t).marks.single.label, 'თბილისი, 1252 კმ/სთ');
    expect(globe(t).parallels.singleWhere((p) => p.lat == places['tbilisi']!.lat).arrows, isTrue);

    await press(t, 'spin_next');
    expect(find.text('იპოვე ადგილი, რომელიც 840 კმ/სთ სიჩქარით მოძრაობს'), findsOneWidget);
    expect(globe(t).marks, isEmpty);
  });

  testWidgets('the student sees the nickname, at the end too, also in a test', (t) async {
    size(t, const Size(375, 812));
    for (final show in const [true, false]) {
      SharedPreferences.setMockInitialValues({});
      await t.pumpWidget(const SizedBox());
      final sent = await play(t, {
        ...session([
          {'kind': 'order', 'places': four},
        ]),
        'show': show,
      }, (_) => {'score': 50});
      String shown() => t.widget<Text>(find.byKey(const Key('spin_nick'))).data!;
      final before = shown();
      await press(t, 'spin_answer');
      final name = nickname(sent.last['participantId'] as String, 'ka');
      expect(before, 'შენი სახელი თამაშში: $name');
      if (show) await press(t, 'spin_next');
      expect(find.byKey(const Key('spin_answer')), findsNothing);
      expect(shown(), before);
    }
  });

  testWidgets('the latitude is shown when the teacher wants it', (t) async {
    size(t, const Size(1200, 800));
    await play(
      t,
      session([
        {'kind': 'speed', 'place': 'sydney'},
      ], lat: true),
      (b) => {},
    );
    expect(globe(t).marks.single.label, 'სიდნეი, 33.9° სამხ. განედი');
  });

  testWidgets('a place for a speed: touched, moved, or the middle for the keyboard', (t) async {
    size(t, const Size(1200, 800));
    final sent = await play(
      t,
      session([
        {'kind': 'find', 'kmh': 840},
      ]),
      (b) => {'score': 0, 'off': 611},
    );
    expect(t.widget<FilledButton>(find.byKey(const Key('spin_answer'))).onPressed, isNull);
    await press(t, 'spin_middle');
    expect(globe(t).marks.single.at, const LatLng(30, 43.5));
    final at = t.getTopLeft(find.byKey(const Key('globe'))) + view(t).camera.project(60, 20).at;
    await t.tapAt(at);
    // Not the first half of a double tap.
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(globe(t).marks.single.at.latitude, closeTo(60, 0.01));
    expect(globe(t).marks.single.at.longitude, closeTo(20, 0.01));
    await press(t, 'spin_answer');
    expect(sent.single['answer'], {'lat': sent.single['lat'], 'lon': sent.single['lon']});
    expect(find.text('შენს მონიშნულ ადგილას სიჩქარე 839 კმ/სთ-ია. სხვაობა: 611 კმ/სთ.'), findsOneWidget);
    // The right answer is a line around the globe on both sides of the equator.
    final right = globe(t).parallels.where((p) => p.arrows && p.lat != 0).map((p) => p.lat.round());
    expect(right, [60, -60]);
  });

  testWidgets('an order, by the arrows; a name turns the globe to its place', (t) async {
    size(t, const Size(1200, 800));
    final sent = await play(
      t,
      session([
        {'kind': 'order', 'places': four},
      ]),
      (b) => {'score': 83, 'off': null},
    );
    await press(t, 'spin_face_quito');
    expect(view(t).camera.centre, places['quito']!.at);
    await press(t, 'spin_up_quito');
    await press(t, 'spin_down_oslo');
    await press(t, 'spin_answer');
    expect(sent.single['answer'], {
      'order': ['quito', 'rome', 'oslo', 'cairo'],
    });
    for (final l in ['1. კიტო, 1674 კმ/სთ', '2. ქაირო, 1450 კმ/სთ', '4. ოსლო, 841 კმ/სთ']) {
      expect(find.text(l), findsOneWidget);
    }
    await press(t, 'spin_next');
    expect(find.text('საშუალო: 83 ქულა 100-დან'), findsOneWidget);
  });

  testWidgets('a test goes straight on and shows nothing, also after a reload', (t) async {
    size(t, const Size(1200, 800));
    final tasks = session([
      {'kind': 'speed', 'place': 'quito'},
      {'kind': 'order', 'places': four},
    ], show: false);
    await play(t, tasks, (b) => {'stored': true});
    await press(t, 'spin_more');
    await press(t, 'spin_answer');
    expect(find.text(s['spin_ask_order']), findsOneWidget);
    expect(find.byKey(const Key('spin_score')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await play(t, tasks, (b) => {'stored': true});
    expect(find.text(s['spin_ask_order']), findsOneWidget);
    await press(t, 'spin_answer');
    expect(find.text(s['rivers_exam_done']), findsOneWidget);
    expect(find.byKey(const Key('spin_total')), findsNothing);
  });

  for (final lang in ['ka', 'en']) {
    for (final task in [
      {'kind': 'speed', 'place': 'north-pole'},
      {'kind': 'find', 'kmh': 840},
      {'kind': 'order', 'places': four},
    ]) {
      testWidgets('${task['kind']} fits a phone in $lang, with large text too', (t) async {
        for (final (v, scale) in const [(Size(320, 568), 1.0), (Size(360, 720), 2.0), (Size(720, 360), 1.0)]) {
          SharedPreferences.setMockInitialValues({});
          size(t, v);
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.platformDispatcher.clearAllTestValues);
          await play(t, session([task], lat: true), (b) => {'score': 40, 'off': 200}, lang: lang);
          expect(t.takeException(), isNull, reason: '$v $scale');
          if (task['kind'] == 'speed') await press(t, 'spin_more');
          if (task['kind'] == 'find') await press(t, 'spin_middle');
          await press(t, 'spin_answer');
          expect(find.byKey(const Key('spin_score')), findsOneWidget);
          expect(t.takeException(), isNull, reason: '$v $scale');
          await t.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('what a newer version made is refused in words', (t) async {
    await play(
      t,
      session([
        {'kind': 'jump'},
      ]),
      (b) => {},
    );
    expect(find.text(s['session_unreadable']), findsOneWidget);
    await play(
      t,
      session([
        {'kind': 'speed', 'place': 'atlantis'},
      ]),
      (b) => {},
    );
  });

  testWidgets('the setup gives what the server wants', (t) async {
    size(t, const Size(420, 1800));
    Map<String, dynamic>? made;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => made = await Navigator.of(
              context,
            ).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const SpinSetupPage(s: s))),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await press(t, 'spin_kind_find');
    await press(t, 'spin_count_5');
    await press(t, 'spin_level_hard');
    await press(t, 'spin_with_lat');
    await press(t, 'spin_create');
    expect(made!['spin'], {
      'kinds': ['speed', 'order'],
      'count': 5,
      'level': 'hard',
      'lat': true,
      'show': true,
    });
  });

  testWidgets('the teacher sees the points at once and the answers when opened', (t) async {
    size(t, const Size(1300, 1400));
    await t.pumpWidget(
      MaterialApp(
        home: SpinSessionPage(
          load: () async => places,
          settings: Settings(),
          session: SessionInfo.fromJson({
            'id': 's1',
            'name': 'x',
            'game': 'spin',
            'status': 'open',
            'createdAt': 0,
            'rev': 1,
            'archived': false,
            'settings': session([
              {'kind': 'speed', 'place': 'quito'},
              {'kind': 'find', 'kmh': 840},
              {'kind': 'order', 'places': four},
            ]),
          }),
        ),
      ),
    );
    await t.pump();
    final state = t.state(find.byType(SpinSessionPage)) as dynamic;
    row(String who, int round, int score, int? off, Map<String, dynamic> answer) => {
      'participantId': who,
      'round': round,
      'score': score,
      'distanceM': off,
      'answer': answer,
    };
    state.onRows([
      row('a', 0, 20, 200, {'kmh': 1474}),
      row('a', 1, 100, 1, {'lat': 60.0, 'lon': 1}),
      row('b', 2, 50, null, {'order': four}),
    ]);
    state.setState(() {});
    await t.pump();
    expect(find.byKey(const Key('spin_task_0')), findsNothing);
    final order = [
      for (final k in ['speed', 'order', 'find']) t.getTopLeft(find.byKey(Key('spin_term_$k'))).dy,
    ];
    expect(order, [...order]..sort());
    expect(find.descendant(of: find.byKey(const Key('spin_total_0')), matching: find.text('40')), findsOneWidget);
    await t.tap(find.byKey(const Key('spin_open')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('1674 კმ/სთ'), findsOneWidget);
    expect(find.text('60.0° ჩრდ. განედი, 60.0° სამხ. განედი'), findsOneWidget);
    final csv = state.exportCsv() as String;
    expect(csv, contains('"1474 კმ/სთ",200,20'));
    expect(csv, contains('"60.0° ჩრდ. განედი, 839 კმ/სთ",1,100'));
    expect(csv, contains('"ოსლო > კიტო > რომი > ქაირო",,50'));
    await t.pumpWidget(const SizedBox());
  });
}

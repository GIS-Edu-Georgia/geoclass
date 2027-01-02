import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/timelapse/compare.dart';
import 'package:geoclass/timelapse/timelapse.dart';
import 'package:geoclass/timelapse/timelapse_play.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const s = S('ka');
Map<String, Object> frame(int year, String sensor) => {
  'year': year,
  'date': '$year-07-01',
  'sensor': sensor,
  'resolution': 10,
  'file': '$year.jpg',
};
final json = {
  'id': 'madneuli',
  'version': 1,
  'corners': [
    [41.42, 44.37],
    [41.42, 44.49],
    [41.34, 44.49],
    [41.34, 44.37],
  ],
  'frames': [frame(1990, 'Landsat 5 TM'), frame(2000, 'Landsat 7 ETM+'), frame(2020, 'Sentinel-2A')],
  'attribution': ['Landsat', 'Sentinel'],
};

Future<void> size(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

double lineAt(WidgetTester tester) =>
    (tester.widget<ClipRect>(find.byKey(const Key('compare_clip'))).clipper! as RightOf).at;

String caption(WidgetTester tester) =>
    (tester.widget(find.byKey(const Key('compare_caption'), skipOffstage: false)) as Text).data!;

void main() {
  test('only what is to the right of the line is left of the second year', () {
    expect(const RightOf(0.25).getClip(const Size(400, 300)), const Rect.fromLTRB(100, 0, 400, 300));
  });

  testWidgets('the line is dragged on the map and moved with the slider', (tester) async {
    await size(tester, const Size(400, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: ComparePage(s: s, title: 'Madneuli', site: SiteFrames.fromJson(json), yearA: 1990, yearB: 2020),
      ),
    );
    await tester.pump();
    // The second year covers the whole map before it is cut, or the cut would be at a wrong place.
    expect(tester.getSize(find.byKey(const Key('compare_clip'))).width, 400);
    expect(lineAt(tester), 0.5);
    final handle = find.byKey(const Key('compare_handle'));
    await tester.timedDrag(handle, const Offset(-100, 0), const Duration(milliseconds: 300));
    await tester.pump();
    expect(lineAt(tester), closeTo(0.25, 0.06));
    expect(tester.getCenter(handle).dx, closeTo(400 * lineAt(tester), 1));
    await tester.drag(handle, const Offset(-900, 0));
    await tester.pump();
    expect(lineAt(tester), 0);
    await tester.tap(find.byKey(const Key('compare_slider')));
    await tester.pump();
    expect(lineAt(tester), closeTo(0.5, 0.02));
    while (tester.takeException() != null) {} // no network for the pictures
  });

  testWidgets('both years are named, with each source once, and can be changed', (tester) async {
    await size(tester, const Size(400, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: ComparePage(s: s, title: 'Madneuli', site: SiteFrames.fromJson(json), yearA: 1990, yearB: 2020),
      ),
    );
    await tester.pump();
    expect(caption(tester), contains('01.07.1990'));
    expect(caption(tester), contains('01.07.2020'));
    expect(caption(tester), contains('U.S. Geological Survey'));
    expect(caption(tester), contains('Contains modified Copernicus Sentinel data 2020'));
    await tester.tap(find.byKey(const Key('compare_b')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2000').last);
    await tester.pumpAndSettle();
    expect(caption(tester), contains('01.07.2000'));
    expect('U.S. Geological Survey'.allMatches(caption(tester)), hasLength(1));
    while (tester.takeException() != null) {}
  });

  testWidgets('a student on a narrow phone compares and goes back to drawing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await size(tester, const Size(360, 760));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimelapsePlay(
            loader: FrameLoader(MockClient((_) async => http.Response(jsonEncode(json), 200))),
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-compare',
              settings: {
                'template': 't',
                'name': 'Madneuli',
                'site': 'madneuli',
                'version': 1,
                'years': [1990, 2020],
              },
              now: 0,
              resetAt: 0,
              api: Api(client: MockClient((_) async => http.Response('{}', 200))),
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('timelapse_compare')));
    await tester.pumpAndSettle();
    expect(find.byType(CompareMap), findsOneWidget);
    expect(find.text(s.f('timelapse_compare_hint', [1990, 2020])), findsOneWidget);
    await tester.tap(find.descendant(of: find.byKey(const Key('timelapse_mode')), matching: find.text('1990')));
    await tester.pumpAndSettle();
    expect(find.byType(CompareMap), findsNothing);
    expect(find.text(s['timelapse_draw_hint'], skipOffstage: false), findsOneWidget);
    while (tester.takeException() != null) {}
  });
}

import 'package:latlong2/latlong.dart';
import 'package:flutter/rendering.dart';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/a11y.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/cards.dart';
import 'package:geoclass/evidence.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/order/order_play.dart';
import 'package:geoclass/photos.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lottie/lottie.dart' hide Marker;
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  const s = S('ka');
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the app tells its language, and Flutter\'s own words are in it', (tester) async {
    final settings = Settings();
    await tester.pumpWidget(App(settings: settings));
    await tester.pumpAndSettle();
    final home = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(home).languageCode, 'ka');
    expect(MaterialLocalizations.of(home).backButtonTooltip, 'უკან');
    await settings.setLang('en');
    await tester.pumpAndSettle();
    expect(MaterialLocalizations.of(tester.element(find.byType(Scaffold).first)).backButtonTooltip, 'Back');
  });

  testWidgets('the keyboard\'s place has a clear frame after Tab, which a touch takes away', (tester) async {
    await tester.pumpWidget(App(settings: Settings()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('focus_ring')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('focus_ring')), findsOneWidget);
    final ring = tester.state<FocusRingState>(find.byType(FocusRing));
    expect(ring.rect, tester.getRect(find.byWidget(FocusManager.instance.primaryFocus!.context!.widget)));
    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('focus_ring')), findsNothing);
  });

  testWidgets('the frame goes around a whole text field', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FocusRing(
          child: Scaffold(
            body: TextField(
              decoration: InputDecoration(border: OutlineInputBorder(), suffixText: '°'),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final ring = tester.state<FocusRingState>(find.byType(FocusRing));
    expect(ring.rect, tester.getRect(find.byType(InputDecorator)));
  });

  testWidgets('less motion: the choice is kept, and the cat stands still', (tester) async {
    final settings = Settings();
    await tester.binding.setSurfaceSize(const Size(500, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(App(settings: settings));
    Navigator.of(
      tester.element(find.byType(Scaffold).first),
    ).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(settings: settings, teacherTools: false)));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(tester.widget<LottieBuilder>(find.byType(LottieBuilder)).animate, isNot(isFalse));
    await settings.setReduceMotion(true); // its switch: test/accessibility_page_test.dart
    await tester.pumpAndSettle();
    expect(tester.widget<LottieBuilder>(find.byType(LottieBuilder)).animate, isFalse);
    final again = Settings();
    await again.load();
    expect(again.reduceMotion, isTrue);
  });

  testWidgets('every box of a coordinate says what it is', (tester) async {
    final handle = tester.ensureSemantics();
    final boxes = [for (var i = 0; i < 6; i++) TextEditingController()];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoordBoxes(s: s, format: 'dms', boxes: boxes),
        ),
      ),
    );
    final names = [
      for (var i = 0; i < 6; i++) tester.getSemantics(find.byType(EditableText).at(i)).getSemanticsData().label,
    ];
    expect(names.toSet(), hasLength(6));
    expect(names.first, contains('განედი (N), გრადუსი'));
    expect(names.last, contains('გრძედი (E), წამი'));
    handle.dispose();
  });

  testWidgets('a card says its number and state, never its place', (tester) async {
    final handle = tester.ensureSemantics();
    Widget tile({bool found = false, bool wrong = false}) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 200,
          child: CardTile(
            s: s,
            number: 3,
            card: const DeckCard(0, 0, 'batumi.jpg', 0),
            arrow: false,
            selected: false,
            found: found,
            wrong: wrong,
            onTap: () {},
            onZoom: () {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(tile());
    expect(find.bySemanticsLabel('ბარათი 3'), findsOneWidget);
    expect(find.byTooltip(s.f('card_zoom', [3])), findsOneWidget);
    await tester.pumpWidget(tile(wrong: true));
    expect(find.bySemanticsLabel('ბარათი 3, ${s['card_wrong']}'), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget); // not by colour alone
    await tester.pumpWidget(tile(found: true));
    expect(find.bySemanticsLabel('ბარათი 3, ${s['card_found']}'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a photo is a button with a name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TaskPhoto(s: s, file: 'a.jpg', height: 100),
        ),
      ),
    );
    expect(find.bySemanticsLabel(RegExp(s['photo_open'])), findsOneWidget);
    handle.dispose();
  });

  testWidgets('errors and results are said by themselves', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: Live(child: Text('x'))));
    expect(tester.getSemantics(find.text('x')).getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  testWidgets('a map zooms with buttons, and with Tab and Enter', (tester) async {
    final map = MapController();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: const MapOptions(initialZoom: 8, maxZoom: 9),
            children: mapFurniture(BaseMap.none),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    expect(map.camera.zoom, 9);
    expect(tester.widget<IconButton>(find.byKey(const Key('map_zoom_in'))).onPressed, isNull);
    Focus.of(tester.element(find.byIcon(Icons.remove))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(map.camera.zoom, 8);
  });

  testWidgets('names are put in order without dragging', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map<String, dynamic> item(String id) => {'id': id, 'ka': 'ka-$id', 'en': 'en-$id'};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderPlay(
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-a11y',
              settings: {
                'map': 'world',
                'direction': 'ns',
                'questions': [
                  {
                    'items': [item('a'), item('b'), item('c')],
                  },
                ],
              },
              now: 0,
              resetAt: 0,
              api: Api(client: MockClient((_) async => http.Response(jsonEncode({}), 201))),
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    List<String> names() => [for (final t in tester.widgetList<Text>(find.textContaining('ka-'))) t.data!];
    final before = names();
    await tester.tap(find.byTooltip(s.f('order_down', [before[0]])));
    await tester.pumpAndSettle();
    expect(names(), [before[1], before[0], before[2]]);
    await tester.tap(find.byTooltip(s.f('order_up', [before[0]])));
    await tester.pumpAndSettle();
    expect(names(), before);
    expect(tester.widget<IconButton>(find.byKey(Key('order_up_${before[0].substring(3)}'))).onPressed, isNull);
  });

  testWidgets('the colours of right and partly right can be read on both themes', (tester) async {
    for (final b in Brightness.values) {
      late Color good, half, page;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(b),
          theme: ThemeData(colorSchemeSeed: const Color(0xFF00796B), brightness: b),
          home: Builder(
            builder: (context) {
              good = goodColour(context);
              half = halfColour(context);
              page = Theme.of(context).colorScheme.surface;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(_contrast(good, page), greaterThan(4.5));
      expect(_contrast(half, page), greaterThan(4.5));
    }
  });
  testWidgets('a touch on a map is not a button press, but what is on the map stays pressable', (t) async {
    final handle = t.ensureSemantics();
    var pressed = 0;
    await t.pumpWidget(
      MaterialApp(
        home: TouchSurface(
          child: FlutterMap(
            options: MapOptions(initialCenter: const LatLng(42, 43), onTap: (_, _) {}),
            children: [
              MarkerLayer(
                markers: [
                  Marker(
                    point: const LatLng(42, 43),
                    child: IconButton(tooltip: 'pin', onPressed: () => pressed++, icon: const Icon(Icons.place)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final tappable = <String>[];
    void walk(SemanticsNode n) {
      final data = n.getSemanticsData();
      if (data.hasAction(SemanticsAction.tap)) tappable.add(data.tooltip);
      n.visitChildren((c) {
        walk(c);
        return true;
      });
    }

    walk(t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    expect(tappable, ['pin']);
    t.semantics.tap(find.semantics.byPredicate((n) => n.tooltip == 'pin'));
    expect(pressed, 1);
    handle.dispose();
  });

  test(
    'a score at the end of a list row is a RowEnd: else large text can take the whole row, and nothing is drawn',
    () {
      final bare = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') && f.readAsStringSync().contains(RegExp(r'trailing: (const )?Text\('))) f.path,
      ];
      expect(bare, isEmpty);
    },
  );

  test('every drop-down has a name: a screen reader says "All" or "2015" of a nameless one, not what it is', () {
    final named = RegExp(r'Named\((?:(?!child:)[\s\S])*child: (?:DropdownButtonHideUnderline\(\s*child: )?$');
    final bare = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('stage0')) continue;
      final code = f.readAsStringSync();
      for (final m in RegExp(r'\bDropdownButton(FormField)?<').allMatches(code)) {
        if (named.hasMatch(code.substring(0, m.start))) continue;
        // The label of a form field is read together with its value.
        final own = code.substring(m.start, code.indexOf('onChanged:', m.start));
        if (m[1] == null || !own.contains('labelText:')) {
          bare.add('${f.path}:${'\n'.allMatches(code.substring(0, m.start)).length + 1}');
        }
      }
    }
    expect(bare, isEmpty);
  });

  test('every map is a TouchSurface: else on the web an answer lands in the middle of the map', () {
    final bare = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && !f.path.contains('stage0'))
          if (RegExp(r'(?<!TouchSurface\(\s*child: )\bFlutterMap\(').hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(bare, isEmpty);
  });
}

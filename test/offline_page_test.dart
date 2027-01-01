import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/offline_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:geoclass/terrain/area_store.dart';
import 'package:geoclass/terrain/dem_loader.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryStore implements AreaStore {
  final files = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String path) async => files[path];
  @override
  Future<void> write(String path, Uint8List bytes) async => files[path] = bytes;
  @override
  Future<void> delete(String path) async => files.remove(path);
  @override
  Future<bool> exists(String path) async => files.containsKey(path);
  @override
  Future<List<String>> list(String dir) async => {
    for (final k in files.keys)
      if (k.startsWith('$dir/')) k.substring(dir.length + 1).split('/').first,
  }.toList();
  @override
  Future<void> deleteDir(String dir) async => files.removeWhere((k, _) => k.startsWith('$dir/'));
}

void main() {
  const s = S('ka');
  const dir = 'test/fixtures/watershed';
  final metaJson = jsonDecode(File('$dir/area.json').readAsStringSync()) as Map<String, dynamic>;
  final id = metaJson['id'] as String;
  final dem = File('$dir/dem.u16').readAsBytesSync();
  final flow = File('$dir/flow.u8').readAsBytesSync();
  var online = true;

  Future<http.Response> serve(http.Request req) async {
    if (!online) throw http.ClientException('offline');
    return switch (req.url.path) {
      '/areas/catalog.json' => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'areas': [
              {'id': id, 'version': 1, 'ka': 'ნიმუში', 'en': 'Sample', 'bbox': metaJson['bbox'], 'min': 1, 'max': 2},
            ],
          }),
        ),
        200,
      ),
      final p when p == '/areas/$id/1/area.json' => http.Response.bytes(utf8.encode(jsonEncode(metaJson)), 200),
      final p when p == '/areas/$id/1/dem.u16.gz' => http.Response.bytes(dem, 200),
      final p when p == '/areas/$id/1/watershed.json' => http.Response.bytes(
        utf8.encode(jsonEncode({'sha256': sha256.convert(flow).toString(), 'stream_cells': 200})),
        200,
      ),
      final p when p == '/areas/$id/1/flow.u8.gz' => http.Response.bytes(flow, 200),
      _ => http.Response('', 404),
    };
  }

  DemLoader loader(AreaStore store) => DemLoader(base: 'https://x.test', store: store, client: MockClient(serve));

  setUp(() => online = true);

  testWidgets('says what works without internet, and saves every area on the phone', (tester) async {
    final store = _MemoryStore();
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: loader(store)),
      ),
    );
    await tester.pumpAndSettle();
    for (final k in ['offline_works', 'offline_once', 'offline_always']) {
      await tester.scrollUntilVisible(find.text(s[k]), 200);
      expect(find.text(s[k]), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.byKey(const Key('offline_save_all')), 200);
    expect(find.byKey(Key('offline_area_$id')), findsOneWidget);
    expect(find.text(s['offline_area_saved']), findsNothing);
    // The size to download, from the area's grid: width × height × (2 bytes of height + 1 of flow direction).
    final w = metaJson['width'] as int, h = metaJson['height'] as int;
    expect(find.text(s.f('offline_size', [(w * h * 3 / 1e6).toStringAsFixed(1)])), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('offline_save_all')));
    await tester.pumpAndSettle();
    expect(find.text(s['offline_area_saved']), findsOneWidget);
    expect(store.files.keys, containsAll(['areas/$id/1/dem.u16', 'areas/$id/1/flow.u8']));
    expect(find.text(s['offline_saved_all']), findsOneWidget);
    expect(find.textContaining('MB'), findsNothing, reason: 'nothing left to download');
  });

  testWidgets('without internet: the kept list, with what is saved', (tester) async {
    final store = _MemoryStore();
    await loader(store).saveAll(await loader(store).catalog());
    online = false;
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: loader(store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(Key('offline_area_$id')), 200);
    expect(find.text(s['offline_area_saved']), findsOneWidget);
  });

  testWidgets('a failed save says so and can be tried again', (tester) async {
    final store = _MemoryStore();
    final l = loader(store);
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: l),
      ),
    );
    await tester.pumpAndSettle();
    online = false;
    await tester.scrollUntilVisible(find.byKey(const Key('offline_save_all')), 200);
    await tester.ensureVisible(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('offline_save_all')));
    await tester.pumpAndSettle();
    expect(find.text(s['dem_offline']), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('offline_save_all'))).onPressed, isNotNull);
  });

  testWidgets('on the web the browser keeps the areas: no button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: loader(_MemoryStore()), web: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(s['offline_areas_web']), 200);
    expect(find.byKey(const Key('offline_save_all')), findsNothing);
  });

  testWidgets('settings open it, for students too', (tester) async {
    tester.view.physicalSize = const Size(600, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    final settings = Settings();
    await tester.runAsync(settings.load);
    await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
    await tester.pump();
    await tester.tap(find.text(s['offline_title']));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OfflinePage), findsOneWidget);
  });

  testWidgets('saving can be stopped, and leaving the page stops it', (tester) async {
    final store = _MemoryStore();
    final gate = Completer<void>();
    final areas = await tester.runAsync(loader(store).catalog);
    final slow = DemLoader(
      base: 'https://x.test',
      store: store,
      client: MockClient((req) async {
        if (req.url.path.endsWith('.gz')) await gate.future;
        return serve(req);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: slow),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('offline_save_all')), 200);
    await tester.ensureVisible(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    expect(find.byKey(const Key('offline_stop')), findsOneWidget);
    await tester.tap(find.byKey(const Key('offline_stop')));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offline_stop')), findsNothing);
    expect(find.text(s['offline_stopped']), findsOneWidget);
    expect(find.text(s['offline_area_saved']), findsNothing);
    expect(await slow.saved(areas!), isEmpty);
  });

  testWidgets('leaving the page stops the saving after the file in progress', (tester) async {
    final store = _MemoryStore();
    final gate = Completer<void>();
    final slow = DemLoader(
      base: 'https://x.test',
      store: store,
      client: MockClient((req) async {
        if (req.url.path.endsWith('dem.u16.gz')) await gate.future;
        return serve(req);
      }),
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('home')),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => OfflinePage(s: s, loader: slow),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('offline_save_all')), 200);
    await tester.ensureVisible(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('offline_save_all')));
    await tester.pump();
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(store.files.keys, contains('areas/$id/1/dem.u16'));
    expect(store.files.keys, isNot(contains('areas/$id/1/flow.u8')));
  });

  testWidgets('the areas show at once; the size follows when it is known', (tester) async {
    final gate = Completer<void>();
    final slow = DemLoader(
      base: 'https://x.test',
      store: _MemoryStore(),
      client: MockClient((req) async {
        if (req.url.path.endsWith('area.json')) await gate.future;
        return serve(req);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: slow),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.scrollUntilVisible(find.byKey(Key('offline_area_$id')), 200);
    expect(find.textContaining('MB'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('MB'), findsOneWidget);
  });

  testWidgets('on a phone the buttons stay above the navigation bar and within the screen while saving', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    final gate = Completer<void>();
    final slow = DemLoader(
      base: 'https://x.test',
      store: _MemoryStore(),
      client: MockClient((req) async {
        if (req.url.path.endsWith('.gz')) await gate.future;
        return serve(req);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OfflinePage(s: s, loader: slow),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> toTheEnd() async {
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
    }

    await toTheEnd();
    final save = find.byKey(const Key('offline_save_all'));
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(800 - 48));
    await tester.tap(save);
    await tester.pump();
    await toTheEnd();
    expect(tester.takeException(), isNull);
    final stop = tester.getRect(find.byKey(const Key('offline_stop')));
    expect(stop.right, lessThanOrEqualTo(360));
    expect(stop.bottom, lessThanOrEqualTo(800 - 48));
    gate.complete();
    await tester.pumpAndSettle();
  });
}

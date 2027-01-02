import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'a11y.dart';
import 'connection.dart';
import 'duel/duel_remote_page.dart';
import 'home_page.dart';
import 'licences_page.dart';
import 'map/map_page.dart';
import 'play_page.dart';
import 'settings.dart';
import 'student_page.dart';
import 'terrain/areas_page.dart';

Future<void> main() async {
  AppBinding();
  // On the web Flutter leaves screen readers out until a hidden button, only in English, is pressed.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
  registerLicences();
  final settings = Settings();
  await settings.load();
  runApp(App(settings: settings));
}

ColorScheme _colours(Brightness brightness, {required bool high}) => ColorScheme.fromSeed(
      seedColor: const Color(0xFF00796B),
      brightness: brightness,
      contrastLevel: high ? 1 : 0,
    );

ThemeData _theme(Brightness brightness, {required bool still, required bool high}) => ThemeData(
      colorScheme: _colours(brightness, high: high),
      useMaterial3: true,
      fontFamily: 'NotoSansGeorgian',
      // With high contrast a card has a line around it, not only a slightly different shade.
      cardTheme: high
          ? CardThemeData(
              shape: RoundedRectangleBorder(
                side: BorderSide(color: _colours(brightness, high: true).outline),
                borderRadius: BorderRadius.circular(12),
              ),
            )
          : null,
      pageTransitionsTheme: still
          ? PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: const NoTransitions()})
          : null,
    );

/// A route name as the patterns below expect it. Android can start the app with the whole link of a QR code
/// (`https://geoclass.qgis.ge/#/join/<token>`) as the first route, so a full URL is cut to its path and fragment.
String? routePath(String? routeName) {
  if (routeName == null || !routeName.startsWith(RegExp('https?://'))) return routeName;
  final uri = Uri.tryParse(routeName);
  if (uri == null) return routeName;
  final path = uri.path.isEmpty ? '/' : uri.path;
  return uri.hasFragment ? '$path#${uri.fragment}' : path;
}

/// Students arrive at `#/join/<token>`, everyone else gets the teacher side.
String? joinToken(String? routeName) =>
    RegExp(r'^/(?:#/)?join/([A-Za-z0-9_-]+)$').firstMatch(routePath(routeName) ?? '')?.group(1);

/// The teacher's phone for the map duel: `/duel#/duel/<room>` (lib/duel/duel_link.dart).
String? duelRoom(String? routeName) =>
    RegExp(r'^(?:/duel#)?/(?:#/)?duel/([A-Za-z0-9_-]{22})$').firstMatch(routePath(routeName) ?? '')?.group(1);

/// The terrain areas preview: `#/areas`.
bool isAreasRoute(String? routeName) => RegExp(r'^/(?:#/)?areas/?$').hasMatch(routePath(routeName) ?? '');

/// The games for a visitor without a key: `#/play`, where `/play` leads (web/play/index.html).
bool isPlayRoute(String? routeName) => RegExp(r'^/(?:#/)?play/?$').hasMatch(routePath(routeName) ?? '');

/// The map and the globe by themselves: `#/map`.
bool isMapRoute(String? routeName) => RegExp(r'^/(?:#/)?map/?$').hasMatch(routePath(routeName) ?? '');

/// The same page, starting as the globe: `#/globe`.
bool isGlobeRoute(String? routeName) => RegExp(r'^/(?:#/)?globe/?$').hasMatch(routePath(routeName) ?? '');

class App extends StatelessWidget {
  final Settings settings;
  const App({super.key, required this.settings});

  Route<void> _route(String? name) {
    final token = joinToken(name), room = duelRoom(name);
    return MaterialPageRoute(
      settings: RouteSettings(name: name),
      builder: (_) => token != null
          ? StudentPage(settings: settings, token: token)
          : room != null
              ? DuelRemoteRoute(settings: settings, room: room)
          : isAreasRoute(name)
              ? AreasPage(s: settings.s)
          : isPlayRoute(name)
              ? PlayPage(settings: settings)
          : isMapRoute(name)
              ? MapPage(s: settings.s)
          : isGlobeRoute(name)
              ? MapPage(s: settings.s, globe: true)
              : HomePage(settings: settings),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (_, _) {
          LessMotionBinding.still = settings.still;
          return MaterialApp(
            // On the web this is the page title search results show, so it says what the app is.
            title: settings.s[kIsWeb ? 'app_web_title' : 'app_title'],
            debugShowCheckedModeBanner: false,
            themeMode: settings.theme,
            theme: _theme(Brightness.light, still: settings.still, high: settings.highContrast),
            darkTheme: _theme(Brightness.dark, still: settings.still, high: settings.highContrast),
            // For those whose device itself asks for high contrast.
            highContrastTheme: _theme(Brightness.light, still: settings.still, high: true),
            highContrastDarkTheme: _theme(Brightness.dark, still: settings.still, high: true),
            locale: Locale(settings.lang),
            supportedLocales: const [Locale('ka'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            // Under every screen while the server can't be reached (lib/connection.dart).
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: settings.still || MediaQuery.disableAnimationsOf(context),
                highContrast: settings.highContrast || MediaQuery.highContrastOf(context),
                textScaler: settings.textSize > 1
                    ? BiggerText(MediaQuery.textScalerOf(context), settings.textSize)
                    : null,
              ),
              child: FocusRing(child: ConnectionBar(s: settings.s, child: child!)),
            ),
            onGenerateInitialRoutes: (name) => [_route(name)],
            onGenerateRoute: (r) => _route(r.name),
          );
        },
      );
}

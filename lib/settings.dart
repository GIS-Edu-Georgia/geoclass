import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'a11y.dart';
import 'l10n.dart';

const githubUrl = 'https://github.com/GIS-Edu-Georgia/geoclass';

/// The text sizes to choose from: how many times larger than normal.
const textSizes = [1.0, 1.3, 1.6, 2.0];

/// Device preferences. The teacher key and QR tokens stay on this device only.
class Settings extends ChangeNotifier {
  String lang = 'ka';
  ThemeMode theme = ThemeMode.system;
  bool reduceMotion = false, highContrast = false;

  /// One of [textSizes]. The size chosen on the phone itself is never made smaller (lib/a11y.dart).
  double textSize = 1;
  String? teacherKey;
  LatLng origin = const LatLng(41.691, 44.834); // Tbilisi until the teacher sets a start point
  Map<String, String> _tokens = {};

  S get s => S(lang);

  /// No moving pictures: asked for here or in the browser. Android's own setting is in MediaQuery.
  bool get still => reduceMotion || browserWantsLessMotion;
  bool get isTeacher => teacherKey != null;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      lang = p.getString('lang') ?? lang;
      theme = ThemeMode.values.firstWhere(
        (m) => m.name == p.getString('theme'),
        orElse: () => ThemeMode.system,
      );
      reduceMotion = p.getBool('reduce_motion') ?? false;
      highContrast = p.getBool('high_contrast') ?? false;
      final size = p.getDouble('text_size');
      if (textSizes.contains(size)) textSize = size!;
      teacherKey = p.getString('teacher_key');
      final o = p.getStringList('origin');
      if (o != null && o.length == 2) origin = LatLng(double.parse(o[0]), double.parse(o[1]));
      final t = p.getString('qr_tokens');
      if (t != null) _tokens = (jsonDecode(t) as Map).cast<String, String>();
    } catch (_) {}
  }

  Future<void> setLang(String v) async {
    lang = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('lang', v);
    } catch (_) {}
  }

  Future<void> setTheme(ThemeMode v) async {
    theme = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('theme', v.name);
    } catch (_) {}
  }

  Future<void> setReduceMotion(bool v) async {
    reduceMotion = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setBool('reduce_motion', v);
    } catch (_) {}
  }

  Future<void> setHighContrast(bool v) async {
    highContrast = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setBool('high_contrast', v);
    } catch (_) {}
  }

  Future<void> setTextSize(double v) async {
    textSize = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setDouble('text_size', v);
    } catch (_) {}
  }

  Future<void> setTeacherKey(String? v) async {
    teacherKey = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    if (v == null) {
      await p.remove('teacher_key');
    } else {
      await p.setString('teacher_key', v);
    }
  }

  Future<void> setOrigin(LatLng v) async {
    origin = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setStringList('origin', ['${v.latitude}', '${v.longitude}']);
  }

  String? tokenFor(String sessionId) => _tokens[sessionId];

  Future<void> setToken(String sessionId, String token) async {
    _tokens[sessionId] = token;
    (await SharedPreferences.getInstance()).setString('qr_tokens', jsonEncode(_tokens));
  }
}

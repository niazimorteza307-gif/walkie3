import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Global app state: theme, language and the local login session.
class AppSettings extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  Locale locale = const Locale('fa');
  String? username;
  String deviceId = '';
  late SharedPreferences _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values[_p.getInt('theme') ?? 0];
    locale = Locale(_p.getString('lang') ?? 'fa');
    username = _p.getString('user');
    var d = _p.getString('did');
    if (d == null) {
      d = Random.secure().nextInt(0xFFFF).toRadixString(16).padLeft(4, '0');
      await _p.setString('did', d);
    }
    deviceId = d;
  }

  bool get loggedIn => username != null;
  bool get isFa => locale.languageCode == 'fa';

  void setTheme(ThemeMode m) {
    themeMode = m;
    _p.setInt('theme', m.index);
    notifyListeners();
  }

  void setLang(String code) {
    locale = Locale(code);
    _p.setString('lang', code);
    notifyListeners();
  }

  void setSession(String? u) {
    username = u;
    if (u == null) {
      _p.remove('user');
    } else {
      _p.setString('user', u);
    }
    notifyListeners();
  }
}

final AppSettings settings = AppSettings();

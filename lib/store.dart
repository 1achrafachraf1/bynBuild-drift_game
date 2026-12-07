import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

class Store {
  static SharedPreferences? _p;
  static final Map<String, int> _mem = {};

  static Future<void> init() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {}
  }

  static int get(String k) {
    var v = _mem[k] ?? 0;
    try {
      v = max(v, _p?.getInt(k) ?? 0);
    } catch (_) {}
    return v;
  }

  static int getExact(String k) {
    try {
      final v = _p?.getInt(k);
      if (v != null) return v;
    } catch (_) {}
    return _mem[k] ?? 0;
  }

  static Future<void> set(String k, int v) async {
    _mem[k] = v;
    try {
      await _p?.setInt(k, v);
    } catch (_) {}
  }
}

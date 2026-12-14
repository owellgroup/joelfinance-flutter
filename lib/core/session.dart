import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class Session extends ChangeNotifier {
  String? token;
  Map<String, dynamic> user = {};
  bool loaded = false;
  Api? api;

  String get theme => user['theme']?.toString() ?? 'SYSTEM';

  void applyTheme(String next) {
    user = {...user, 'theme': next};
    notifyListeners();
  }

  Future<void> bootstrap(Api client) async {
    api = client;
    try {
      final result = await client.refresh();
      token = result['token']?.toString();
      user = asUser(result['user']);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString('token');
      if (stored != null && stored.isNotEmpty) {
        token = stored;
        try {
          user = await client.me();
          await client.keepSession();
        } catch (_) {
          token = null;
          user = {};
        }
      }
      await prefs.remove('token');
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    final result = await api!.login(email, password);
    token = result['token']?.toString();
    user = asUser(result['user']);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    notifyListeners();
  }

  Future<void> refreshUser() async {
    if (token == null) return;
    user = await api!.me();
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await api?.logout();
    } catch (_) {}
    await drop();
  }

  Future<void> drop() async {
    token = null;
    user = {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    notifyListeners();
  }

  Map<String, dynamic> asUser(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return {};
  }
}

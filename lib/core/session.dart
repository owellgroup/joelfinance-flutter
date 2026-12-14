import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class Session extends ChangeNotifier {
  String? token;
  Map<String, dynamic> user = {};
  bool loaded = false;
  int pendingUploads = 0;
  bool uploading = false;
  bool waitingToUpload = false;
  String? syncNote;
  Api? api;

  String get theme => user['theme']?.toString() ?? 'SYSTEM';

  void applyTheme(String next) {
    user = {...user, 'theme': next};
    api?.rememberSession();
    notifyListeners();
  }

  void showSync(int pending, {bool uploading = false, String? note, bool waiting = false}) {
    pendingUploads = pending;
    this.uploading = uploading;
    waitingToUpload = waiting;
    syncNote = note;
    notifyListeners();
  }

  Future<void> bootstrap(Api client) async {
    api = client;
    final saved = client.savedSession();
    if (saved != null) {
      token = saved.token;
      user = asUser(saved.user);
    }
    if (await client.online()) {
      try {
        final result = await client.refresh();
        token = result['token']?.toString();
        user = asUser(result['user']);
        await client.rememberSession();
      } on ApiException catch (error) {
        if (token == null) {
          await _restoreLegacyToken(client);
        } else if (error.needsLogin) {
          await client.forgetDevice();
          token = null;
          user = {};
        }
      } catch (_) {
        if (token == null) await _restoreLegacyToken(client);
      }
      if (token != null) unawaited(client.sync(prefetchFirst: saved == null));
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _restoreLegacyToken(Api client) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('token');
    if (stored != null && stored.isNotEmpty) {
      token = stored;
      try {
        user = await client.me();
        await client.keepSession();
        await client.rememberSession();
      } catch (_) {
        token = null;
        user = {};
      }
    }
    await prefs.remove('token');
  }

  Future<void> signIn(String email, String password) async {
    final result = await api!.login(email, password);
    token = result['token']?.toString();
    user = asUser(result['user']);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await api!.rememberSession();
    notifyListeners();
    await api!.prefetch();
    unawaited(api!.sync());
  }

  Future<void> refreshUser() async {
    if (token == null) return;
    try {
      user = await api!.me();
      await api!.rememberSession();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> signOut() async {
    try {
      await api?.logout();
    } catch (_) {}
    await api?.forgetDevice();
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

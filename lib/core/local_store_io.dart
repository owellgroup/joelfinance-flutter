import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'local_store.dart';

LocalStore createStore() => _IoStore();

class _IoStore implements LocalStore {
  Database? _db;

  @override
  bool get ready => _db != null;

  @override
  Future<void> open() async {
    if (_db != null) return;
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }
    final directory = await getApplicationSupportDirectory();
    final file = File(p.join(directory.path, 'joelfinance.sqlite'));
    final db = sqlite3.open(file.path);
    db.execute('''
      CREATE TABLE IF NOT EXISTS session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        token TEXT NOT NULL,
        user_json TEXT NOT NULL
      )
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS cache (
        cache_key TEXT PRIMARY KEY,
        payload TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        method TEXT NOT NULL,
        path TEXT NOT NULL,
        query_json TEXT,
        body_json TEXT,
        local_id TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    _db = db;
  }

  Database get db => _db!;

  @override
  void saveSession(String token, Map<String, dynamic> user) {
    if (!ready) return;
    db.execute('INSERT INTO session(id, token, user_json) VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET token = excluded.token, user_json = excluded.user_json', [token, jsonEncode(user)]);
  }

  @override
  SavedSession? loadSession() {
    if (!ready) return null;
    final rows = db.select('SELECT token, user_json FROM session WHERE id = 1');
    if (rows.isEmpty) return null;
    final user = jsonDecode(rows.first['user_json'] as String);
    if (user is! Map) return null;
    return SavedSession(rows.first['token'] as String, Map<String, dynamic>.from(user));
  }

  @override
  void clear() {
    if (!ready) return;
    db.execute('DELETE FROM session');
    db.execute('DELETE FROM cache');
    db.execute('DELETE FROM outbox');
  }

  @override
  dynamic read(String key) {
    if (!ready) return null;
    final rows = db.select('SELECT payload FROM cache WHERE cache_key = ?', [key]);
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first['payload'] as String);
  }

  @override
  void write(String key, dynamic value) {
    if (!ready) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    db.execute('INSERT INTO cache(cache_key, payload, updated_at) VALUES (?, ?, ?) ON CONFLICT(cache_key) DO UPDATE SET payload = excluded.payload, updated_at = excluded.updated_at', [key, jsonEncode(value), now]);
  }

  @override
  void remove(String key) {
    if (!ready) return;
    db.execute('DELETE FROM cache WHERE cache_key = ?', [key]);
  }

  @override
  List<CacheEntry> entries() {
    if (!ready) return const [];
    return db.select('SELECT cache_key, updated_at FROM cache').map((row) => CacheEntry(row['cache_key'] as String, row['updated_at'] as int)).toList();
  }

  @override
  void merge(String method, String path, Map<String, dynamic> item, {bool remove = false}) {
    if (!ready) return;
    final collection = _collection(method, path);
    final id = item['id']?.toString();
    for (final row in db.select('SELECT cache_key, payload FROM cache')) {
      final key = row['cache_key'] as String;
      final payload = row['payload'] as String;
      final mentioned = id != null && payload.contains(id);
      if (!_matches(key, collection) && !(method != 'POST' && mentioned)) continue;
      var next = _apply(jsonDecode(payload), method, id, item, remove: remove, field: _listField(collection));
      if (remove && id != null) {
        next = _dropParent(next, id);
        next = _dropRelated(next, id);
      }
      write(key, next);
    }
    if (remove) {
      for (final row in db.select('SELECT cache_key FROM cache')) {
        final key = row['cache_key'] as String;
        if (key.contains('/api/reports/')) db.execute('DELETE FROM cache WHERE cache_key = ?', [key]);
      }
    }
  }

  @override
  void rewrite(String localId, String serverId, Map<String, dynamic> server) {
    if (!ready) return;
    for (final row in db.select('SELECT cache_key, payload FROM cache')) {
      final payload = row['payload'] as String;
      if (!payload.contains(localId)) continue;
      write(row['cache_key'] as String, _swap(jsonDecode(payload), localId, serverId, server));
    }
    for (final row in db.select('SELECT id, path, query_json, body_json FROM outbox')) {
      final path = (row['path'] as String).replaceAll(localId, serverId);
      final query = (row['query_json'] as String?)?.replaceAll(localId, serverId);
      final body = (row['body_json'] as String?)?.replaceAll(localId, serverId);
      db.execute('UPDATE outbox SET path = ?, query_json = ?, body_json = ? WHERE id = ?', [path, query, body, row['id']]);
    }
  }

  @override
  int enqueue({required String method, required String path, String? query, String? body, String? localId}) {
    if (!ready) return 0;
    db.execute('INSERT INTO outbox(method, path, query_json, body_json, local_id, created_at) VALUES (?, ?, ?, ?, ?, ?)', [method, path, query, body, localId, DateTime.now().millisecondsSinceEpoch]);
    return db.lastInsertRowId;
  }

  @override
  bool cancelCreate(String localId) {
    if (!ready) return false;
    final created = db.select('SELECT id FROM outbox WHERE local_id = ? AND method = ?', [localId, 'POST']);
    if (created.isEmpty) return false;
    db.execute("DELETE FROM outbox WHERE local_id = ? OR path LIKE '%' || ? || '%' OR body_json LIKE '%' || ? || '%'", [localId, localId, localId]);
    return true;
  }

  @override
  List<PendingChange> pending() {
    if (!ready) return const [];
    return db.select('SELECT id, method, path, query_json, body_json, local_id FROM outbox ORDER BY id').map((row) {
      return PendingChange(
        id: row['id'] as int,
        method: row['method'] as String,
        path: row['path'] as String,
        query: row['query_json'] as String?,
        body: row['body_json'] as String?,
        localId: row['local_id'] as String?,
      );
    }).toList();
  }

  @override
  void complete(int id) {
    if (!ready) return;
    db.execute('DELETE FROM outbox WHERE id = ?', [id]);
  }

  @override
  int pendingCount() {
    if (!ready) return 0;
    final rows = db.select('SELECT COUNT(*) AS count FROM outbox');
    return rows.first['count'] as int;
  }
}

String _collection(String method, String path) {
  final parts = path.split('/').where((part) => part.isNotEmpty).toList();
  const actions = {'confirm', 'pay', 'status', 'archive', 'read', 'read-all', 'priority', 'progress'};
  if (parts.isNotEmpty && actions.contains(parts.last)) {
    parts.removeLast();
    if (parts.isNotEmpty) parts.removeLast();
  } else if (method != 'POST' && parts.isNotEmpty) {
    parts.removeLast();
  }
  return '/${parts.join('/')}';
}

String? _listField(String collection) {
  if (collection == '/api/income') return 'sources';
  if (collection == '/api/expenses') return 'expenses';
  if (collection.endsWith('/transactions')) return 'transactions';
  if (collection.endsWith('/categories')) return 'categories';
  if (collection == '/api/tasks') return 'items';
  return null;
}

bool _matches(String cacheKey, String collection) {
  final path = cacheKey.replaceFirst('GET ', '').split('?').first;
  if (path == collection) return true;
  if (collection.startsWith('/api/income') && path == '/api/income') return true;
  if (collection.startsWith('/api/expenses') && path == '/api/expenses') return true;
  if (collection.startsWith('/api/savings') && path == '/api/savings') return true;
  return false;
}

dynamic _apply(dynamic node, String method, String? id, Map<String, dynamic> item, {required bool remove, String? field}) {
  if (node is List) {
    return _applyList(node, method, id, item, remove: remove);
  }
  if (node is Map) {
    final map = Map<String, dynamic>.from(node);
    if (id != null && map['id']?.toString() == id) {
      if (remove) return map;
      final merged = {...map, ...item};
      if (!item.containsKey('pendingSync')) merged.remove('pendingSync');
      return merged;
    }
    if (field != null && map[field] is List) {
      map[field] = _applyList(map[field] as List, method, id, item, remove: remove);
      return map;
    }
    for (final entry in map.entries.toList()) {
      if (entry.value is List && (entry.value as List).any((row) => row is Map && row['id']?.toString() == id)) {
        map[entry.key] = _applyList(entry.value as List, method, id, item, remove: remove);
      }
    }
    return map;
  }
  return node;
}

List<dynamic> _applyList(List<dynamic> source, String method, String? id, Map<String, dynamic> item, {required bool remove}) {
  final copy = List<dynamic>.from(source);
  if (id == null) {
    if (method == 'POST') copy.insert(0, item);
    return copy;
  }
  final index = copy.indexWhere((row) => row is Map && row['id']?.toString() == id);
  if (remove) {
    if (index >= 0) copy.removeAt(index);
    return copy;
  }
  if (index >= 0 && copy[index] is Map) {
    final merged = {...Map<String, dynamic>.from(copy[index] as Map), ...item};
    if (!item.containsKey('pendingSync')) merged.remove('pendingSync');
    copy[index] = merged;
  } else if (method == 'POST' || method == 'PUT') {
    copy.insert(0, item);
  }
  return copy;
}

dynamic _dropParent(dynamic node, String parentId) {
  if (node is List) {
    return [
      for (final row in node)
        if (!(row is Map && row['parentId']?.toString() == parentId)) _dropParent(row, parentId),
    ];
  }
  if (node is Map) {
    return node.map((key, value) => MapEntry(key, _dropParent(value, parentId)));
  }
  return node;
}

bool _relatedGone(Map row, String id) {
  if (row['id']?.toString() == id) return true;
  if (row['taskId']?.toString() == id) return true;
  if (row['milestoneId']?.toString() == id) return true;
  if (row['projectId']?.toString() == id) return true;
  return false;
}

dynamic _dropRelated(dynamic node, String id) {
  if (node is List) {
    return [
      for (final row in node)
        if (!(row is Map && _relatedGone(Map<String, dynamic>.from(row), id))) _dropRelated(row, id),
    ];
  }
  if (node is Map) {
    return node.map((key, value) => MapEntry(key, _dropRelated(value, id)));
  }
  return node;
}

dynamic _swap(dynamic node, String localId, String serverId, Map<String, dynamic> server) {
  if (node is Map) {
    if (node['id']?.toString() == localId) {
      final merged = {...Map<String, dynamic>.from(node), ...server, 'id': serverId};
      merged.remove('pendingSync');
      return merged;
    }
    return node.map((key, value) => MapEntry(key, _swap(value, localId, serverId, server)));
  }
  if (node is List) return node.map((value) => _swap(value, localId, serverId, server)).toList();
  if (node is String && node == localId) return serverId;
  return node;
}

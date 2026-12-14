class PendingChange {
  const PendingChange({required this.id, required this.method, required this.path, this.query, this.body, this.localId});

  final int id;
  final String method;
  final String path;
  final String? query;
  final String? body;
  final String? localId;
}

class SavedSession {
  const SavedSession(this.token, this.user);
  final String token;
  final Map<String, dynamic> user;
}

abstract class LocalStore {
  Future<void> open();
  bool get ready;

  void saveSession(String token, Map<String, dynamic> user);
  SavedSession? loadSession();
  void clear();

  dynamic read(String key);
  void write(String key, dynamic value);
  void remove(String key);
  List<CacheEntry> entries();

  void merge(String method, String path, Map<String, dynamic> item, {bool remove = false});
  void rewrite(String localId, String serverId, Map<String, dynamic> server);

  int enqueue({required String method, required String path, String? query, String? body, String? localId});
  bool cancelCreate(String localId);
  List<PendingChange> pending();
  void complete(int id);
  int pendingCount();
}

class CacheEntry {
  const CacheEntry(this.key, this.updatedAt);
  final String key;
  final int updatedAt;
}

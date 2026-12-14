import 'local_store.dart';

LocalStore createStore() => _WebStore();

class _WebStore implements LocalStore {
  @override
  bool get ready => false;

  @override
  Future<void> open() async {}

  @override
  void saveSession(String token, Map<String, dynamic> user) {}

  @override
  SavedSession? loadSession() => null;

  @override
  void clear() {}

  @override
  dynamic read(String key) => null;

  @override
  void write(String key, dynamic value) {}

  @override
  void remove(String key) {}

  @override
  List<CacheEntry> entries() => const [];

  @override
  void merge(String method, String path, Map<String, dynamic> item, {bool remove = false}) {}

  @override
  void rewrite(String localId, String serverId, Map<String, dynamic> server) {}

  @override
  int enqueue({required String method, required String path, String? query, String? body, String? localId}) => 0;

  @override
  bool cancelCreate(String localId) => false;

  @override
  List<PendingChange> pending() => const [];

  @override
  void complete(int id) {}

  @override
  int pendingCount() => 0;
}

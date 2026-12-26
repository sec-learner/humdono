/// Small JSON documents by name. The phone version is an encrypted SQLite
/// file; tests and the web preview use memory.
abstract class Store {
  Future<Map<String, String>> readAll();
  Future<void> write(Map<String, String?> docs); // null deletes
  Future<void> wipe();
}

class MemoryStore implements Store {
  final Map<String, String> m;
  MemoryStore([Map<String, String>? m]) : m = m ?? {};
  @override
  Future<Map<String, String>> readAll() async => {...m};
  @override
  Future<void> write(Map<String, String?> d) async => d.forEach((k, v) => v == null ? m.remove(k) : m[k] = v);
  @override
  Future<void> wipe() async => m.clear();
}

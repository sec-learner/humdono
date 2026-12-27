import 'dart:typed_data';

/// Small JSON documents by name, and the photos of the chat. The phone version is an encrypted SQLite
/// file; tests and the web preview use memory.
abstract class Store {
  Future<Map<String, String>> readAll();
  Future<void> write(Map<String, String?> docs); // null deletes
  Future<void> wipe();

  /// Photos are kept beside the documents, each in a locked file of its own.
  Future<void> putPic(String id, Uint8List? data); // null deletes
  Future<Uint8List?> getPic(String id);
  Future<Set<String>> pics();
}

class MemoryStore implements Store {
  final Map<String, String> m;
  MemoryStore([Map<String, String>? m]) : m = m ?? {};
  @override
  Future<Map<String, String>> readAll() async => {...m};
  @override
  Future<void> write(Map<String, String?> d) async => d.forEach((k, v) => v == null ? m.remove(k) : m[k] = v);
  @override
  Future<void> wipe() async {
    m.clear();
    _pics.clear();
  }

  final _pics = <String, Uint8List>{};
  @override
  Future<void> putPic(String id, Uint8List? d) async => d == null ? _pics.remove(id) : _pics[id] = d;
  @override
  Future<Uint8List?> getPic(String id) async => _pics[id];
  @override
  Future<Set<String>> pics() async => {..._pics.keys};
}

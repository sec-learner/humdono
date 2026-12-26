import '../core/store.dart';

/// The web build is only a preview: nothing is kept after the tab closes.
Future<Store> openStore() async => MemoryStore();

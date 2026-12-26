import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../core/crypto.dart';
import '../core/store.dart';

/// SQLCipher file. Its key is random and lives in the Android Keystore.
class SqlStore implements Store {
  final Database db;
  SqlStore(this.db);
  static const _keys = FlutterSecureStorage();

  static Future<Store> open() async {
    final path = p.join(await getDatabasesPath(), 'humdono.db');
    var key = await _keys.read(key: 'db');
    if (key == null) {
      // A file without its key can never be opened again, so start clean.
      if (await File(path).exists()) await deleteDatabase(path);
      key = hex(randomBytes(32));
      await _keys.write(key: 'db', value: key);
    }
    return SqlStore(await openDatabase(path, password: key, version: 1, onCreate: create));
  }

  static Future<void> create(Database db, int _) => db.execute('CREATE TABLE docs(k TEXT PRIMARY KEY, v TEXT NOT NULL)');

  @override
  Future<Map<String, String>> readAll() async => {for (final r in await db.query('docs')) r['k'] as String: r['v'] as String};
  @override
  Future<void> write(Map<String, String?> docs) => db.transaction((t) async {
        for (final e in docs.entries) {
          if (e.value == null) {
            await t.delete('docs', where: 'k=?', whereArgs: [e.key]);
          } else {
            await t.insert('docs', {'k': e.key, 'v': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      });
  @override
  Future<void> wipe() async {
    await db.delete('docs');
    await db.execute('VACUUM');
  }
}

Future<Store> openStore() => SqlStore.open();

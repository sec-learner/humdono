import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../core/crypto.dart';
import '../core/store.dart';

/// SQLCipher file. Its key is random and lives in the Android Keystore.
class SqlStore implements Store {
  final Database db;
  final Directory? dir;
  final List<int> picKey;
  SqlStore(this.db, {this.dir, this.picKey = const []});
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
    return SqlStore(await openDatabase(path, password: key, version: 1, onCreate: create), dir: await Directory(p.join(await getDatabasesPath(), 'pics')).create(recursive: true), picKey: await hkdf(utf8.encode(key), 'pictures'));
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
    for (final id in await pics()) {
      await putPic(id, null);
    }
  }

  File _file(String id) => RegExp(r'^[a-z0-9]{4,64}$').hasMatch(id) ? File(p.join(dir!.path, id)) : throw ArgumentError(id);
  @override
  Future<void> putPic(String id, Uint8List? data) async {
    final f = _file(id);
    if (data == null) {
      if (await f.exists()) await f.delete();
      return;
    }
    // Written beside and then moved, so a phone that dies halfway leaves no half photo.
    final t = File('${f.path}.new');
    await t.writeAsBytes(await sealFar(picKey, data, 'pic $id'), flush: true);
    await t.rename(f.path);
  }

  @override
  Future<Uint8List?> getPic(String id) async {
    final f = _file(id);
    if (!await f.exists()) return null;
    try {
      return await unsealFar(picKey, await f.readAsBytes(), 'pic $id');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>> pics() async => dir == null ? {} : {await for (final f in dir!.list()) if (!f.path.endsWith('.new')) p.basename(f.path)};
}

Future<Store> openStore() => SqlStore.open();

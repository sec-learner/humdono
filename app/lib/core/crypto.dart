import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart' show DartArgon2id;
import 'package:flutter/foundation.dart' show compute, kIsWeb;

final _gcm = AesGcm.with256bits();
final _rng = Random.secure();
Uint8List randomBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _rng.nextInt(256)));
String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
String b64u(List<int> b) => base64Url.encode(b).replaceAll('=', '');
Uint8List unb64u(String s) => base64Url.decode(base64Url.normalize(s));
const _abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
String randomCode(int n) => List.generate(n, (_) => _abc[_rng.nextInt(_abc.length)]).join();
String groupCode(String c) => [for (var i = 0; i < c.length; i += 4) c.substring(i, min(i + 4, c.length))].join('-');
String cleanCode(String s) => s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

Future<List<int>> hkdf(List<int> secret, String info) async =>
    (await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: SecretKey(secret), nonce: utf8.encode('humdono-v1'), info: utf8.encode(info))).extractBytes();

/// nonce(12) | ciphertext | tag(16)
Future<Uint8List> seal(List<int> key, List<int> data, String aad) async =>
    (await _gcm.encrypt(data, secretKey: SecretKey(key), nonce: randomBytes(12), aad: utf8.encode(aad))).concatenation();
Future<List<int>> unseal(List<int> key, List<int> box, String aad) =>
    _gcm.decrypt(SecretBox.fromConcatenation(box, nonceLength: 12, macLength: 16), secretKey: SecretKey(key), aad: utf8.encode(aad));

// The same for something large, away from the screen so that it stays smooth.
Future<Uint8List> _seal((List<int>, List<int>, String) a) => seal(a.$1, a.$2, a.$3);
Future<Uint8List> _unseal((List<int>, List<int>, String) a) async => Uint8List.fromList(await unseal(a.$1, a.$2, a.$3));
Future<Uint8List> sealFar(List<int> key, List<int> data, String aad) => compute(_seal, (key, data, aad));
Future<Uint8List> unsealFar(List<int> key, List<int> box, String aad) => compute(_unseal, (key, box, aad));

/// The two halves of a pairing. Side A showed the QR and side B scanned it.
/// Each direction has its own key and its own mailbox, both derived from the
/// secret inside the QR, so the server only ever sees random looking names.
class PairKeys {
  final List<int> sendKey, readKey;
  final String sendBox, readBox;
  PairKeys._(this.sendKey, this.readKey, this.sendBox, this.readBox);
  static Future<PairKeys> derive(List<int> secret, String side) async {
    final me = side, other = side == 'A' ? 'B' : 'A';
    return PairKeys._(await hkdf(secret, 'key $me'), await hkdf(secret, 'key $other'), hex(await hkdf(secret, 'box $me')), hex(await hkdf(secret, 'box $other')));
  }
  Future<Uint8List> lock(Map snapshot) => seal(sendKey, utf8.encode(jsonEncode(snapshot)), 'update');
  Future<Map<String, dynamic>> open(List<int> box) async => jsonDecode(utf8.decode(await unseal(readKey, box, 'update')));
}

/// Connecting two phones that may be far apart.
///
/// The link carries only a one-time secret. It names two mailboxes and locks
/// what goes through them: each phone's name and a fresh public key. The lasting
/// key is agreed from those keys (X25519), so somebody who finds the link later,
/// in a chat backup for example, still cannot read a single message.
class Invite {
  final List<int> secret, _keyA, _keyB;
  final String boxA, boxB;
  Invite._(this.secret, this._keyA, this._keyB, this.boxA, this.boxB);
  static Future<Invite> of(List<int> s) async =>
      Invite._(s, await hkdf(s, 'invite key A'), await hkdf(s, 'invite key B'), hex(await hkdf(s, 'invite box A')), hex(await hkdf(s, 'invite box B')));

  Future<Uint8List> lock(Map hello, String side) => seal(side == 'A' ? _keyA : _keyB, utf8.encode(jsonEncode(hello)), 'invite $side');
  Future<Map<String, dynamic>> open(List<int> box, String side) async => jsonDecode(utf8.decode(await unseal(side == 'A' ? _keyA : _keyB, box, 'invite $side')));

  static final _x = X25519();
  static Future<List<int>> publicOf(List<int> private) async => (await (await _x.newKeyPairFromSeed(private)).extractPublicKey()).bytes;

  /// The same on both phones, and only there.
  Future<List<int>> root({required List<int> private, required List<int> theirs, required String side}) async {
    final mine = await publicOf(private);
    final shared = await (await _x.sharedSecretKey(keyPair: await _x.newKeyPairFromSeed(private), remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519))).extractBytes();
    return hkdf([...shared, ...secret, ...side == 'A' ? mine : theirs, ...side == 'A' ? theirs : mine], 'pair root');
  }
}

/// Eight digits both phones can compare out loud.
Future<String> safetyCode(List<int> root) async {
  final b = await hkdf(root, 'safety code');
  final n = b.take(6).fold(0, (int a, x) => a * 256 + x) % 100000000;
  final s = n.toString().padLeft(8, '0');
  return '${s.substring(0, 4)} ${s.substring(4)}';
}

class WrongPassword implements Exception {}

Future<List<int>> _argon((String, List<int>) a) async =>
    (await DartArgon2id(memory: 19456, iterations: 2, parallelism: 1, hashLength: 32).deriveKeyFromPassword(password: a.$1, nonce: a.$2)).extractBytes();

/// The key that locks backups. It is random, and wrapped twice: once by the
/// password and once by the recovery code. Either one opens the backup, and
/// without both nobody can, us included.
class Vault {
  final List<int> key;
  final Map<String, dynamic> header;
  Vault(this.key, this.header);
  /// With [key] an existing one gets a new password and a new code.
  static Future<(Vault, String)> create(String password, {List<int>? key}) async {
    key ??= randomBytes(32);
    final salt = randomBytes(16), code = randomCode(20);
    final header = {
      'v': 1, 'salt': b64u(salt),
      'pw': b64u(await seal(await compute(_argon, (password, salt)), key, 'pw')),
      'rc': b64u(await seal(await hkdf(utf8.encode(code), 'recovery'), key, 'rc')),
    };
    return (Vault(key, header), code);
  }
  Map<String, dynamic> toJson() => {'k': b64u(key), 'h': header};
  factory Vault.fromJson(Map j) => Vault(unb64u(j['k']), Map<String, dynamic>.from(j['h']));
  Future<Uint8List> pack(Map<String, dynamic> docs) => compute(_pack, (key, header, docs));
  static Future<Uint8List> _pack((List<int>, Map<String, dynamic>, Map<String, dynamic>) a) async {
    final text = utf8.encode(jsonEncode(a.$3));
    return utf8.encode(jsonEncode({'humdono': 'backup', 'h': a.$2, if (!kIsWeb) 'z': 1, 'd': b64u(await seal(a.$1, kIsWeb ? text : gzip.encode(text), 'backup'))}));
  }

  /// What the server calls a photo or a bundle of old messages. It says
  /// nothing, and changes when the content does.
  static Future<String> partName(List<int> key, String what) async => hex(await hkdf(key, 'part $what')).substring(0, 32);

  /// [secret] may be the password or the recovery code. A known [key] needs neither.
  static Future<Map<String, dynamic>> unpack(List<int> file, String secret, {List<int>? key}) async {
    final Map j;
    try {
      j = jsonDecode(utf8.decode(file));
      if (j['humdono'] != 'backup' || j['h']['v'] != 1) throw const FormatException();
    } catch (_) {
      throw const FormatException('not a backup');
    }
    final text = await unsealFar(key ?? await open(j['h'], secret), unb64u(j['d']), 'backup');
    return jsonDecode(utf8.decode(j['z'] == 1 ? gzip.decode(text) : text));
  }

  /// The key itself, out of a [header].
  static Future<List<int>> open(Map h, String secret) async {
    final code = cleanCode(secret);
    if (code.length == 20) {
      try {
        return await unseal(await hkdf(utf8.encode(code), 'recovery'), unb64u(h['rc']), 'rc');
      } on SecretBoxAuthenticationError catch (_) {}
    }
    try {
      return await unseal(await compute(_argon, (secret, unb64u(h['salt']) as List<int>)), unb64u(h['pw']), 'pw');
    } on SecretBoxAuthenticationError catch (_) {
      throw WrongPassword();
    }
  }

  /// What the server may see to let somebody in. It is made from the password
  /// or the code by a one-way step, so it does not open anything.
  static Future<String> passProof(String password, String salt) async => hex(await hkdf(await compute(_argon, (password, unb64u(salt) as List<int>)), 'login'));
  static Future<String> codeProof(String code) async => hex(await hkdf(utf8.encode(cleanCode(code)), 'login code'));
}

Future<String> hashPin(String pin, String salt) async =>
    b64u(await (await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 20000, bits: 256).deriveKeyFromPassword(password: pin, nonce: utf8.encode(salt))).extractBytes());

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

/// Set at build time: --dart-define=SERVER_URL=https://...
/// Empty means the app is fully offline and hides everything that needs it.
const serverUrl = String.fromEnvironment('SERVER_URL');

class ServerError implements Exception {
  final int status;
  final String message;
  ServerError(this.status, this.message);
  bool get offline => status == 0;
}

class Server {
  final String base;
  final http.Client client;
  String? token;
  Server(this.base, {http.Client? client}) : client = client ?? http.Client();
  bool get on => base.isNotEmpty;

  Future<http.Response> _go(String method, String path, {List<int>? body, Map<String, String> headers = const {}, int wait = 20}) async {
    final req = http.Request(method, Uri.parse('$base/api/v1$path'))..headers.addAll({if (token != null) 'authorization': 'Bearer $token', ...headers});
    if (body != null) req.bodyBytes = body;
    final http.Response r;
    try {
      r = await http.Response.fromStream(await client.send(req).timeout(Duration(seconds: wait))).timeout(Duration(seconds: wait));
    } catch (_) {
      throw ServerError(0, 'offline');
    }
    if (r.statusCode >= 400) {
      String m = '';
      try {
        m = jsonDecode(r.body)['error'];
      } catch (_) {}
      throw ServerError(r.statusCode, m);
    }
    return r;
  }

  Future<Map<String, dynamic>?> content(int version) async {
    final r = await _go('GET', '/content', headers: {'if-none-match': '"$version"'});
    return r.statusCode == 304 ? null : jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<void> push(String box, List<int> data, {bool quiet = false}) => _go('POST', '/relay/$box${quiet ? '?quiet=1' : ''}', body: data);
  Future<List<(int, Uint8List)>> pull(String box) async =>
      [for (final m in jsonDecode((await _go('GET', '/relay/$box')).body)['messages']) (m['id'] as int, base64.decode(m['body']))];

  /// One line whenever something lands in the mailbox. Ends when the
  /// connection does; the caller decides when to try again.
  Stream<String> live(String box) async* {
    final http.StreamedResponse r;
    try {
      r = await client.send(http.Request('GET', Uri.parse('$base/api/v1/relay/$box/live'))).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ServerError(0, 'offline');
    }
    if (r.statusCode != 200) throw ServerError(r.statusCode, '');
    // The server says something at least every 40 seconds. Silence means the
    // connection is dead, even if the phone has not noticed.
    yield* r.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 95));
  }

  Future<void> ack(String box, int upto) => _go('DELETE', '/relay/$box/$upto');

  Future<void> putBackup(String id, String write, List<int> data) => _go('PUT', '/backup/$id', body: data, headers: {'x-write-token': write}, wait: 90);
  Future<Uint8List> getBackup(String id) async => (await _go('GET', '/backup/$id', wait: 90)).bodyBytes;
  Future<void> deleteBackup(String id, String write) => _go('DELETE', '/backup/$id', headers: {'x-write-token': write});

  Future<Map<String, dynamic>> _json(String method, String path, Map body, [String? write]) async =>
      jsonDecode(utf8.decode((await _go(method, path, body: utf8.encode(jsonEncode(body)), headers: {'content-type': 'application/json', 'x-write-token': ?write})).bodyBytes));
  Future<String> loginSalt(String email) async => (await _json('POST', '/account/salt', {'email': email}))['salt'];
  Future<Map<String, dynamic>> login(Map proof) => _json('POST', '/account/login', proof);
  Future<void> putLogin(String write, Map login) => _json('PUT', '/account', login, write);
  Future<void> seenLogin(String write) => _go('GET', '/account', headers: {'x-write-token': write});
  Future<void> dropLogin(String write) => _go('DELETE', '/account', headers: {'x-write-token': write});

  Future<Map<String, dynamic>> latest() async {
    final j = jsonDecode(utf8.decode((await _go('GET', '/app')).bodyBytes)) as Map;
    return j['code'] is int && j['version'] is String ? {'code': j['code'], 'version': j['version']} : {};
  }

  Future<Set<String>> parts(String id, String write) async => {...List<String>.from(jsonDecode((await _go('GET', '/backup/$id/parts', headers: {'x-write-token': write})).body)['parts'])};
  Future<void> putPart(String id, String write, String name, List<int> data) => _go('PUT', '/backup/$id/parts/$name', body: data, headers: {'x-write-token': write}, wait: 120);
  Future<Uint8List> getPart(String id, String name) async => (await _go('GET', '/backup/$id/parts/$name', wait: 120)).bodyBytes;
  Future<void> dropPart(String id, String write, String name) => _go('DELETE', '/backup/$id/parts/$name', headers: {'x-write-token': write});

  /// A locked photo on its way to the partner's phone.
  Future<void> putBlob(String id, List<int> data) => _go('PUT', '/blob/$id', body: data, wait: 120);
  Future<Uint8List> getBlob(String id) async => (await _go('GET', '/blob/$id', wait: 120)).bodyBytes;
  Future<void> dropBlob(String id) => _go('DELETE', '/blob/$id');

  Future<(String, int)> redeem(String code) async {
    final j = jsonDecode((await _go('POST', '/premium/redeem', body: utf8.encode(jsonEncode({'code': code})))).body);
    return (j['token'] as String, j['expiresAt'] as int);
  }

  Future<void> stats(List<Map<String, dynamic>> events) => _go('POST', '/stats', body: utf8.encode(jsonEncode({'events': events})));
  Future<void> feedback(String kind, String text, Map<String, String> about, {String? person}) => _go('POST', '/feedback', body: utf8.encode(jsonEncode({'kind': kind, 'text': text, ...about, 'person': ?person})));

  /// The email someone chose to give us, so that we can help them.
  Future<void> putPerson(String key, String email, Map<String, String> about) => _go('PUT', '/person/$key', body: utf8.encode(jsonEncode({'email': email, ...about})));
  Future<void> seenPerson(String key, Map<String, String> about) => _go('POST', '/person/$key', body: utf8.encode(jsonEncode(about)));
  Future<void> dropPerson(String key) => _go('DELETE', '/person/$key');
}

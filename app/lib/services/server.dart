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

  Future<http.Response> _go(String method, String path, {List<int>? body, Map<String, String> headers = const {}}) async {
    final req = http.Request(method, Uri.parse('$base/api/v1$path'))..headers.addAll({if (token != null) 'authorization': 'Bearer $token', ...headers});
    if (body != null) req.bodyBytes = body;
    final http.Response r;
    try {
      r = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 20)));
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

  Future<void> putBackup(String id, String write, List<int> data) => _go('PUT', '/backup/$id', body: data, headers: {'x-write-token': write});
  Future<Uint8List> getBackup(String id) async => (await _go('GET', '/backup/$id')).bodyBytes;
  Future<void> deleteBackup(String id, String write) => _go('DELETE', '/backup/$id', headers: {'x-write-token': write});

  Future<(String, int)> redeem(String code) async {
    final j = jsonDecode((await _go('POST', '/premium/redeem', body: utf8.encode(jsonEncode({'code': code})))).body);
    return (j['token'] as String, j['expiresAt'] as int);
  }

  Future<void> stats(List<Map<String, dynamic>> events) => _go('POST', '/stats', body: utf8.encode(jsonEncode({'events': events})));
  Future<void> feedback(String kind, String text, String build) => _go('POST', '/feedback', body: utf8.encode(jsonEncode({'kind': kind, 'text': text, 'build': build})));
}

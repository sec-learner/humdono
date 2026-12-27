import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android's side of "something came for you" while the app is closed: a
/// push through Google, or one quiet connection where that is not possible, and
/// a check every 15 minutes behind both. None can open a message: only the mailbox name is handed
/// over, never a key.
class Watch {
  static const _ch = MethodChannel('humdono/watch');
  String? _last;
  Future<void> set({String? url, String title = '', String body = '', String quiet = '', bool instant = true}) async {
    final sig = url == null ? null : '$url|$title|$body|$quiet|$instant';
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || (sig == _last && sig != null)) return;
    _last = sig;
    try {
      await _ch.invokeMethod('set', url == null ? null : {'url': url, 'title': title, 'body': body, 'quiet': quiet, 'instant': instant});
    } on MissingPluginException {/* tests */} on PlatformException catch (e) {
      debugPrint('watch: $e');
    }
  }

  static Future<bool> _ask(String m, bool or) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return or;
    try {
      return await _ch.invokeMethod<bool>(m) ?? or;
    } catch (_) {
      return or;
    }
  }

  /// Whether the phone lets the app keep its connection while it sleeps.
  static Future<bool> batteryFree() => _ask('batteryFree', true);
  static Future<bool> connected() => _ask('connected', true);
  static Future<void> askBattery() => _ask('askBattery', true);
}

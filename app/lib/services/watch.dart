import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android's own background worker asks the relay "is anything waiting?" about
/// twice an hour and shows a neutral notification. It cannot open the update:
/// only the mailbox name is handed over, never a key.
class Watch {
  static const _ch = MethodChannel('humdono/watch');
  String? _last;
  Future<void> set({String? url, String title = '', String body = ''}) async {
    final sig = url == null ? null : '$url|$title|$body';
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || (sig == _last && sig != null)) return;
    _last = sig;
    try {
      await _ch.invokeMethod('set', url == null ? null : {'url': url, 'title': title, 'body': body});
    } on MissingPluginException {/* tests */} on PlatformException catch (e) {
      debugPrint('watch: $e');
    }
  }
}

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Handing files to the phone: the save box, a chosen folder, the gallery.
class Files {
  static const _ch = MethodChannel('humdono/files');
  static bool get can => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// A place for a file on its way out. [use] gets the path; nothing stays.
  static Future<T> passing<T>(String name, Future<T> Function(String path) use) async {
    final d = await (await getTemporaryDirectory()).createTemp('out');
    try {
      return await use(p.join(d.path, name));
    } finally {
      await d.delete(recursive: true);
    }
  }

  /// Null when the person changed their mind.
  static Future<String?> saveAs(String path, {String mime = 'application/octet-stream'}) => _ch.invokeMethod<String>('saveAs', {'path': path, 'name': p.basename(path), 'mime': mime});
  static Future<String?> folder() => _ch.invokeMethod<String>('folder');
  static Future<String> intoFolder(String tree, String path, {List<String> old = const []}) async => (await _ch.invokeMethod<String>('intoFolder', {'tree': tree, 'path': path, 'name': p.basename(path), 'old': old}))!;

  static Future<bool> gallery(Uint8List data, String name, String mime) => passing(name, (path) async {
        await File(path).writeAsBytes(data);
        return await _ch.invokeMethod<bool>('gallery', {'path': path, 'name': name, 'mime': mime}) == true || await saveAs(path, mime: mime) != null;
      });

  /// Whether the app came from the Play Store, which then brings its updates.
  static Future<bool> fromPlay() async {
    try {
      return can && await _ch.invokeMethod<bool>('store') == true;
    } catch (_) {
      return false;
    }
  }

  /// Like "Xiaomi 23053RN02A, Android 14". Goes along with a problem report.
  static Future<String> phone() async {
    if (!can) return '';
    try {
      return await _ch.invokeMethod<String>('phone') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// A web page, in the phone's own browser.
  static Future<bool> open(String url) async {
    try {
      return can && await _ch.invokeMethod<bool>('open', {'url': url}) == true;
    } catch (_) {
      return false;
    }
  }

  /// Those the phone cannot draw.
  static Future<Set<String>> missing(List<String> emoji) async {
    if (!can) return const {};
    try {
      return {...?await _ch.invokeListMethod<String>('glyphs', emoji)};
    } catch (_) {
      return const {};
    }
  }
}

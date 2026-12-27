import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A photo that moves: whole JPEG frames one after another, in full colour.
/// A GIF has only 256 colours, and that is what made these look grainy.
/// Layout: "HDM1", number of frames, then for each a wait in 1/100 s (one
/// byte) and a length (four bytes), then the frames.
class Movie {
  final List<Uint8List> frames;
  final List<int> waits;
  Movie(this.frames, this.waits);

  static bool looksLike(Uint8List b) => b.length > 10 && b[0] == 0x48 && b[1] == 0x44 && b[2] == 0x4d && b[3] == 0x31;
  static Movie? read(Uint8List b) {
    if (!looksLike(b)) return null;
    final d = ByteData.sublistView(b), n = b[4], frames = <Uint8List>[], waits = <int>[];
    var at = 5 + n * 5;
    if (n == 0 || at > b.length) return null;
    for (var i = 0; i < n; i++) {
      final len = d.getUint32(6 + i * 5);
      if (len == 0 || at + len > b.length) return null;
      waits.add(b[5 + i * 5].clamp(2, 255));
      frames.add(Uint8List.sublistView(b, at, at + len));
      at += len;
    }
    return Movie(frames, waits);
  }

  Uint8List write() {
    final o = BytesBuilder(copy: false)..add([0x48, 0x44, 0x4d, 0x31, frames.length]);
    for (var i = 0; i < frames.length; i++) {
      o.add([waits[i], ...(ByteData(4)..setUint32(0, frames[i].length)).buffer.asUint8List()]);
    }
    frames.forEach(o.add);
    return o.takeBytes();
  }
}

/// Any photo of the chat as an image, moving or not.
ImageProvider picOf(Uint8List b, {int? sharp}) => Movie.looksLike(b) ? MoviePic(b, sharp) : ResizeImage.resizeIfNeeded(sharp, null, MemoryImage(b));

class MoviePic extends ImageProvider<MoviePic> {
  final Uint8List bytes;
  final int? sharp;
  const MoviePic(this.bytes, this.sharp);
  @override
  Future<MoviePic> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(MoviePic key, ImageDecoderCallback decode) => MultiFrameImageStreamCompleter(codec: _open(), scale: 1);
  Future<ui.Codec> _open() async => _MovieCodec(Movie.read(bytes) ?? (throw const FormatException('not a moving photo')), sharp);
  @override
  bool operator ==(Object other) => other is MoviePic && identical(other.bytes, bytes) && other.sharp == sharp;
  @override
  int get hashCode => Object.hash(identityHashCode(bytes), sharp);
}

/// Decodes one frame at a time, so a long one needs no more memory.
class _MovieCodec implements ui.Codec {
  final Movie m;
  final int? sharp;
  int _at = 0;
  _MovieCodec(this.m, this.sharp);
  @override
  int get frameCount => m.frames.length;
  @override
  int get repetitionCount => -1;
  @override
  Future<ui.FrameInfo> getNextFrame() async {
    final i = _at;
    _at = (_at + 1) % m.frames.length;
    final buffer = await ui.ImmutableBuffer.fromUint8List(m.frames[i]);
    final c = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) => sharp == null || sharp! >= w ? ui.TargetImageSize(width: w, height: h) : ui.TargetImageSize(width: sharp, height: (h * sharp! / w).round().clamp(1, h)));
    final f = await c.getNextFrame();
    c.dispose();
    return _Frame(f.image, Duration(milliseconds: m.waits[i] * 10));
  }

  @override
  void dispose() {}
}

class _Frame implements ui.FrameInfo {
  @override
  final ui.Image image;
  @override
  final Duration duration;
  _Frame(this.image, this.duration);
}

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'movie.dart';

part 'photo_fx.dart';
part 'photo_looks.dart';

/// A picture as plain red, green, blue, alpha bytes. Everything here happens
/// on the phone; no picture is given to anybody to be changed.
class Raster {
  final Uint8List px;
  final int w, h;
  Raster(this.px, this.w, this.h);
  Raster.empty(this.w, this.h) : px = Uint8List(w * h * 4);
}

/// Reads any picture the phone can, the right way up and no larger than
/// [side]. Only the dots are kept: no place, no time, no camera name.
Future<Raster> readPhoto(Uint8List file, int side) async {
  // One that moves is taken by its first frame.
  final buffer = await ui.ImmutableBuffer.fromUint8List(Movie.read(file)?.frames.first ?? file);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    final k = min(1.0, side / max(w, h));
    return ui.TargetImageSize(width: max(1, (w * k).round()), height: max(1, (h * k).round()));
  });
  final f = (await codec.getNextFrame()).image;
  codec.dispose();
  final d = await f.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final r = Raster(d!.buffer.asUint8List(), f.width, f.height);
  f.dispose();
  // See-through parts would turn black as a photo.
  for (var i = 0; i < r.px.length; i += 4) {
    final a = r.px[i + 3];
    if (a == 255) continue;
    for (var c = 0; c < 3; c++) {
      r.px[i + c] = (r.px[i + c] * a + 255 * (255 - a)) ~/ 255;
    }
    r.px[i + 3] = 255;
  }
  return r;
}

const looks = ['none', 'clear', 'soft', 'portrait', 'film', 'golden', 'cinema', 'rose', 'monsoon', 'moon', 'leak', 'instant', 'old', 'bw', 'noir', 'paint', 'water', 'sketch', 'charcoal', 'crayon', 'cartoon', 'glass', 'pop', 'neon', 'pixel'];
const motions = ['none', 'depth', 'zoom', 'hearts', 'petals', 'leaves', 'bokeh', 'rays', 'candle', 'fireflies', 'rain', 'mist', 'snow', 'water', 'bubbles', 'sparkle', 'confetti', 'fireworks', 'beat', 'rainbow', 'film'];
const frames = ['none', 'polaroid', 'hearts', 'roses', 'genda', 'velvet', 'wood', 'gold', 'gallery', 'scrap', 'torn', 'lights', 'neon', 'filmstrip', 'stamp'];
const steps = 20;

typedef Made = ({Uint8List data, String type, int w, int h, String thumb});

/// The finished photo: JPEG, or a [Movie] of [side] dots when it moves.
Future<Made> makePhoto(Raster r, {String look = 'none', String motion = 'none', String frame = 'none', int side = 620, Raster? ink}) => compute(_make, (r, look, motion, frame, side, ink));

/// What was drawn on the photo: over its look, so that red stays red on a
/// black and white one, and under its frame.
Raster _inked(Raster r, Raster? ink) {
  if (ink == null) return r;
  final k = ink.w == r.w && ink.h == r.h ? ink : _clear(ink, r.w, r.h);
  return _each(r, (i, x, y, p, at) {
    final a = k.px[at + 3];
    if (a == 0) return;
    for (var c = 0; c < 3; c++) {
      p[at + c] = (p[at + c] * (255 - a) + k.px[at + c] * a) ~/ 255;
    }
  });
}

/// Like [_scaled], for a sheet that is mostly see-through.
Raster _clear(Raster r, int w, int h) {
  final o = Raster.empty(w, h);
  for (var y = 0; y < h; y++) {
    final a = y * r.h ~/ h, b = max(a + 1, (y + 1) * r.h ~/ h);
    for (var x = 0; x < w; x++) {
      final c = x * r.w ~/ w, d = max(c + 1, (x + 1) * r.w ~/ w), q = (y * w + x) * 4;
      var n = 0, all = 0, s0 = 0, s1 = 0, s2 = 0;
      for (var j = a; j < b; j++) {
        for (var i = c, p = (j * r.w + c) * 4; i < d; i++, p += 4) {
          final v = r.px[p + 3];
          s0 += r.px[p] * v;
          s1 += r.px[p + 1] * v;
          s2 += r.px[p + 2] * v;
          all += v;
          n++;
        }
      }
      if (all == 0) continue;
      o.px[q] = s0 ~/ all;
      o.px[q + 1] = s1 ~/ all;
      o.px[q + 2] = s2 ~/ all;
      o.px[q + 3] = all ~/ n;
    }
  }
  return o;
}

/// For other apps, which only know GIF.
Future<Uint8List> toGif(Uint8List movie) => compute(_toGif, movie);
Uint8List _toGif(Uint8List b) {
  final m = Movie.read(b)!;
  return _gif([
    for (final f in m.frames)
      if (img.decodeJpg(f)!.convert(numChannels: 4) case final i) shrink(Raster(i.getBytes(order: img.ChannelOrder.rgba), i.width, i.height), 440),
  ], m.waits);
}

/// The frames as one file, and never more than the server takes.
Made _movie(List<Raster> f, List<int> waits, String thumb) {
  for (var q = 86; ; q -= 8) {
    final b = Movie([for (final r in f) _jpg(r, q)], waits).write();
    if (b.length < 2600000 || q < 50) return (data: b, type: 'mov', w: f.first.w, h: f.first.h, thumb: thumb);
  }
}

Future<Raster> lookOf(Raster r, String look, [String frame = 'none']) => compute(_look, (r, look, frame));

/// Several photos that melt into one another.
Future<Made> makeShow(List<Raster> all) => compute(_show, all);

Raster _look((Raster, String, String) a) => framed(styled(a.$1, a.$2), a.$3);
Made _make((Raster, String, String, String, int, Raster?) a) {
  if (a.$3 == 'none') {
    final r = framed(_inked(styled(a.$1, a.$2), a.$6), a.$4);
    return (data: _jpg(r, 82), type: 'jpg', w: r.w, h: r.h, thumb: _thumb(r));
  }
  final base = _inked(styled(shrink(a.$1, a.$4 == 'none' ? a.$5 : a.$5 * 11 ~/ 12), a.$2), a.$6), over = _Over(base.w, base.h, a.$4);
  return _movie([for (var i = 0; i < steps; i++) over.on(moved(base, a.$3, i / steps))], List.filled(steps, 6), _thumb(over.on(base)));
}

/// A frame that stays still while the photo inside it moves. Framing a black
/// and a white picture shows how much of the photo each dot lets through.
class _Over {
  final int w, h;
  final String frame;
  late final Raster dark = framed(_plain(0), frame), light = framed(_plain(255), frame);
  _Over(this.w, this.h, this.frame);
  Raster _plain(int v) => Raster(Uint8List(w * h * 4)..fillRange(0, w * h * 4, v), w, h);
  Raster on(Raster r) {
    if (frame == 'none') return r;
    final o = Raster(Uint8List.fromList(dark.px), dark.w, dark.h), x0 = (o.w - w) ~/ 2, y0 = frame == 'polaroid' ? x0 : (o.h - h) ~/ 2;
    for (var y = 0; y < h; y++) {
      for (var x = 0, p = y * w * 4, q = ((y + y0) * o.w + x0) * 4; x < w; x++, p += 4, q += 4) {
        for (var c = 0; c < 3; c++) {
          o.px[q + c] = _c(dark.px[q + c] + (light.px[q + c] - dark.px[q + c]) * r.px[p + c] / 255);
        }
      }
    }
    return o;
  }
}

Made _show(List<Raster> all) {
  final w = 600, h = all.first.h >= all.first.w ? 750 : 480, p = [for (final r in all) _cover(r, w, h)];
  final out = <Raster>[], wait = <int>[];
  for (var i = 0; i < p.length; i++) {
    out.add(p[i]);
    wait.add(110);
    final n = p[(i + 1) % p.length];
    for (final k in const [.12, .3, .5, .7, .88]) {
      out.add(Raster(Uint8List.fromList([for (var j = 0; j < p[i].px.length; j++) (p[i].px[j] * (1 - k) + n.px[j] * k).round()]), w, h));
      wait.add(6);
    }
  }
  return _movie(out, wait, _thumb(p.first));
}

img.Image _img(Raster r) => img.Image.fromBytes(width: r.w, height: r.h, bytes: r.px.buffer, bytesOffset: r.px.offsetInBytes, numChannels: 4);
Uint8List _jpg(Raster r, int q) => img.encodeJpg(_img(r), quality: q);

/// A tiny blur shown until the photo is here.
String _thumb(Raster r) => String.fromCharCodes(_b64(_jpg(shrink(r, 20), 50)));
List<int> _b64(Uint8List b) => Uri.dataFromBytes(b).toString().split(',').last.codeUnits;

Raster shrink(Raster r, int side) {
  if (max(r.w, r.h) <= side) return r;
  final k = side / max(r.w, r.h);
  return _scaled(r, max(1, (r.w * k).round()), max(1, (r.h * k).round()));
}

/// Each new dot is the mean of the old ones it covers.
Raster _scaled(Raster r, int w, int h, [double x0 = 0, double y0 = 0, double? sw, double? sh]) {
  final o = Raster.empty(w, h), fx = (sw ?? r.w) / w, fy = (sh ?? r.h) / h;
  for (var y = 0; y < h; y++) {
    final a = (y0 + y * fy).floor().clamp(0, r.h - 1), b = max(a + 1, (y0 + (y + 1) * fy).floor()).clamp(1, r.h);
    for (var x = 0; x < w; x++) {
      final c = (x0 + x * fx).floor().clamp(0, r.w - 1), d = max(c + 1, (x0 + (x + 1) * fx).floor()).clamp(1, r.w);
      var n = 0, s0 = 0, s1 = 0, s2 = 0;
      for (var j = a; j < b; j++) {
        for (var i = c, p = (j * r.w + c) * 4; i < d; i++, p += 4) {
          s0 += r.px[p];
          s1 += r.px[p + 1];
          s2 += r.px[p + 2];
          n++;
        }
      }
      final q = (y * w + x) * 4;
      o.px[q] = s0 ~/ n;
      o.px[q + 1] = s1 ~/ n;
      o.px[q + 2] = s2 ~/ n;
      o.px[q + 3] = 255;
    }
  }
  return o;
}

Raster _cover(Raster r, int w, int h) {
  final k = min(r.w / w, r.h / h), sw = w * k, sh = h * k;
  return _scaled(r, w, h, (r.w - sw) / 2, (r.h - sh) / 2, sw, sh);
}

int _c(num v) => v < 0 ? 0 : v > 255 ? 255 : v.toInt();
Float32List _gray(Raster r) {
  final g = Float32List(r.w * r.h);
  for (var i = 0, p = 0; i < g.length; i++, p += 4) {
    g[i] = r.px[p] * .299 + r.px[p + 1] * .587 + r.px[p + 2] * .114;
  }
  return g;
}

/// Box blur, twice, which is close to a soft lens.
Float32List _blur(Float32List s, int w, int h, int rad) {
  var a = s;
  for (var pass = 0; pass < 2; pass++) {
    for (final across in [true, false]) {
      final o = Float32List(a.length), n = across ? w : h, m = across ? h : w, step = across ? 1 : w, line = across ? w : 1;
      for (var l = 0; l < m; l++) {
        final at = l * line;
        var sum = 0.0;
        for (var i = -rad; i <= rad; i++) {
          sum += a[at + i.clamp(0, n - 1) * step];
        }
        for (var i = 0; i < n; i++) {
          o[at + i * step] = sum / (rad * 2 + 1);
          sum += a[at + min(n - 1, i + rad + 1) * step] - a[at + max(0, i - rad) * step];
        }
      }
      a = o;
    }
  }
  return a;
}

Float32List _edges(Float32List g, int w, int h) {
  final o = Float32List(g.length);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1, i = y * w + 1; x < w - 1; x++, i++) {
      final a = g[i - w - 1], b = g[i - w], c = g[i - w + 1], d = g[i - 1], e = g[i + 1], f = g[i + w - 1], k = g[i + w], m = g[i + w + 1];
      final gx = c + 2 * e + m - a - 2 * d - f, gy = f + 2 * k + m - a - 2 * b - c;
      o[i] = sqrt(gx * gx + gy * gy);
    }
  }
  return o;
}

/// Kuwahara: every dot takes the mean of its calmest neighbourhood. Flat areas
/// become flat and borders stay sharp, as with a brush.
Raster _brush(Raster r, int rad) {
  final w = r.w, h = r.h, W = w + 1;
  final s = [for (var i = 0; i < 4; i++) Float64List(W * (h + 1))];
  for (var y = 0; y < h; y++) {
    final run = [0.0, 0.0, 0.0, 0.0];
    for (var x = 0; x < w; x++) {
      final p = (y * w + x) * 4, a = r.px[p], b = r.px[p + 1], c = r.px[p + 2], g = a * .299 + b * .587 + c * .114;
      run[0] += a;
      run[1] += b;
      run[2] += c;
      run[3] += g * g;
      final q = (y + 1) * W + x + 1;
      for (var i = 0; i < 4; i++) {
        s[i][q] = s[i][q - W] + run[i];
      }
    }
  }
  final o = Raster.empty(w, h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var best = double.infinity, m0 = 0.0, m1 = 0.0, m2 = 0.0;
      for (var k = 0; k < 4; k++) {
        final x0 = max(0, k.isEven ? x - rad : x), x1 = min(w, (k.isEven ? x : x + rad) + 1), y0 = max(0, k < 2 ? y - rad : y), y1 = min(h, (k < 2 ? y : y + rad) + 1);
        final n = (x1 - x0) * (y1 - y0), a = y0 * W + x0, b = y0 * W + x1, c = y1 * W + x0, d = y1 * W + x1;
        final v0 = (s[0][d] - s[0][b] - s[0][c] + s[0][a]) / n, v1 = (s[1][d] - s[1][b] - s[1][c] + s[1][a]) / n, v2 = (s[2][d] - s[2][b] - s[2][c] + s[2][a]) / n;
        final g = v0 * .299 + v1 * .587 + v2 * .114, v = (s[3][d] - s[3][b] - s[3][c] + s[3][a]) / n - g * g;
        if (v < best) {
          best = v;
          m0 = v0;
          m1 = v1;
          m2 = v2;
        }
      }
      final p = (y * w + x) * 4;
      o.px[p] = _c(m0);
      o.px[p + 1] = _c(m1);
      o.px[p + 2] = _c(m2);
      o.px[p + 3] = 255;
    }
  }
  return o;
}

Raster _each(Raster r, void Function(int i, int x, int y, Uint8List p, int at) f) {
  final o = Raster(Uint8List.fromList(r.px), r.w, r.h);
  for (var y = 0, i = 0; y < r.h; y++) {
    for (var x = 0; x < r.w; x++, i++) {
      f(i, x, y, o.px, i * 4);
    }
  }
  return o;
}

double _smooth(double a, double b, double v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _corner(int x, int y, int w, int h) {
  final a = x / w * 2 - 1, b = y / h * 2 - 1;
  return _smooth(.5, 1.9, a * a + b * b);
}

void _grade(Uint8List p, int at, {double sat = 1, double contrast = 1, double dark = 0}) {
  final g = p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114;
  for (var c = 0; c < 3; c++) {
    p[at + c] = _c(((g + (p[at + c] - g) * sat - 128) * contrast + 128) * (1 - dark));
  }
}

const _bayer = [-2, 0, -2, 1, 1, -1, 2, -1, -2, 1, -2, 0, 2, -1, 1, -1];

/// All frames share one set of 256 colours: smaller, and nothing flickers.
Uint8List _gif(List<Raster> f, List<int> waits) {
  final count = Int32List(32768);
  for (final r in f) {
    for (var i = 0; i < r.px.length; i += 12) {
      count[(r.px[i] >> 3) << 10 | (r.px[i + 1] >> 3) << 5 | r.px[i + 2] >> 3]++;
    }
  }
  final all = [for (var i = 0; i < 32768; i++) if (count[i] > 0) i];
  int ch(int c, int k) => (c >> (10 - 5 * k)) & 31;
  // Median cut: keep splitting the box whose colours differ the most.
  final boxes = [all];
  (double, int) spread(List<int> b) {
    var best = 0.0, axis = 0, n = 0;
    for (final c in b) {
      n += count[c];
    }
    for (var k = 0; k < 3; k++) {
      var lo = 31, hi = 0;
      for (final c in b) {
        lo = min(lo, ch(c, k));
        hi = max(hi, ch(c, k));
      }
      if (hi - lo > best) {
        best = (hi - lo).toDouble();
        axis = k;
      }
    }
    return (best * sqrt(n), axis);
  }

  final score = [spread(all)];
  while (boxes.length < 256) {
    var m = 0;
    for (var i = 1; i < boxes.length; i++) {
      if (score[i].$1 > score[m].$1) m = i;
    }
    if (score[m].$1 == 0) break;
    final b = boxes[m], k = score[m].$2;
    b.sort((x, y) => ch(x, k) - ch(y, k));
    final half = b.fold(0, (int n, c) => n + count[c]) / 2;
    var n = 0, cut = 0;
    while (cut < b.length - 1 && (n += count[b[cut]]) < half) {
      cut++;
    }
    cut = max(1, cut);
    boxes[m] = b.sublist(0, cut);
    boxes.add(b.sublist(cut));
    score[m] = spread(boxes[m]);
    score.add(spread(boxes.last));
  }
  final pal = img.PaletteUint8(256, 3), rgb = <List<int>>[];
  for (var i = 0; i < boxes.length; i++) {
    final s = [0, 0, 0];
    var n = 0;
    for (final c in boxes[i]) {
      n += count[c];
      for (var k = 0; k < 3; k++) {
        s[k] += (ch(c, k) * 8 + 4) * count[c];
      }
    }
    rgb.add([for (final v in s) v ~/ max(1, n)]);
    pal.setRgb(i, rgb[i][0], rgb[i][1], rgb[i][2]);
  }
  final near = Int16List(32768)..fillRange(0, 32768, -1);
  int index(int c) {
    if (near[c] >= 0) return near[c];
    var best = 1 << 30, at = 0;
    for (var i = 0; i < rgb.length; i++) {
      final a = ch(c, 0) * 8 + 4 - rgb[i][0], b = ch(c, 1) * 8 + 4 - rgb[i][1], d = ch(c, 2) * 8 + 4 - rgb[i][2], e = 2 * a * a + 4 * b * b + d * d;
      if (e < best) {
        best = e;
        at = i;
      }
    }
    return near[c] = at;
  }

  final g = img.GifEncoder(repeat: 0);
  for (var k = 0; k < f.length; k++) {
    final r = f[k], idx = Uint8List(r.w * r.h);
    for (var i = 0, p = 0; i < idx.length; i++, p += 4) {
      // A fixed fine pattern hides the steps between colours without flicker.
      final d = _bayer[(i ~/ r.w & 3) << 2 | (i % r.w & 3)];
      idx[i] = index((_c(r.px[p] + d) >> 3) << 10 | (_c(r.px[p + 1] + d) >> 3) << 5 | _c(r.px[p + 2] + d) >> 3);
    }
    g.addFrame(img.Image.fromBytes(width: r.w, height: r.h, bytes: idx.buffer, numChannels: 1, palette: pal, withPalette: true), duration: waits[k]);
  }
  return g.finish()!;
}

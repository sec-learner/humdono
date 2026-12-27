import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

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
  final buffer = await ui.ImmutableBuffer.fromUint8List(file);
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

const looks = ['none', 'cartoon', 'sketch', 'crayon', 'paint', 'pop', 'neon', 'pixel', 'golden', 'moon', 'old', 'bw'];
const motions = ['none', 'hearts', 'petals', 'sparkle', 'beat', 'snow', 'rainbow'];
const frames = ['none', 'polaroid', 'hearts'];

typedef Made = ({Uint8List data, String type, int w, int h, String thumb});

/// The finished photo: JPEG, or GIF when it moves.
Future<Made> makePhoto(Raster r, {String look = 'none', String motion = 'none', String frame = 'none'}) => compute(_make, (r, look, motion, frame));
Future<Raster> lookOf(Raster r, String look, [String frame = 'none']) => compute(_look, (r, look, frame));

/// Several photos that melt into one another.
Future<Made> makeShow(List<Raster> all) => compute(_show, all);

Raster _look((Raster, String, String) a) => framed(styled(a.$1, a.$2), a.$3);
Made _make((Raster, String, String, String) a) {
  if (a.$3 == 'none') {
    final r = _look((a.$1, a.$2, a.$4));
    return (data: _jpg(r, 82), type: 'jpg', w: r.w, h: r.h, thumb: _thumb(r));
  }
  final base = framed(styled(shrink(a.$1, 340), a.$2), a.$4);
  return _gif([for (var i = 0; i < 12; i++) moved(base, a.$3, i / 12)], 9, _thumb(base));
}

Made _show(List<Raster> all) {
  final w = 300, h = all.first.h >= all.first.w ? 375 : 240, p = [for (final r in all) _cover(r, w, h)];
  final out = <Raster>[], wait = <int>[];
  for (var i = 0; i < p.length; i++) {
    out.add(p[i]);
    wait.add(110);
    final n = p[(i + 1) % p.length];
    for (final k in [.33, .66]) {
      out.add(Raster(Uint8List.fromList([for (var j = 0; j < p[i].px.length; j++) (p[i].px[j] * (1 - k) + n.px[j] * k).round()]), w, h));
      wait.add(8);
    }
  }
  return _gif(out, 0, _thumb(p.first), wait);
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

Raster styled(Raster r, String look) {
  final w = r.w, h = r.h, big = max(w, h), unit = big / 1000;
  switch (look) {
    case 'cartoon':
      final flat = _brush(_brush(r, max(2, (4 * unit).round())), max(1, (3 * unit).round()));
      final e = _edges(_blur(_gray(r), w, h, max(1, (1.6 * unit).round())), w, h);
      return _each(flat, (i, x, y, p, at) {
        final g = p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114;
        // Five steps of light with soft borders, stronger colour, ink lines.
        final s = g / 255 * 5, lit = (s.floor() + _smooth(.35, .65, s - s.floor())) / 5 * 255, k = (lit * .75 + g * .25 + 8) / max(8.0, g), ink = 1 - _smooth(38, 95, e[i]) * .85;
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c((lit + (p[at + c] - g) * k * 1.45) * ink);
        }
      });
    case 'sketch' || 'crayon':
      final g = _gray(r), soft = _blur(g, w, h, max(2, (9 * unit).round())), rnd = Random(3);
      return _each(r, (i, x, y, p, at) {
        // Light divided by its own surroundings leaves only the lines.
        final line = min(1.0, g[i] / max(1.0, soft[i])), v = pow(line, look == 'sketch' ? 2.6 : 2.0) * (.86 + .14 * g[i] / 255), paper = rnd.nextDouble() * 7;
        for (var c = 0; c < 3; c++) {
          p[at + c] = look == 'sketch' ? _c(252 * v - paper - c * 3) : _c((p[at + c] * .55 + 255 * .45 + (p[at + c] - g[i]) * .7) * v - paper);
        }
      });
    case 'paint':
      final a = _brush(r, max(3, (8 * unit).round()));
      return _each(a, (i, x, y, p, at) => _grade(p, at, sat: 1.3, contrast: 1.08));
    case 'pop':
      final g = _blur(_gray(r), w, h, max(1, (1.5 * unit).round())), cell = max(3.0, 9 * unit);
      const tones = [[43, 22, 88], [214, 40, 106], [255, 176, 32], [255, 241, 214]];
      return _each(r, (i, x, y, p, at) {
        final v = (g[i] / 255 * 3.4).clamp(0.0, 2.999), t = v.floor(), f = v - t;
        final dx = (x + (y ~/ cell).isOdd.hashCode % 2 * cell / 2) % cell - cell / 2, dy = y % cell - cell / 2;
        // Dots of the lighter tone grow until they fill it.
        final c = tones[sqrt(dx * dx + dy * dy) < f * cell * .72 ? t + 1 : t];
        p[at] = c[0];
        p[at + 1] = c[1];
        p[at + 2] = c[2];
      });
    case 'neon':
      final e = _edges(_blur(_gray(r), w, h, max(1, (2 * unit).round())), w, h), glow = _blur(e, w, h, max(2, (7 * unit).round()));
      return _each(r, (i, x, y, p, at) {
        final t = x / w * .6 + y / h * .4, a = (e[i] / 90).clamp(0.0, 1.0), b = (glow[i] / 60).clamp(0.0, 1.0);
        final col = [255 * (.55 + .45 * cos(6.28 * t)), 255 * (.45 + .4 * cos(6.28 * (t - .62))), 255 * (.7 + .3 * cos(6.28 * (t - .4)))];
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] * .13 + col[c] * b * .55 + (col[c] * .5 + 128) * a);
        }
      });
    case 'pixel':
      final s = shrink(r, 56), o = _scaled(s, w, h, 0, 0, s.w.toDouble(), s.h.toDouble());
      return _each(o, (i, x, y, p, at) {
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c((p[at + c] / 32).round() * 32);
        }
        _grade(p, at, sat: 1.35, contrast: 1.05);
      });
    case 'golden' || 'moon':
      final gold = look == 'golden', soft = _blur(_gray(r), w, h, max(3, (22 * unit).round()));
      return _each(r, (i, x, y, p, at) {
        final g = (p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114) / 255, glow = max(0.0, soft[i] - 120) * .28;
        // Shadows and highlights move apart: teal and gold, or navy and silver.
        final add = gold ? [26 * g + 4, 10 * g + 2, -26 * g + 8] : [-30 + 10 * g, -14 + 12 * g, 20 + 6 * g];
        final dim = gold ? 1.02 : .78;
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] * dim + add[c] + glow * (gold ? const [1.0, .8, .45] : const [.5, .65, 1.0])[c]);
        }
        _grade(p, at, sat: gold ? 1.12 : .7, contrast: 1.06, dark: _corner(x, y, w, h) * (gold ? .25 : .45));
      });
    case 'old':
      final rnd = Random(5);
      return _each(r, (i, x, y, p, at) {
        final a = p[at], b = p[at + 1], c = p[at + 2], n = (rnd.nextDouble() - .5) * 22;
        final s = [a * .45 + b * .5 + c * .14, a * .33 + b * .5 + c * .13, a * .25 + b * .38 + c * .12];
        for (var k = 0; k < 3; k++) {
          p[at + k] = _c((p[at + k] * .25 + s[k] * .75) * .86 + 26 + n);
        }
        _grade(p, at, dark: _corner(x, y, w, h) * .55);
      });
    case 'bw':
      return _each(r, (i, x, y, p, at) => _grade(p, at, sat: 0, contrast: 1.22, dark: _corner(x, y, w, h) * .3));
  }
  return r;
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

Raster framed(Raster r, String frame) {
  final m = (max(r.w, r.h) * .045).round();
  if (frame == 'polaroid') {
    final o = Raster.empty(r.w + m * 2, r.h + m * 5);
    for (var i = 0; i < o.px.length; i += 4) {
      o.px.setAll(i, const [252, 249, 243, 255]);
    }
    for (var y = 0; y < r.h; y++) {
      o.px.setRange(((y + m) * o.w + m) * 4, ((y + m) * o.w + m + r.w) * 4, r.px, y * r.w * 4);
    }
    _shape(o, 'heart', o.w / 2, r.h + m * 3.0, m * 1.1, 0, const [217, 72, 110], 1);
    return o;
  }
  if (frame == 'hearts') {
    final o = Raster(Uint8List.fromList(r.px), r.w, r.h), rnd = Random(11), around = 2 * (r.w + r.h), n = around ~/ (m * 1.7);
    const cols = [[217, 72, 110], [244, 143, 163], [255, 205, 120], [255, 255, 255]];
    for (var i = 0; i < n; i++) {
      var d = i * around / n;
      final double x, y;
      if (d < r.w) {
        (x, y) = (d, 0);
      } else if ((d -= r.w) < r.h) {
        (x, y) = (r.w * 1.0, d);
      } else if ((d -= r.h) < r.w) {
        (x, y) = (r.w - d, r.h * 1.0);
      } else {
        (x, y) = (0, r.h - (d - r.w));
      }
      final k = m * (.35 + rnd.nextDouble() * .5);
      _shape(o, 'heart', x + (r.w / 2 - x).sign * k * .7, y + (r.h / 2 - y).sign * k * .7, m * (.75 + rnd.nextDouble() * .55), rnd.nextDouble() - .5, cols[rnd.nextInt(cols.length)], .95);
    }
    return o;
  }
  return r;
}

/// Draws one small soft-edged shape.
void _shape(Raster r, String kind, double cx, double cy, double size, double turn, List<int> col, double alpha) {
  if (size < .5 || alpha <= 0) return;
  final co = cos(turn), si = sin(turn), reach = size * 1.6, soft = 1.6 / size;
  for (var y = max(0, (cy - reach).floor()); y <= min(r.h - 1, (cy + reach).ceil()); y++) {
    for (var x = max(0, (cx - reach).floor()); x <= min(r.w - 1, (cx + reach).ceil()); x++) {
      final dx = (x - cx) / size, dy = (y - cy) / size, u = dx * co + dy * si, v = -dx * si + dy * co;
      final double d; // below zero is inside
      switch (kind) {
        case 'heart':
          final a = u.abs() * 1.15, b = -v * 1.15 + .25, k = a * a + b * b - 1 + .0;
          d = (k * k * k - a * a * b * b * b).sign * pow((k * k * k - a * a * b * b * b).abs(), 1 / 3) * .6;
        case 'star':
          d = pow(u.abs(), .5) + pow(v.abs(), .5) - 1.1;
        case 'petal':
          d = u * u / .8 + v * v / .28 - 1;
        default:
          d = u * u + v * v - 1;
      }
      final a = alpha * (kind == 'dot' ? max(0.0, -d) : 1 - _smooth(-soft, soft, d.toDouble()));
      if (a <= 0) continue;
      final at = (y * r.w + x) * 4;
      for (var c = 0; c < 3; c++) {
        r.px[at + c] = _c(r.px[at + c] * (1 - a) + col[c] * a);
      }
    }
  }
}

/// The picture at moment [t] of a loop from 0 to 1. The end meets the start.
Raster moved(Raster r, String motion, double t) {
  final rnd = Random(9), big = max(r.w, r.h).toDouble();
  if (motion == 'beat') {
    // Two quick thumps and a rest.
    double thump(double at) => exp(-pow((t - at) / .07, 2).toDouble());
    final k = 1 + .075 * thump(.2) + .05 * thump(.42), sw = r.w / k, sh = r.h / k, o = _scaled(r, r.w, r.h, (r.w - sw) / 2, (r.h - sh) / 2, sw, sh);
    final red = .28 * (thump(.2) + thump(.42) * .7);
    return _each(o, (i, x, y, p, at) {
      final a = red * _corner(x, y, r.w, r.h);
      p[at] = _c(p[at] * (1 - a) + 235 * a);
      p[at + 1] = _c(p[at + 1] * (1 - a) + 40 * a);
      p[at + 2] = _c(p[at + 2] * (1 - a) + 80 * a);
    });
  }
  if (motion == 'rainbow') {
    return _each(r, (i, x, y, p, at) {
      final g = p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114, q = 6.2832 * (t + x / r.w * .5 + y / r.h * .3);
      for (var c = 0; c < 3; c++) {
        p[at + c] = _c(p[at + c] * .55 + g * (.45 + .4 * cos(q - c * 2.094)));
      }
    });
  }
  final o = Raster(Uint8List.fromList(r.px), r.w, r.h), n = switch (motion) { 'sparkle' => 16, 'snow' => 40, _ => 15 };
  const pinks = [[232, 62, 104], [250, 128, 156], [255, 255, 255], [255, 196, 87]];
  for (var i = 0; i < n; i++) {
    final x = rnd.nextDouble() * r.w, late = rnd.nextDouble(), s = rnd.nextDouble(), sway = rnd.nextDouble() * 6.28, v = (t + late) % 1, col = pinks[i % 4];
    final wave = sin(6.2832 * v + sway) * big * .03, fade = _smooth(0, .12, v) * (1 - _smooth(.8, 1, v));
    switch (motion) {
      case 'hearts':
        _shape(o, 'heart', x + wave, r.h * (1.05 - v * 1.1), big * (.022 + .03 * s), sin(6.28 * v + sway) * .3, col, .9 * fade);
      case 'petals':
        _shape(o, 'petal', x + wave * 2, r.h * (v * 1.15 - .08), big * (.016 + .016 * s), sway + 6.2832 * v, i.isEven ? const [244, 122, 150] : const [255, 178, 92], .92 * fade);
      case 'sparkle':
        _shape(o, 'star', x, rnd.nextDouble() * r.h, big * (.02 + .035 * s) * sin(pi * v), 0, i % 3 == 0 ? const [255, 226, 150] : const [255, 255, 255], sin(pi * v));
      case 'snow':
        _shape(o, 'dot', x + wave, r.h * (v * 1.1 - .05), big * (.008 + .014 * s), 0, const [255, 255, 255], fade);
    }
  }
  return o;
}

/// All frames share one set of 256 colours: smaller, and nothing flickers.
Made _gif(List<Raster> f, int wait, String thumb, [List<int>? waits]) {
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
      idx[i] = index((r.px[p] >> 3) << 10 | (r.px[p + 1] >> 3) << 5 | r.px[p + 2] >> 3);
    }
    g.addFrame(img.Image.fromBytes(width: r.w, height: r.h, bytes: idx.buffer, numChannels: 1, palette: pal, withPalette: true), duration: waits?[k] ?? wait);
  }
  return (data: g.finish()!, type: 'gif', w: f.first.w, h: f.first.h, thumb: thumb);
}

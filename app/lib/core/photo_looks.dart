part of 'photo.dart';

/// Colour as a film and a good print give it: a soft shoulder in the light, a
/// little colour in the shadows, light that spills, and grain mostly in the middle.
Raster _film(Raster r, {double contrast = 1, double sat = 1, double bright = 0, double fade = 0, List<double> dark = const [0, 0, 0], List<double> light = const [0, 0, 0], double spill = 0, List<double> spillCol = const [1, .55, .35], double grain = 0, double edge = 0, bool grey = false}) {
  final w = r.w, h = r.h, unit = max(w, h) / 1000, g = _gray(r);
  Float32List? soft;
  if (spill > 0) {
    // Only what is truly bright spills over.
    soft = _blur(Float32List.fromList([for (final v in g) max(0.0, v - 150) * 1.9]), w, h, max(2, (26 * unit).round()));
  }
  final n = grain == 0 ? null : _grain(w, h, unit);
  double curve(double v) {
    var x = (v / 255 + bright).clamp(0.0, 1.0);
    final s = x * x * (3 - 2 * x);
    x = x + (s - x) * (contrast - 1) * 2.2;
    return fade + x * (1 - fade * 1.35);
  }

  return _each(r, (i, x, y, p, at) {
    final l = g[i] / 255, a = 1 - _smooth(0, .55, l), b = _smooth(.45, 1, l), e = 1 - edge * _corner(x, y, w, h), s = soft == null ? 0.0 : soft[i] / 255 * spill;
    // Strong colours are left alone, pale ones gain more: skin stays skin.
    final lo = min(p[at], min(p[at + 1], p[at + 2])), hi = max(p[at], max(p[at + 1], p[at + 2])), k = grey ? 0.0 : sat > 1 ? 1 + (sat - 1) * (1 - (hi - lo) / 300) : sat;
    final m = n == null ? 0.0 : n[i] * grain * .35 * (.35 + 2.6 * l * (1 - l));
    for (var c = 0; c < 3; c++) {
      final v = curve(g[i] + (p[at + c] - g[i]) * k) * 255 + dark[c] * a + light[c] * b, q = v < 0 ? 0.0 : v > 255 ? 255.0 : v;
      p[at + c] = _c((255 - (255 - q) * (1 - min(1.0, s * spillCol[c]))) * e + m);
    }
  });
}

/// Grain of about -1 to 1 in small clumps, not single dots.
Float32List _grain(int w, int h, double unit) {
  final rnd = Random(4), s = Float32List.fromList([for (var i = 0; i < w * h; i++) rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5]);
  if (unit < .5) return s;
  final b = _blur(s, w, h, 1);
  return Float32List.fromList([for (var i = 0; i < s.length; i++) s[i] * .35 + b[i] * 1.9]);
}

/// Lays short strokes of the picture's own colours, big ones first, along the
/// shapes in it; then light falls on the ridges of the paint.
Raster _oil(Raster r) {
  final w = r.w, h = r.h, big = max(w, h), g = _blur(_gray(r), w, h, max(1, big ~/ 160)), rnd = Random(8);
  final o = _brush(r, max(2, big ~/ 90)), ridge = Float32List(w * h), fine = _edges(g, w, h);
  for (final (size, only) in [(big / 34, 0.0), (big / 62, 10.0), (big / 120, 26.0), (big / 210, 48.0)]) {
    final step = max(2.0, size * .62), all = <(double, double)>[for (var y = 0.0; y < h; y += step) for (var x = 0.0; x < w; x += step) (x + rnd.nextDouble() * step, y + rnd.nextDouble() * step)]..shuffle(rnd);
    for (final (cx, cy) in all) {
      final xi = max(0, min(w - 1, cx.floor())), yi = max(0, min(h - 1, cy.floor())), at = yi * w + xi;
      if (fine[at] < only) continue;
      final gx = g[min(g.length - 1, at + 1)] - g[max(0, at - 1)], gy = g[min(g.length - 1, at + w)] - g[max(0, at - w)];
      final turn = gx.abs() + gy.abs() < 1.5 ? .7 + _noise(cx / big * 5, cy / big * 5) * 2.4 : atan2(gx, -gy), c = at * 4, j = (rnd.nextDouble() - .5) * 16, id = rnd.nextInt(9999);
      final cr = r.px[c], cg = r.px[c + 1], cb = r.px[c + 2];
      _over(o, cx, cy, size, turn, 1.1, (x, y, u, v) {
        final d = max(u.abs() - .95, (v.abs() - .36 * (1 - u * u * .5)) * 1.6), a = 1 - _smooth(-.12, .06, d);
        if (a <= 0) return;
        final hair = _noise(v * 26 + id, u * 1.6);
        final k = a * (.72 + .28 * hair), z = j + (hair - .5) * 15;
        _mix(o, x, y, k, cr + z, cg + z, cb + z);
        final q = y * w + x;
        ridge[q] = ridge[q] * (1 - k) + (hair * .8 + .7 * _smooth(.1, .36, v.abs())) * k;
      });
    }
  }
  return _each(o, (i, x, y, p, at) {
    final l = x == 0 || y == 0 ? 0.0 : ((ridge[i] - ridge[i - 1]) + (ridge[i] - ridge[i - w])) * 30;
    for (var c = 0; c < 3; c++) {
      p[at + c] = _c(p[at + c] * .74 + r.px[at + c] * .26 + l.clamp(-24, 30));
    }
    _grade(p, at, sat: 1.2, contrast: 1.07);
  });
}

/// Pencil lines in one direction, the same for every picture.
double _hatch(double x, double y, double turn, double gap) {
  final co = cos(turn), si = sin(turn), v = -x * si + y * co, u = x * co + y * si, wob = _noise(u / gap / 9, (v / gap).floorToDouble() * 3.1) * .7, q = ((v / gap + wob) % 1 - .5).abs() * 2;
  return (1 - _smooth(.25, .75, q)) * (.55 + .45 * _noise(u / gap / 2.5, v / gap * 2));
}

Raster styled(Raster r, String look) {
  final w = r.w, h = r.h, big = max(w, h), unit = big / 1000;
  switch (look) {
    // Photos that still look like photos.
    case 'clear':
      final g = _gray(r), near = _blur(g, w, h, max(1, (2 * unit).round())), wide = _blur(g, w, h, max(3, (45 * unit).round()));
      return _film(_each(r, (i, x, y, p, at) {
        // Lifts what lies in the dark, then brings out the fine detail.
        final d = (g[i] - near[i]).clamp(-22.0, 22.0) * .55 + (g[i] - wide[i]) * .16 + 26 * exp(-pow((wide[i] - 58) / 46, 2)) * (g[i] / 90).clamp(0, 1);
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] + d);
        }
      }), contrast: 1.12, sat: 1.18);
    case 'soft':
      final b = [for (var c = 0; c < 3; c++) _blur(Float32List.fromList([for (var i = c; i < r.px.length; i += 4) r.px[i].toDouble()]), w, h, max(2, (12 * unit).round()))];
      return _film(_each(r, (i, x, y, p, at) {
        for (var c = 0; c < 3; c++) {
          final v = p[at + c], s = 255 - (255 - v) * (255 - b[c][i]) / 255;
          p[at + c] = _c(v * .66 + s * .34);
        }
      }), contrast: 1.06, sat: 1.02, light: const [6, 2, 2], spill: .3, spillCol: const [1, .86, .82]);
    case 'portrait':
      // As from a wide lens: the middle is sharp, the rest melts and lamps bloom.
      final a = max(2, (13 * unit).round());
      final s = [for (var c = 0; c < 3; c++) _blur(Float32List.fromList([for (var i = c; i < r.px.length; i += 4) pow(r.px[i] / 255, 2.6) * 255.0]), w, h, a)];
      return _film(_each(r, (i, x, y, p, at) {
        final u = (x / w - .5) / .36, v = (y / h - .56) / .56, k = _smooth(.55, 1.5, sqrt(u * u + v * v));
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] * (1 - k) + pow(max(0.0, s[c][i]) / 255, 1 / 2.6) * 255 * k);
        }
      }), contrast: 1.08, sat: 1.08, edge: .2, light: const [4, 1, -3]);
    case 'film':
      return _film(r, contrast: 1.1, sat: 1.06, fade: .05, dark: const [-3, 5, 9], light: const [11, 5, -13], spill: .4, grain: 15, edge: .16);
    case 'cinema':
      return _film(r, contrast: 1.2, sat: .92, fade: .03, dark: const [-20, 2, 19], light: const [21, 7, -19], spill: .38, spillCol: const [.55, .75, 1], grain: 8, edge: .3);
    case 'rose':
      return _film(r, contrast: 1.0, sat: 1.0, bright: .04, fade: .07, dark: const [20, 2, 15], light: const [9, -7, -2], spill: .6, spillCol: const [1, .62, .7], grain: 4);
    case 'monsoon':
      return _film(r, contrast: 1.08, sat: .84, bright: -.02, fade: .06, dark: const [-9, 4, 12], light: const [-15, -2, 5], spill: .25, spillCol: const [.7, .85, 1], grain: 6, edge: .24);
    case 'golden':
      final o = _film(r, contrast: 1.08, sat: 1.1, fade: .03, dark: const [9, 0, 8], light: const [22, 9, -28], spill: .65, spillCol: const [1, .7, .32], edge: .14);
      // The sun stands low behind the top right corner.
      return _each(o, (i, x, y, p, at) {
        final u = 1.05 - x / w, v = y / h + .05, d = sqrt(u * u + v * v), k = .72 * exp(-d * 2.6) + .12 * exp(-pow(d - .62, 2) * 160);
        p[at] = _c(255 - (255 - p[at]) * (1 - k));
        p[at + 1] = _c(255 - (255 - p[at + 1]) * (1 - k * .68));
        p[at + 2] = _c(255 - (255 - p[at + 2]) * (1 - k * .28));
      });
    case 'moon':
      return _film(_film(r, contrast: 1.0, sat: .42, bright: -.13), contrast: 1.12, sat: .95, dark: const [-10, -2, 24], light: const [-34, -10, 16], spill: 1.1, spillCol: const [.62, .78, 1], grain: 7, edge: .5);
    case 'leak':
      final o = _film(r, contrast: 1.04, sat: 1.02, fade: .08, dark: const [10, 1, 8], light: const [10, 3, -12], grain: 13);
      return _each(o, (i, x, y, p, at) {
        final n = _cloud(x / w * 1.4 + 3, y / h * 2.2 + 5), a = _smooth(.62, 0, x / w + (n - .5) * .5) * .85, b = _smooth(.5, 0, (1 - x / w) + y / h * .5 + (n - .5) * .5) * .5;
        p[at] = _c(255 - (255 - p[at]) * (1 - a) * (1 - b));
        p[at + 1] = _c(255 - (255 - p[at + 1]) * (1 - a * .42) * (1 - b * .62));
        p[at + 2] = _c(255 - (255 - p[at + 2]) * (1 - a * .16) * (1 - b * .2));
      });
    case 'instant':
      return _film(r, contrast: 1.02, sat: .86, bright: .03, fade: .1, dark: const [0, 11, 17], light: const [5, 3, -23], spill: .35, grain: 7, edge: .3);
    case 'old':
      final o = _film(r, contrast: 1.0, sat: .28, fade: .13, dark: const [34, 17, 0], light: const [2, -13, -52], spill: .2, grain: 14, edge: .42);
      return _each(o, (i, x, y, p, at) {
        // Stains, dust, and creases where it was folded.
        final s = (_cloud(x / big * 5, y / big * 5 + 3) - .5) * 26, a = (y - h * .53 + (_noise(x / big * 22, 4) - .5) * big * .012).abs() / unit, b = (x - w * .36 + (_noise(9, y / big * 22) - .5) * big * .012).abs() / unit;
        final crease = (1 - _smooth(0, 2.6, min(a, b))) * 95 * _smooth(.3, .62, _noise(x / unit * .09, y / unit * .09)) - (1 - _smooth(1, 9, min(a, b))) * 10, dust = _noise(x / unit * .32, y / unit * .32) > .975 ? 60 : 0;
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] + (s + crease + dust) * (1 - c * .1));
        }
      });
    case 'bw':
      return _film(r, grey: true, contrast: 1.3, fade: .015, spill: .3, spillCol: const [1, 1, 1], grain: 18, edge: .26);
    case 'noir':
      final o = _film(r, grey: true, contrast: 1.42, bright: -.05, spill: .5, spillCol: const [1, 1, 1], grain: 16, edge: .45);
      // Light through a window blind.
      return _each(o, (i, x, y, p, at) {
        final q = (y / h + x / w * .22) * 8.5, k = .5 + .72 * _smooth(.2, .38, ((q % 1) - .5).abs());
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(p[at + c] * k);
        }
      });

    // Made by hand.
    case 'paint':
      return _oil(r);
    case 'water':
      final flat = _brush(_brush(r, max(2, (7 * unit).round())), max(2, (5 * unit).round())), run = _warp(flat, (x, y) => (x + (_cloud(x / unit / 26, y / unit / 26) - .5) * 26 * unit, y + (_cloud(x / unit / 26 + 50, y / unit / 26) - .5) * 26 * unit));
      final e = _blur(_edges(_gray(run), w, h), w, h, 1), g = _gray(r), line = _blur(g, w, h, max(1, (5 * unit).round()));
      return _each(run, (i, x, y, p, at) {
        // Colour sinks into the paper: pools at its borders, thins in the light.
        final pool = _cloud(x / unit / 60, y / unit / 60), paper = (_noise(x / unit / 3.2, y / unit / 3.2) - .5) * 15 + (_noise(x / unit / 1.4, y / unit / 1.4) - .5) * 8, k = .8 + .4 * pool + min(.4, e[i] / 260), ink = 1 - (1 - min(1.0, g[i] / max(1.0, line[i]))) * 1.5;
        final d = min(min(x, w - 1 - x) / w, min(y, h - 1 - y) / h) * 1000, rim = _smooth(6, 40, d + (_cloud(x / unit / 34, y / unit / 34 + 9) - .5) * 70);
        for (var c = 0; c < 3; c++) {
          final m = (p[at + 0] + p[at + 1] + p[at + 2]) / 3, v = 1 - (1 - _smooth(-.12, 1, (m + (p[at + c] - m) * 1.0) / 255)) * k * .92;
          p[at + c] = _c((v * ink * rim + (1 - rim)) * 252 + paper - c * 2);
        }
      });
    case 'sketch' || 'charcoal':
      final g = _gray(r), coal = look == 'charcoal', soft = _blur(g, w, h, max(2, (9 * unit).round())), tone = _blur(g, w, h, max(1, (3 * unit).round())), gap = max(2.2, 5.2 * unit);
      return _each(r, (i, x, y, p, at) {
        final line = pow(min(1.0, g[i] / max(1.0, soft[i])), coal ? 4 : 3), t = 1 - tone[i] / 255, px = x * 1.0, py = y * 1.0;
        // One set of strokes in the half light, more across them where it is dark.
        var ink = 0.0;
        if (!coal) {
          ink = _hatch(px, py, -.85, gap) * _smooth(.28, .85, t) * .62 + _hatch(px, py, -.25, gap) * _smooth(.55, 1, t) * .5 + _hatch(px, py, .7, gap) * _smooth(.75, 1, t) * .4;
        } else {
          final tooth = _noise(x / unit / 2.1, y / unit / 2.1) * .6 + _noise(x / unit / 5, y / unit / 1.6) * .4;
          ink = _smooth(tooth * .5 - .2, tooth * .5 + .75, pow(t, 1.15) * 1.08) * .96;
        }
        ink = min(.9, ink * (coal ? 1 : .86));
        final paper = _paper(x, y, coal ? const [238, 231, 219] : const [250, 247, 240], max(unit, .4), 7), v = ((1 - ink) * line).clamp(coal ? .06 : .12, 1.0);
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(paper[c] * v + (coal ? 18 : 26 + c * 4) * (1 - v));
        }
      });
    case 'crayon':
      final g = _gray(r), soft = _blur(g, w, h, max(2, (8 * unit).round())), flat = _brush(r, max(1, (3 * unit).round())), gap = max(2.2, 5.6 * unit);
      return _each(flat, (i, x, y, p, at) {
        final m = p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114, t = 1 - m / 255, tooth = _noise(x / unit / 1.9, y / unit / 1.9), s1 = _hatch(x * 1.0, y * 1.0, -.8, gap), s2 = _hatch(x * 1.0, y * 1.0, -.2, gap);
        final cover = ((.36 + .5 * s1 + .4 * s2 * _smooth(.35, .8, t)) * (.7 + .5 * tooth) * (.62 + .62 * t)).clamp(0.0, .97), line = pow(min(1.0, g[i] / max(1.0, soft[i])), 2.4), paper = _paper(x, y, const [252, 249, 242], max(unit, .4), 6);
        for (var c = 0; c < 3; c++) {
          final col = (m + (p[at + c] - m) * 1.5) * .88;
          p[at + c] = _c((paper[c] * (1 - cover) + col * cover) * (.35 + .65 * line));
        }
      });
    case 'cartoon':
      final flat = _brush(_brush(r, max(2, (4 * unit).round())), max(1, (3 * unit).round()));
      final e = _edges(_blur(_gray(r), w, h, max(1, (1.6 * unit).round())), w, h);
      return _each(flat, (i, x, y, p, at) {
        final g = p[at] * .299 + p[at + 1] * .587 + p[at + 2] * .114;
        // Five steps of light with soft borders, stronger colour, ink lines.
        final s = g / 255 * 5, lit = (s.floor() + _smooth(.35, .65, s - s.floor())) / 5 * 255, k = (lit * .75 + g * .25 + 8) / max(8.0, g), ink = 1 - _smooth(52, 125, e[i]) * .82;
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c((lit + (p[at + c] - g) * k * 1.45) * ink);
        }
      });
    case 'glass':
      // Pieces of coloured glass held by lead.
      final cell = max(7.0, 26 * unit);
      return _each(r, (i, x, y, p, at) {
        final cx = (x / cell).floor(), cy = (y / cell).floor();
        var a = 1e9, b = 1e9, bx = 0.0, by = 0.0;
        for (var j = -1; j <= 1; j++) {
          for (var k = -1; k <= 1; k++) {
            final n = _hash(cx + k + 40, cy + j + 40), qx = (cx + k + .15 + .7 * (n & 255) / 255) * cell, qy = (cy + j + .15 + .7 * (n >> 8 & 255) / 255) * cell, d = sqrt(pow(x - qx, 2) + pow(y - qy, 2));
            if (d < a) {
              b = a;
              a = d;
              bx = qx;
              by = qy;
            } else if (d < b) {
              b = d;
            }
          }
        }
        final c = _at(r, bx, by), s = _at(r, bx * .55 + x * .45, by * .55 + y * .45), m = (c[0] + c[1] + c[2]) / 3, lead = _smooth(cell * .07, cell * .15, b - a), lit = 1.06 + .2 * (_noise(x / cell * 2.4, y / cell * 2.4) - .5) - .22 * ((x - bx) + (y - by)) / cell;
        for (var k = 0; k < 3; k++) {
          final v = (m + ((c[k] + s[k]) / 2 - m) * 1.55) * lit + 8;
          p[at + k] = _c(v * lead + 24 * (1 - lead));
        }
      });
    case 'pop':
      final g = _blur(_gray(r), w, h, max(1, (1.5 * unit).round())), cell = max(3.0, 9 * unit);
      const tones = [[43, 22, 88], [214, 40, 106], [255, 176, 32], [255, 241, 214]];
      return _each(r, (i, x, y, p, at) {
        final v = (g[i] / 255 * 3.4).clamp(0.0, 2.999), t = v.floor(), f = v - t;
        final dx = (x + ((y ~/ cell).isOdd ? cell / 2 : 0)) % cell - cell / 2, dy = y % cell - cell / 2, n = (_noise(x / unit / 2, y / unit / 2) - .5) * 14;
        // Dots of the lighter tone grow until they fill it.
        final c = tones[sqrt(dx * dx + dy * dy) < f * cell * .72 ? t + 1 : t];
        p[at] = _c(c[0] + n);
        p[at + 1] = _c(c[1] + n);
        p[at + 2] = _c(c[2] + n);
      });
    case 'neon':
      final e = _edges(_blur(_gray(r), w, h, max(1, (2 * unit).round())), w, h), glow = _blur(e, w, h, max(2, (7 * unit).round())), wide = _blur(e, w, h, max(3, (24 * unit).round()));
      return _each(r, (i, x, y, p, at) {
        final t = x / w * .6 + y / h * .4, a = _smooth(22, 95, e[i]), b = (glow[i] / 60).clamp(0.0, 1.0) * .5 + (wide[i] / 40).clamp(0.0, 1.0) * .3;
        final col = [255 * (.55 + .45 * cos(6.28 * t)), 255 * (.45 + .4 * cos(6.28 * (t - .62))), 255 * (.7 + .3 * cos(6.28 * (t - .4)))];
        for (var c = 0; c < 3; c++) {
          p[at + c] = _c(255 - (255 - p[at + c] * .2) * (1 - col[c] / 255 * b) * (1 - a * (.35 + .65 * col[c] / 255)));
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
  }
  return r;
}

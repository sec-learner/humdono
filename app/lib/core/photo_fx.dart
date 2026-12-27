part of 'photo.dart';

// Light, material and motion for photos, all worked out dot by dot: raised
// shapes with a highlight and a shadow, depth of field, wood, gold and paper.

int _hash(int x, int y) {
  var h = (x * 374761393 + y * 668265263) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return h ^ (h >> 16);
}

/// Smooth random hills from 0 to 1. With [px] it repeats after that many steps.
double _noise(double x, double y, [int px = 0]) {
  final xi = x.floor(), yi = y.floor(), a = x - xi, b = y - yi, u = a * a * (3 - 2 * a), v = b * b * (3 - 2 * b);
  double at(int i, int j) => (_hash(px > 0 ? i % px : i, j) & 1023) / 1023;
  final t = at(xi, yi) * (1 - u) + at(xi + 1, yi) * u, d = at(xi, yi + 1) * (1 - u) + at(xi + 1, yi + 1) * u;
  return t * (1 - v) + d * v;
}

double _cloud(double x, double y, [int px = 0]) => _noise(x, y, px) * .55 + _noise(x * 2, y * 2 + 7, px * 2) * .29 + _noise(x * 4, y * 4 + 19, px * 4) * .16;

void _mix(Raster r, int x, int y, double a, num c0, num c1, num c2) {
  if (a <= 0 || x < 0 || y < 0 || x >= r.w || y >= r.h) return;
  final p = (y * r.w + x) * 4, k = a > 1 ? 1.0 : a;
  r.px[p] = _c(r.px[p] * (1 - k) + c0 * k);
  r.px[p + 1] = _c(r.px[p + 1] * (1 - k) + c1 * k);
  r.px[p + 2] = _c(r.px[p + 2] * (1 - k) + c2 * k);
}

/// Light on top of what is there, as from a lamp: it never makes things grey.
void _glow(Raster r, int x, int y, double a, num c0, num c1, num c2) {
  if (a <= 0 || x < 0 || y < 0 || x >= r.w || y >= r.h) return;
  final p = (y * r.w + x) * 4;
  r.px[p] = _c(255 - (255 - r.px[p]) * (1 - min(1, a * c0 / 255)));
  r.px[p + 1] = _c(255 - (255 - r.px[p + 1]) * (1 - min(1, a * c1 / 255)));
  r.px[p + 2] = _c(255 - (255 - r.px[p + 2]) * (1 - min(1, a * c2 / 255)));
}

void _over(Raster r, double cx, double cy, double size, double turn, double reach, void Function(int x, int y, double u, double v) f) {
  final co = cos(turn), si = sin(turn), k = size * reach;
  for (var y = max(0, (cy - k).floor()); y <= min(r.h - 1, (cy + k).ceil()); y++) {
    for (var x = max(0, (cx - k).floor()); x <= min(r.w - 1, (cx + k).ceil()); x++) {
      final dx = (x - cx) / size, dy = (y - cy) / size;
      f(x, y, dx * co + dy * si, -dx * si + dy * co);
    }
  }
}

double _heartAt(double u, double v) {
  final a = u.abs() * 1.15, b = -v * 1.15 + .25, k = a * a + b * b - 1, f = k * k * k - a * a * b * b * b;
  return f.sign * pow(f.abs(), 1 / 3) * .6;
}

/// A raised, glossy heart. [soft] is how far out of focus it is.
void _heart3(Raster r, double cx, double cy, double size, double turn, List<int> col, double alpha, {double soft = 0, bool shadow = true}) {
  if (size < 1 || alpha <= 0) return;
  final s = 1.3 / size + soft, co = cos(turn), si = sin(turn);
  if (shadow) {
    _over(r, cx + size * .16, cy + size * .24, size, turn, 1.7, (x, y, u, v) => _mix(r, x, y, alpha * .34 * (1 - _smooth(-.35, .4, _heartAt(u, v))), 20, 0, 12));
  }
  // The light stays at the top left however the heart is turned.
  final lx = -.45 * co - .62 * si, ly = .45 * si - .62 * co;
  _over(r, cx, cy, size, turn, 1.5, (x, y, u, v) {
    final d = _heartAt(u, v), a = alpha * (1 - _smooth(-s, s, d));
    if (a <= 0) return;
    double up(double u, double v) => sqrt(max(0, -_heartAt(u, v)));
    const e = .07;
    final nx = (up(u - e, v) - up(u + e, v)) / (2 * e), ny = (up(u, v - e) - up(u, v + e)) / (2 * e), n = sqrt(nx * nx + ny * ny + 1.2);
    final lit = max(0.0, (nx * lx + ny * ly + 1.1 * .64) / n), shine = pow(lit, 26) * .9 * (1 - soft).clamp(0, 1), k = .38 + .78 * lit;
    _mix(r, x, y, a, col[0] * k + 255 * shine, col[1] * k + 240 * shine, col[2] * k + 245 * shine);
  });
}

/// A petal or a leaf that turns over as it falls: [flip] is how far.
void _petal3(Raster r, double cx, double cy, double size, double turn, double flip, List<int> col, double alpha, {double soft = 0, bool leaf = false}) {
  final face = cos(flip), wide = max(.16, face.abs()), s = 1.4 / size + soft;
  _over(r, cx + size * .2, cy + size * .35, size, turn, 1.5, (x, y, u, v) => _mix(r, x, y, alpha * .2 * (1 - _smooth(.4, 1.5, u * u + v * v / (wide * wide * .5))), 15, 5, 10));
  _over(r, cx, cy, size, turn, 1.4, (x, y, u, v) {
    final t = v / wide + .22 * u * u * (leaf ? 0 : 1), w = leaf ? .52 * (1 - u * u) : .62 * sqrt(max(0, 1 - u * u)) * (1 - .28 * u);
    final d = max(u.abs() - 1, t.abs() - w), a = alpha * (1 - _smooth(-s, s, d));
    if (a <= 0) return;
    // Paler towards the edge, darker at the root, with fine veins.
    final vein = leaf ? (1 - _smooth(0, .05, t.abs())) * .3 + (1 - _smooth(0, .12, ((u * 4 - t.abs() * 3) % 1 - .5).abs())) * .1 : .02 * sin(t * 26), k = (face > 0 ? 1.0 : .74) * (.74 + .3 * (u * .5 + .5) + .22 * t.sign * t.abs()) - vein, pale = leaf ? 0.0 : _smooth(.1, 1, u) * .3;
    _mix(r, x, y, a, (col[0] * (1 - pale) + 255 * pale) * k, (col[1] * (1 - pale) + 240 * pale) * k, (col[2] * (1 - pale) + 235 * pale) * k);
  });
}

/// A point of light out of focus, with the brighter rim of a real lens.
void _bokeh(Raster r, double cx, double cy, double size, List<int> col, double alpha, {double rim = .5}) => _over(r, cx, cy, size, 0, 1.15, (x, y, u, v) {
      final d = sqrt(u * u + v * v), a = alpha * (1 - _smooth(.88, 1.06, d)) * (1 - rim + rim * _smooth(.45, .95, d));
      _glow(r, x, y, a, col[0], col[1], col[2]);
    });
void _lamp(Raster r, double cx, double cy, double size, List<int> col, double alpha) => _over(r, cx, cy, size, 0, 3, (x, y, u, v) {
      final d = u * u + v * v;
      _glow(r, x, y, alpha * (exp(-d * 5) + .38 * exp(-d * .9)), col[0] + (255 - col[0]) * exp(-d * 9), col[1] + (255 - col[1]) * exp(-d * 9), col[2] + (255 - col[2]) * exp(-d * 9));
    });
void _star4(Raster r, double cx, double cy, double size, double alpha, List<int> col) => _over(r, cx, cy, size, 0, 1, (x, y, u, v) {
      final a = u.abs(), b = v.abs(), k = exp(-a * 3.2) * exp(-b * 26) + exp(-b * 3.2) * exp(-a * 26) + exp(-(a * a + b * b) * 60);
      _glow(r, x, y, alpha * k * (1 - _smooth(.7, 1, max(a, b))), col[0], col[1], col[2]);
    });

List<double> _at(Raster r, double x, double y) {
  final a = x.clamp(0.0, r.w - 1.001), b = y.clamp(0.0, r.h - 1.001), i = a.floor(), j = b.floor(), u = a - i, v = b - j, p = (j * r.w + i) * 4, q = r.w > 1 ? p + 4 : p, m = r.h > 1 ? r.w * 4 : 0;
  double c(int k) => (r.px[p + k] * (1 - u) + r.px[q + k] * u) * (1 - v) + (r.px[p + m + k] * (1 - u) + r.px[q + m + k] * u) * v;
  return [c(0), c(1), c(2)];
}

Raster _warp(Raster r, (double, double) Function(int x, int y) f, [double Function(int x, int y)? light]) {
  final o = Raster.empty(r.w, r.h);
  for (var y = 0, p = 0; y < r.h; y++) {
    for (var x = 0; x < r.w; x++, p += 4) {
      final (a, b) = f(x, y);
      final c = _at(r, a, b), k = light?.call(x, y) ?? 1;
      o.px[p] = _c(c[0] * k);
      o.px[p + 1] = _c(c[1] * k);
      o.px[p + 2] = _c(c[2] * k);
      o.px[p + 3] = 255;
    }
  }
  return o;
}

const _tau = 6.283185307;

/// The picture at moment [t] of a loop from 0 to 1. The end meets the start.
Raster moved(Raster r, String motion, double t) {
  final w = r.w, h = r.h, big = max(w, h).toDouble(), rnd = Random(9);
  double thump(double at) => exp(-pow((t - at) / .07, 2).toDouble());
  final o = switch (motion) {
    'beat' => () {
        // Two quick thumps and a rest.
        final k = 1 + .07 * thump(.2) + .045 * thump(.42), red = .3 * (thump(.2) + thump(.42) * .7);
        final z = _warp(r, (x, y) => (w / 2 + (x - w / 2) / k, h / 2 + (y - h / 2) / k));
        return _each(z, (i, x, y, p, at) {
          final a = red * _corner(x, y, w, h);
          p[at] = _c(p[at] * (1 - a) + 215 * a);
          p[at + 1] = _c(p[at + 1] * (1 - a) + 25 * a);
          p[at + 2] = _c(p[at + 2] * (1 - a) + 60 * a);
        });
      }(),
    'zoom' => () {
        final k = 1.09 - .08 * cos(_tau * t), s = big * .012 * sin(_tau * t);
        return _warp(r, (x, y) => (w / 2 + s + (x - w / 2) / k, h * .45 + (y - h * .45) / k));
      }(),
    // The middle is taken to be nearer than the rest, and moves the other way.
    'depth' => () {
        final s = sin(_tau * t) * big * .024, c = cos(_tau * t) * big * .009;
        return _warp(r, (x, y) {
          final u = x / w - .5, v = y / h - .52, near = exp(-(u * u * 7 + v * v * 4.2)) - .45;
          return (w / 2 + (x - w / 2) / 1.07 - s * near, h / 2 + (y - h / 2) / 1.07 - c * near);
        }, (x, y) => 1 + .05 * sin(_tau * t) * (x / w - .5) * 2);
      }(),
    'water' => () {
        final line = h * .7;
        return _warp(r, (x, y) {
          if (y < line) return (x.toDouble(), y.toDouble());
          final d = (y - line) / (h - line), far = 1 / (.12 + d), wave = sin(far * 5 + _tau * t) * .55 + sin(far * 9 - _tau * t + x / w * 7) * .3 + sin(x / w * 19 + d * 9 + _tau * t) * .15;
          return (x + wave * big * (.004 + .022 * d), line - (y - line) * 1.25 + wave * big * .016 * d);
        }, (x, y) {
          if (y < line) return 1;
          final d = (y - line) / (h - line), far = 1 / (.12 + d);
          return .8 - .3 * d + .14 * pow(max(0.0, sin(far * 5 + _tau * t + sin(x / w * 11 + _tau * t))), 6) + (y - line < 1.5 ? .2 : 0);
        });
      }(),
    'film' => () {
        final n = (t * 16).round(), jx = ((_hash(n, 1) & 255) / 255 - .5) * big * .006, jy = ((_hash(n, 2) & 255) / 255 - .5) * big * .012, lum = .93 + .1 * (_hash(n, 3) & 255) / 255;
        final z = _warp(r, (x, y) => (x + jx, y + jy)), sx = [for (var i = 0; i < 3; i++) (_hash(n ~/ 3, 10 + i) % 1000) / 1000 * w];
        final q = _each(z, (i, x, y, p, at) {
          final g = p[at] * .32 + p[at + 1] * .56 + p[at + 2] * .12, k = lum * (1 - .5 * _corner(x, y, w, h)), e = ((_hash(x + n * 71, y) & 255) - 128) * .035;
          final s = sx.any((a) => (x - a).abs() < .6 && _noise(y * .02, n * 3.0 + a) > .4) ? 46 : 0;
          p[at] = _c((g * 1.04 + 16) * k + e + s);
          p[at + 1] = _c((g * .94 + 8) * k + e + s);
          p[at + 2] = _c(g * .74 * k + e + s * .8);
        });
        for (var i = 0; i < 5; i++) {
          _over(q, (_hash(n, 30 + i) % 997) / 997 * w, (_hash(n, 40 + i) % 997) / 997 * h, big * .006 * (1 + _hash(n, i) % 3), n * 1.0 + i, 1.2, (x, y, u, v) => _mix(q, x, y, .75 * (1 - _smooth(.5, 1, u * u + v * v * (2 + i * 4))), 20, 14, 8));
        }
        return q;
      }(),
    'rainbow' => _each(r, (i, x, y, p, at) {
        // A sheet of light as on foil: strongest where the picture is bright.
        final g = (p[at] * .3 + p[at + 1] * .59 + p[at + 2] * .11) / 255, q = x / w * 1.1 + y / h * .8 + .12 * sin(y / h * 9), band = pow(.5 + .5 * cos(_tau * (q - t)), 5) * (.2 + .6 * g);
        for (var c = 0; c < 3; c++) {
          final l = band * (.5 + .5 * cos(_tau * (q * 2.4 - c / 3)));
          p[at + c] = _c(255 - (255 - p[at + c]) * (1 - l));
        }
      }),
    'candle' => _each(r, (i, x, y, p, at) {
        final f = .82 + .1 * sin(_tau * t) + .06 * sin(_tau * 3 * t + 1) + .05 * sin(_tau * 5 * t), u = x / w - .5, v = 1.08 - y / h, k = f * exp(-(u * u * 1.6 + v * v * 1.0)), l = .34 + .95 * k;
        p[at] = _c(p[at] * l * 1.06 + 34 * k);
        p[at + 1] = _c(p[at + 1] * l * .9 + 13 * k);
        p[at + 2] = _c(p[at + 2] * l * .66);
      }),
    'rays' => _each(r, (i, x, y, p, at) {
        // Beams from a window at the top left, with a slow drift.
        final a = atan2(y + h * .25, x + w * .3), d = sqrt(pow(x / w + .3, 2) + pow(y / h + .25, 2)), b = _noise(a * 15 + 3 + .7 * sin(_tau * t), 2) * .65 + _noise(a * 34 - .8 * cos(_tau * t), 9) * .35;
        final l = _smooth(.42, .9, b) * (1 - _smooth(.35, 1.5, d)) * .85;
        p[at] = _c(255 - (255 - p[at] * .93) * (1 - l * .95));
        p[at + 1] = _c(255 - (255 - p[at + 1] * .92) * (1 - l * .78));
        p[at + 2] = _c(255 - (255 - p[at + 2] * .92) * (1 - l * .5));
      }),
    'mist' => _each(r, (i, x, y, p, at) {
        final low = _smooth(.25, 1, y / h), n = _cloud(x / w * 4 + t * 4, y / h * 3.4, 4) * .6 + _cloud(x / w * 4 - t * 4 + 40, y / h * 5 + 30, 4) * .4, a = (_smooth(.36, .78, n) * (.25 + .75 * low) * .8).clamp(0.0, .85);
        p[at] = _c(p[at] * (1 - a) + 226 * a);
        p[at + 1] = _c(p[at + 1] * (1 - a) + 232 * a);
        p[at + 2] = _c(p[at + 2] * (1 - a) + 240 * a);
      }),
    'rain' => _each(r, (i, x, y, p, at) {
        final g = p[at] * .3 + p[at + 1] * .59 + p[at + 2] * .11, fog = .1 + .12 * y / h;
        const c = [150, 166, 186];
        for (var k = 0; k < 3; k++) {
          p[at + k] = _c((g + (p[at + k] - g) * .72) * (.8 - fog * .6) + c[k] * fog);
        }
      }),
    'fireflies' || 'fireworks' => _each(r, (i, x, y, p, at) {
        final k = motion == 'fireworks' ? .62 : .5;
        p[at] = _c(p[at] * k * .86);
        p[at + 1] = _c(p[at + 1] * k * .95);
        p[at + 2] = _c(p[at + 2] * k * 1.18);
      }),
    _ => Raster(Uint8List.fromList(r.px), w, h),
  };

  // Things in the air. Far ones first and small, near ones large and blurred.
  void fall(int n, void Function(int i, double x, double v, double z, double sway, double fade) f) {
    final l = [for (var i = 0; i < n; i++) (rnd.nextDouble(), rnd.nextDouble(), (i + rnd.nextDouble()) / n, rnd.nextDouble() * _tau)];
    for (final (i, (x, late, z, sway)) in l.indexed) {
      final v = (t + late) % 1;
      f(i, x * w, v, z, sway, _smooth(0, .08, v) * (1 - _smooth(.9, 1, v)));
    }
  }

  double blur(double z) => z > .8 ? (z - .8) * 1.7 : z < .25 ? (.25 - z) * .9 : 0;
  switch (motion) {
    case 'hearts':
      const cols = [[222, 28, 66], [240, 74, 118], [250, 128, 160], [196, 16, 54]];
      fall(15, (i, x, v, z, s, f) => _heart3(o, x + sin(_tau * v + s) * big * .03, h * (1.1 - v * 1.22), big * (.016 + .05 * z * z), sin(_tau * v + s) * .32, cols[i % 4], f * (z > .85 ? .8 : .97), soft: blur(z)));
    case 'petals':
      const cols = [[214, 34, 66], [238, 92, 122], [250, 170, 186], [226, 58, 92]];
      fall(20, (i, x, v, z, s, f) => _petal3(o, x + sin(_tau * v + s) * big * .06, h * (v * 1.2 - .1), big * (.016 + .042 * z * z), s + _tau * v * (i.isEven ? 1 : -1), s + _tau * v * 2, cols[i % 4], f * .96, soft: blur(z)));
    case 'leaves':
      const cols = [[206, 92, 26], [226, 150, 38], [170, 52, 24], [150, 116, 34]];
      fall(15, (i, x, v, z, s, f) => _petal3(o, x + sin(_tau * v + s) * big * .08, h * (v * 1.2 - .1), big * (.022 + .046 * z * z), s + _tau * v * (i.isEven ? 1 : -1), s + _tau * v, cols[i % 4], f, soft: blur(z), leaf: true));
    case 'snow':
      fall(90, (i, x, v, z, s, f) => _over(o, x + sin(_tau * v + s) * big * .025, h * (v * 1.1 - .05), big * (.003 + .02 * z * z * z), 0, 1.3, (px, py, u, q) => _mix(o, px, py, f * (z > .9 ? .5 : .92) * (1 - _smooth(z > .75 ? .1 : .4, 1.2, sqrt(u * u + q * q))), 250, 252, 255)));
    case 'rain':
      for (var i = 0; i < 130; i++) {
        final x0 = rnd.nextDouble() * w * 1.15, z = rnd.nextDouble(), v = (t * (z > .5 ? 2 : 1) + rnd.nextDouble()) % 1, len = big * (.035 + .085 * z), y0 = v * (h + len) - len, a = .16 + .3 * z;
        for (var k = 0.0; k < len; k++) {
          final x = x0 - (y0 + k) * .11, e = a * sin(pi * k / len), xi = x.floor(), fr = x - xi;
          _mix(o, xi, (y0 + k).round(), e * (1 - fr), 226, 236, 248);
          _mix(o, xi + 1, (y0 + k).round(), e * fr, 226, 236, 248);
        }
      }
      for (var i = 0; i < 26; i++) {
        final x = rnd.nextDouble() * w, y = h * (.86 + .13 * rnd.nextDouble()), v = (t * 2 + rnd.nextDouble()) % 1;
        _over(o, x, y, big * (.006 + .022 * v), 0, 1.3, (px, py, u, q) => _mix(o, px, py, .5 * (1 - v) * (1 - _smooth(.0, .3, (sqrt(u * u + q * q * 9) - .85).abs())), 232, 240, 250));
      }
    case 'sparkle':
      for (var i = 0; i < 22; i++) {
        final x = rnd.nextDouble() * w, y = rnd.nextDouble() * h, s = rnd.nextDouble(), v = (t + rnd.nextDouble()) % 1;
        _star4(o, x, y, big * (.03 + .085 * s * s) * (.6 + .4 * sin(pi * v)), pow(sin(pi * v), 2).toDouble(), i % 3 == 0 ? const [255, 220, 150] : const [255, 250, 240]);
      }
    case 'bokeh':
      const cols = [[255, 190, 96], [255, 128, 120], [255, 226, 170], [150, 190, 255], [255, 150, 200]];
      for (var i = 0; i < 22; i++) {
        final s = rnd.nextDouble(), q = rnd.nextDouble() * _tau, x = rnd.nextDouble() * w, y = rnd.nextDouble() * h;
        _bokeh(o, x + big * .02 * sin(_tau * t + q), y + big * .02 * cos(_tau * t + q), big * (.018 + .06 * s), cols[i % 5], (.3 + .38 * pow(sin(pi * t + q), 2)) * (1 - .35 * s));
      }
    case 'fireflies':
      for (var i = 0; i < 24; i++) {
        final q = rnd.nextDouble() * _tau, x = rnd.nextDouble() * w, y = h * (.15 + .85 * rnd.nextDouble()), s = rnd.nextDouble(), on = pow(max(0.0, sin(_tau * t + q * 3)), 1.5).toDouble();
        _lamp(o, x + big * .05 * sin(_tau * t + q), y + big * .03 * sin(_tau * 2 * t + q), big * (.009 + .012 * s), const [206, 255, 90], .15 + .85 * on);
      }
    case 'candle':
      for (var i = 0; i < 14; i++) {
        final x = w * (.2 + .6 * rnd.nextDouble()), v = (t + rnd.nextDouble()) % 1, s = rnd.nextDouble() * _tau;
        _lamp(o, x + sin(_tau * v + s) * big * .04, h * (1.02 - v * .75), big * .006 * (1 - .5 * v), const [255, 150, 50], (1 - v) * .9);
      }
    case 'rays':
      for (var i = 0; i < 40; i++) {
        final q = rnd.nextDouble() * _tau, x = rnd.nextDouble() * w * .85, y = rnd.nextDouble() * h * .85, s = rnd.nextDouble();
        _bokeh(o, x + big * .03 * sin(_tau * t + q), y + big * .02 * cos(_tau * t + q), big * (.002 + .005 * s), const [255, 236, 190], .25 + .5 * pow(sin(pi * t + q), 2), rim: .1);
      }
    case 'bubbles':
      fall(16, (i, x, v, z, s, f) {
        final size = big * (.016 + .062 * z * z), cx = x + sin(_tau * v + s) * big * .04, cy = h * (1.12 - v * 1.24);
        final back = Raster(Uint8List.fromList(o.px), w, h);
        _over(o, cx, cy, size, 0, 1.1, (px, py, u, q) {
          final d = sqrt(u * u + q * q);
          if (d > 1.05) return;
          // What is behind bends near the rim; the skin of soap shows colours.
          final c = _at(back, px - u * size * .4 * d * d, py - q * size * .4 * d * d), rim = _smooth(.62, .98, d), a = f * (1 - _smooth(.97, 1.04, d)), hue = d * 1.6 + atan2(q, u) / _tau + v;
          _mix(o, px, py, a, c[0] + rim * 95 * (.6 + .6 * cos(_tau * hue)), c[1] + rim * 95 * (.6 + .6 * cos(_tau * (hue - .33))), c[2] + rim * 95 * (.7 + .6 * cos(_tau * (hue - .66))));
          final g1 = exp(-(pow(u + .42, 2) * 26 + pow(q + .46, 2) * 40)), g2 = exp(-(pow(u - .45, 2) + pow(q - .5, 2)) * 50) * .5;
          _glow(o, px, py, f * (g1 + g2), 255, 255, 255);
        });
      });
    case 'confetti':
      const cols = [[228, 48, 86], [255, 190, 46], [46, 176, 150], [84, 120, 232], [240, 236, 226], [176, 84, 210]];
      fall(46, (i, x, v, z, s, f) {
        final turn = s + _tau * v * (i.isEven ? 1 : -1), flip = cos(s + _tau * v * 3), size = big * (.008 + .017 * z * z), hh = max(.12, flip.abs());
        _over(o, x + sin(_tau * v + s) * big * .04, h * (v * 1.12 - .06), size, turn, 1.6, (px, py, u, q) {
          final a = f * (1 - _smooth(.9, 1.1 + blur(z), u.abs())) * (1 - _smooth(.55 * hh, .55 * hh + .16 + blur(z), q.abs())), k = flip > 0 ? .78 + .36 * flip : .62;
          final shine = flip > .82 ? (flip - .82) * 1.7 : 0.0;
          _mix(o, px, py, a, cols[i % 6][0] * k + 200 * shine, cols[i % 6][1] * k + 200 * shine, cols[i % 6][2] * k + 200 * shine);
        });
      });
    case 'fireworks':
      const cols = [[255, 176, 70], [255, 90, 130], [120, 200, 255], [190, 255, 150]];
      for (var b = 0; b < 4; b++) {
        final cx = w * (.18 + .64 * rnd.nextDouble()), cy = h * (.12 + .3 * rnd.nextDouble()), v = (t + b / 4) % 1, size = big * (.17 + .1 * rnd.nextDouble());
        if (v < .06) _lamp(o, cx, cy, big * .05, const [255, 240, 210], 1 - v / .06);
        for (var k = 0; k < 44; k++) {
          final a = _tau * k / 44 + rnd.nextDouble() * .1, sp = .72 + .36 * rnd.nextDouble();
          for (var q = 0; q < 26; q++) {
            // Fast at first, then the air slows it and it sinks.
            final u = v - q * .0045;
            if (u <= 0) break;
            final d = size * sp * (1 - exp(-u * 5)), x = cx + cos(a) * d, y = cy + sin(a) * d + big * .11 * u * u, l = pow(max(0.0, 1 - v * 1.15), 1.2) * pow(1 - q / 26, 1.6) * .7;
            for (final (dx, dy, e) in const [(0, 0, 1.0), (1, 0, .4), (-1, 0, .4), (0, 1, .4), (0, -1, .4)]) {
              _glow(o, x.round() + dx, y.round() + dy, l * e, cols[b][0], cols[b][1], cols[b][2]);
            }
          }
        }
      }
  }
  return o;
}

/// A soft shadow of the rectangle that is about to be laid on [o].
void _drop(Raster o, int x0, int y0, int w, int h, int soft, double alpha, [int dx = 0, int dy = 0]) {
  double side(int v, int a, int b) => _smooth(a - soft * 1.0, a + soft * 1.0, v * 1.0) * (1 - _smooth(b - soft * 1.0, b + soft * 1.0, v * 1.0));
  for (var y = max(0, y0 + dy - soft); y < min(o.h, y0 + dy + h + soft); y++) {
    for (var x = max(0, x0 + dx - soft); x < min(o.w, x0 + dx + w + soft); x++) {
      _mix(o, x, y, alpha * side(x, x0 + dx, x0 + dx + w) * side(y, y0 + dy, y0 + dy + h), 12, 8, 14);
    }
  }
}

void _lay(Raster o, Raster r, int x0, int y0) {
  for (var y = 0; y < r.h; y++) {
    o.px.setRange(((y + y0) * o.w + x0) * 4, ((y + y0) * o.w + x0 + r.w) * 4, r.px, y * r.w * 4);
  }
}

Raster _sheet(int w, int h, List<double> Function(int x, int y) f) {
  final o = Raster.empty(w, h);
  for (var y = 0, p = 0; y < h; y++) {
    for (var x = 0; x < w; x++, p += 4) {
      final c = f(x, y);
      o.px[p] = _c(c[0]);
      o.px[p + 1] = _c(c[1]);
      o.px[p + 2] = _c(c[2]);
      o.px[p + 3] = 255;
    }
  }
  return o;
}

/// Four mitred sides. [f] gets the place along the side, how deep in (0 is the
/// outer edge, 1 the photo) and how the side faces the light.
Raster _moulding(Raster r, int m, List<double> Function(double along, double deep, double facing, int side) f) {
  final W = r.w + m * 2, H = r.h + m * 2;
  final o = _sheet(W, H, (x, y) {
    final l = [y, W - 1 - x, H - 1 - y, x];
    var s = 0;
    for (var i = 1; i < 4; i++) {
      if (l[i] < l[s]) s = i;
    }
    return l[s] >= m ? const [0, 0, 0] : f((s.isEven ? x : y) / m, (l[s] + .5) / m, const [1.0, -.45, -1.0, .45][s], s);
  });
  _lay(o, r, m, m);
  _inner(o, m, m, r.w, r.h, max(2, m ~/ 3));
  return o;
}

/// The shadow a raised border throws on the photo, from the top and the left.
void _inner(Raster o, int x0, int y0, int w, int h, int deep) {
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (x > deep && y > deep) continue;
      _mix(o, x0 + x, y0 + y, .5 * max(1 - _smooth(0, 1, y / deep), .75 * (1 - _smooth(0, 1, x / deep))), 8, 5, 8);
    }
  }
}

List<double> _paper(int x, int y, List<double> c, double unit, [double rough = 6]) {
  final n = (_noise(x / unit * .35, y / unit * .35) - .5) * rough + (_noise(x / unit * .06, y / unit * .06 + 9) - .5) * rough + ((_hash(x, y) & 15) - 7) * rough * .05;
  return [c[0] + n, c[1] + n, c[2] + n];
}

Raster framed(Raster r, String frame) {
  final big = max(r.w, r.h), m = max(3, (big * .045).round()), unit = big / 400, W = r.w, H = r.h;
  switch (frame) {
    case 'polaroid':
      final o = _sheet(W + m * 2, H + m * 5, (x, y) {
        final c = _paper(x, y, const [250, 247, 240], unit), l = 1 - .05 * (x + y) / (W + H);
        return [c[0] * l, c[1] * l, c[2] * l];
      });
      _lay(o, r, m, m);
      _inner(o, m, m, W, H, max(1, m ~/ 6));
      _heart3(o, o.w / 2, H + m * 3.0, m * 1.05, -.12, const [206, 40, 78], 1);
      return o;
    case 'hearts' || 'roses' || 'genda':
      final o = Raster(Uint8List.fromList(r.px), W, H), rnd = Random(11), around = 2 * (W + H), genda = frame == 'genda';
      final n = around ~/ (m * (genda ? 1.25 : 1.35));
      for (var pass = 0; pass < (genda ? 1 : 2); pass++) {
        for (var i = 0; i < n; i++) {
          var d = (i + pass * .5) * around / n;
          final double x, y;
          if (d < W) {
            (x, y) = (d, 0);
          } else if ((d -= W) < H) {
            (x, y) = (W * 1.0, d);
          } else if ((d -= H) < W) {
            (x, y) = (W - d, H * 1.0);
          } else {
            (x, y) = (0, H - (d - W));
          }
          final k = m * (genda ? .35 : pass == 0 ? .1 + rnd.nextDouble() * .3 : .3 + rnd.nextDouble() * .5), cx = x + (W / 2 - x).sign * k, cy = y + (H / 2 - y).sign * k;
          if (frame == 'hearts') {
            const cols = [[214, 26, 62], [240, 84, 124], [250, 150, 172], [180, 14, 48], [252, 222, 226]];
            _heart3(o, cx, cy, m * (.7 + rnd.nextDouble() * .55), rnd.nextDouble() - .5, cols[rnd.nextInt(5)], 1);
          } else if (genda) {
            _bloom(o, cx, cy, m * (.82 + rnd.nextDouble() * .16), rnd.nextDouble() * 6, i % 3 == 2 ? const [255, 196, 20] : const [250, 128, 8], 16, .8);
          } else if (pass == 0 || i % 2 == 0) {
            pass == 0 ? _petal3(o, cx, cy, m * .95, rnd.nextDouble() * 6, .3, const [58, 122, 62], 1, leaf: true) : _bloom(o, cx, cy, m * (.95 + rnd.nextDouble() * .35), rnd.nextDouble() * 6, i % 4 == 0 ? const [246, 158, 176] : const [196, 14, 44], 5, .3);
          }
        }
      }
      return o;
    case 'wood':
      return _moulding(r, (m * 1.7).round(), (a, d, face, s) {
        final g = _cloud(a * .55 + s * 31, d * 7 + s * 17), ring = .5 + .5 * sin((d * 5 + g * 7) * 3.1), fine = _noise(a * 3 + s * 9, d * 60);
        final round = cos((d - .42) * 2.6), l = (.62 + .34 * round) * (1 + .16 * face * (d < .42 ? 1 : -1)) * (d > .9 ? .55 : 1) * (.86 + .2 * fine);
        return [(126 + 52 * ring) * l, (74 + 38 * ring) * l, (38 + 20 * ring) * l];
      });
    case 'gold':
      return _moulding(r, (m * 1.6).round(), (a, d, face, s) {
        // Two ridges with a groove of beads between them.
        final groove = d > .42 && d < .66, b = a * 3.2 % 1 - .5, e = (d - .54) / .24, bead = max(0.0, 1 - (b * b + e * e * .25) * 5);
        final slope = groove ? -b * 1.6 * bead - e : cos(d * (d < .42 ? 7.5 : 9.2) + (d < .42 ? 0 : 3)), n = slope * face * .8 + _noise(a * .7 + s * 5, d * 3) * .5;
        final sky = .5 + .5 * sin(n * 4.2 + .6), l = (groove ? .3 + .7 * bead : 1) * (.34 + .78 * sky), hot = pow(sky, 9) * 120 * (groove ? bead : 1);
        return [232 * l + hot, 174 * l + hot * .92, 72 * l + hot * .6];
      });
    case 'gallery':
      final mat = (m * 1.9).round(), line = max(2, (m * .5).round());
      final a = _sheet(W + mat * 2, H + mat * 2, (x, y) => _paper(x, y, const [244, 242, 236], unit, 4));
      // The bevel where the card is cut shows its white core.
      final cut = max(1, (m * .16).round());
      for (var y = mat - cut; y < mat + H + cut; y++) {
        for (var x = mat - cut; x < mat + W + cut; x++) {
          final top = y - (mat - cut) < cut || x - (mat - cut) < cut;
          top ? _mix(a, x, y, 1, 206, 203, 196) : _mix(a, x, y, 1, 255, 255, 255);
        }
      }
      _lay(a, r, mat, mat);
      _inner(a, mat, mat, W, H, max(1, cut));
      return _moulding(a, line + 2, (q, d, face, s) {
        final l = 34 + 26 * face * (d < .5 ? 1 : -.6) + 10 * _noise(q, d * 4);
        return [l, l, l + 3];
      });
    case 'velvet':
      // The photo seen through a heart cut out of red cloth.
      final o = Raster(Uint8List.fromList(r.px), W, H), size = min(W / 1.26, H / 1.14), wide = min(1.35, W / 1.26 / size), foot = H * .5 + size * .555;
      for (var y = 0; y < H; y++) {
        for (var x = 0; x < W; x++) {
          final u = ((x - W / 2) / size / wide).abs(), v = (foot - y) / size, q = max(0.0, u + v) / 2, s = 1 / size;
          final d = u + v > 1 ? sqrt(pow(u - .25, 2) + pow(v - .75, 2)) - .35355 : sqrt(min(u * u + pow(v - 1, 2), pow(u - q, 2) + pow(v - q, 2))) * (u > v ? 1 : -1), a = _smooth(-s, s, d);
          if (a < 1) _mix(o, x, y, .6 * _smooth(-.07, 0, d), 14, 2, 6);
          if (a <= 0) continue;
          final fold = .5 + .5 * sin(x / big * 13 + y / big * 5 + 5 * _cloud(x / big * 2, y / big * 2.4)), l = .5 + .62 * fold * fold + ((_hash(x, y) & 31) - 15) * .004, rim = 1 - _smooth(0, .012, (d - .02).abs());
          _mix(o, x, y, a, 142 * l + rim * 190, 14 * l + rim * 142, 38 * l + rim * 62);
        }
      }
      return o;
    case 'filmstrip':
      final side = (m * 1.7).round(), o = _sheet(W + side * 2, H + m, (x, y) {
        final in_ = x < side ? x / side : (W + side * 2 - 1 - x) / side, step = side * .95, q = (y % step) / step - .5, u = ((in_ - .52).abs() - .2) * side, v = (q.abs() - .24) * side, hole = max(u, v);
        final base = 22 + 8 * _noise(x * .05, y * .008), k = in_ < 0 || in_ > 1 ? 0.0 : 1 - _smooth(-1.2, 1.2, hole * 1.0);
        return [base * (1 - k) + 236 * k, (base - 3) * (1 - k) + 230 * k, (base - 5) * (1 - k) + 218 * k];
      });
      _lay(o, r, side, m ~/ 2);
      return o;
    case 'stamp':
      final e = (m * 1.3).round(), ow = W + e * 2, oh = H + e * 2, step = m * .95, nx = (ow / step).round(), ny = (oh / step).round();
      final o = _sheet(ow, oh, (x, y) {
        double bite(double at, double from, double len, int n) {
          final s = len / n, q = (at / s).round() * s;
          return sqrt(pow(at - q, 2) + from * from) - s * .3;
        }

        final d = [bite(x * 1.0, y * 1.0, ow * 1.0, nx), bite(x * 1.0, oh - 1.0 - y, ow * 1.0, nx), bite(y * 1.0, x * 1.0, oh * 1.0, ny), bite(y * 1.0, ow - 1.0 - x, oh * 1.0, ny)].reduce(min);
        final k = _smooth(-.8, .8, d), c = _paper(x, y, const [250, 246, 236], unit), l = 1 - .18 * (1 - _smooth(0, m * .3, d));
        return [(c[0] * l) * k + 92 * (1 - k), (c[1] * l) * k + 74 * (1 - k), (c[2] * l) * k + 84 * (1 - k)];
      });
      _lay(o, r, e, e);
      return o;
    case 'scrap':
      // Brown paper, a white-edged print, and two bits of tape.
      final e = (m * 2.1).round(), b = max(2, (m * .45).round()), ow = W + e * 2, oh = H + e * 2, o = _sheet(ow, oh, (x, y) {
        final fibre = _noise(x * .5 / unit, y * .04 / unit) * 10 + _noise(x * .03 / unit, y * .6 / unit + 50) * 10;
        return _paper(x, y, [186 + fibre, 150 + fibre, 108 + fibre], unit, 18);
      });
      _drop(o, e - b, e - b, W + b * 2, H + b * 2, max(2, m ~/ 2), .55, m ~/ 6, m ~/ 3);
      _lay(o, _sheet(W + b * 2, H + b * 2, (x, y) => _paper(x, y, const [252, 250, 246], unit, 3)), e - b, e - b);
      _lay(o, r, e, e);
      for (final (x, y, t) in [(e + W * .5, e - b * 1.0, -.05), (ow - e * 1.0, oh - e * 1.0, -.8), (e * 1.0, oh - e * 1.0, .8)]) {
        final len = m * 2.3;
        _over(o, x, y, len, t, 1.1, (px, py, u, v) {
          final jag = .02 * sin(v * 90), a = (1 - _smooth(.97, 1.0, u.abs() + jag)) * (1 - _smooth(.3, .32, v.abs()));
          _mix(o, px, py, a * .72, 244 - 16 * _noise(u * 9, v * 30), 232 - 16 * _noise(u * 9, v * 30), 190);
          _mix(o, px, py, .2 * (1 - _smooth(.32, .4, v.abs())) * (1 - _smooth(.98, 1.05, u.abs())) * _smooth(.28, .33, v), 30, 20, 10);
        });
      }
      return o;
    case 'torn':
      final o = Raster(Uint8List.fromList(r.px), W, H), e = m * 1.15;
      for (var y = 0; y < H; y++) {
        for (var x = 0; x < W; x++) {
          final d = [x, W - 1 - x, y, H - 1 - y].reduce(min).toDouble();
          if (d > e * 1.9) continue;
          final n = _cloud(x / m * 1.3, y / m * 1.3) * e * 1.0 + _noise(x / unit * .5, y / unit * .5) * e * .12, out = d - e * .22 - n * .8, core = out - e * .2 * (.5 + _noise(x / m * 2.0, y / m * 2.0 + 40));
          // Outside is the table, then the white torn core, then the print.
          _mix(o, x, y, .45 * (1 - _smooth(0, e * .3, core)), 30, 24, 22);
          final p = _paper(x, y, const [248, 245, 238], unit, 26);
          _mix(o, x, y, 1 - _smooth(-.8, .8, core), p[0], p[1], p[2]);
          final sh = .55 + .45 * _smooth(-e * .35, -e * .02, -out.abs());
          _mix(o, x, y, 1 - _smooth(-.8, .8, out), 96 * (1.55 - sh), 72 * (1.55 - sh), 62 * (1.55 - sh));
        }
      }
      return o;
    case 'lights':
      final o = _each(r, (i, x, y, p, at) => _grade(p, at, dark: .1 + .16 * _corner(x, y, W, H)));
      const cols = [[255, 196, 96], [255, 214, 140], [255, 170, 70]];
      for (final (row, lift) in const [(0, .02), (1, .075)]) {
        final n = 9 + row, sag = big * (.05 + .02 * row);
        double wire(double x) {
          final q = (x / W * 3 + row * .5) % 1;
          return big * lift + sag * 4 * q * (1 - q);
        }

        for (var x = 0; x < W; x++) {
          final y = wire(x * 1.0);
          for (var k = -1; k <= 1; k++) {
            _mix(o, x, y.round() + k, k == 0 ? .8 : .3, 30, 26, 22);
          }
        }
        for (var i = 0; i <= n; i++) {
          final x = W * (i + .3 * row) / n, y = wire(x) + m * .42;
          _lamp(o, x, y, m * .62, cols[(i + row) % 3], .95);
        }
      }
      return o;
    case 'neon':
      final o = _each(r, (i, x, y, p, at) => _grade(p, at, dark: .12 + .3 * _corner(x, y, W, H))), inset = m * 1.0, rad = m * 1.4;
      for (var y = 0; y < H; y++) {
        for (var x = 0; x < W; x++) {
          final qx = (x - W / 2).abs() - (W / 2 - inset - rad), qy = (y - H / 2).abs() - (H / 2 - inset - rad), d = (sqrt(pow(max(0, qx), 2) + pow(max(0, qy), 2)) + min(0.0, max(qx, qy)) - rad).abs() / m;
          if (d > 3) continue;
          final t = x / W * .5 + y / H * .5, c = [255 * (1 - t) + 60 * t, 60 * (1 - t) + 200 * t, 170 * (1 - t) + 255 * t], tube = exp(-d * d * 60);
          _glow(o, x, y, .62 * exp(-d * 2.1) + .25 * exp(-d * .8), c[0], c[1], c[2]);
          _mix(o, x, y, tube, 255, 236, 250);
        }
      }
      return o;
  }
  return r;
}

/// A flower from above: rings of petals, each a little higher than the last.
void _bloom(Raster r, double cx, double cy, double size, double turn, List<int> col, int petals, double inner) {
  _over(r, cx + size * .15, cy + size * .22, size, 0, 1.4, (x, y, u, v) => _mix(r, x, y, .4 * (1 - _smooth(.6, 1.35, sqrt(u * u + v * v))), 20, 4, 8));
  _over(r, cx, cy, size, 0, 1.15, (x, y, u, v) {
    final d = sqrt(u * u + v * v), a = atan2(v, u) + turn;
    for (var k = 4; k >= 0; k--) {
      // The innermost ring that covers this dot is the one that is seen.
      final reach = 1 - k * .2, q = (a * petals * (1 - k * .1 * inner) / _tau + k * .5) % 1 - .5, edge = reach * (petals > 10 ? (1 - q * q * .55) * (.96 + .05 * sin(a * 23 + k)) : 1 - q * q * .5);
      final s = 1.3 / size;
      if (d > edge + s) continue;
      final near = _smooth(reach - .3, edge, d), l = (.5 + .5 * near) * (.72 + .09 * k) * (1 + .22 * (-.5 * u - .75 * v)) + .1 * (.5 - q.abs());
      _mix(r, x, y, 1 - _smooth(-s, s, d - edge), col[0] * l + 26 * near, col[1] * l + 22 * near, col[2] * l + 20 * near);
      return;
    }
  });
}

import 'dart:math';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';

const Lab gifts = {'heart': ('Dil', 'Heart'), 'box': ('Tohfa', 'Gift'), 'rose': ('Gulab', 'Rose'), 'moon': ('Chaand sitara', 'Moon and star')};

/// A scene in layers, "2.5D": flat shapes with a side, light and a shadow, set
/// one behind the other and moved apart as it is turned. Drawn as shapes, so
/// it is sharp on every screen and easy on every phone.
class GiftScene extends StatefulWidget {
  final String kind;
  final bool still;
  const GiftScene(this.kind, {super.key, this.still = false});

  /// Tests wait until nothing moves; this never would.
  @visibleForTesting
  static bool frozen = false;
  @override
  State<GiftScene> createState() => _GiftSceneState();
}

class _GiftSceneState extends State<GiftScene> with SingleTickerProviderStateMixin {
  late final Ticker ticker = createTicker((d) {
    time.value = before + d.inMicroseconds / 1e6;
    // Left lying open, it goes to rest and spares the battery.
    if (d.inSeconds > 90) _rest();
  });
  double before = 0;
  final time = ValueNotifier(0.0);
  Offset turn = Offset.zero;
  void _rest() {
    before = time.value;
    ticker.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final move = !widget.still && !GiftScene.frozen && !MediaQuery.disableAnimationsOf(context);
    if (move && !ticker.isActive && before == 0) ticker.start();
    if (!move && !widget.still) time.value = 3; // opened, and at rest
  }

  @override
  void dispose() {
    ticker.dispose();
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepaintBoundary(child: CustomPaint(painter: _GiftPainter(time, widget.kind, turn, widget.still), size: Size.infinite));
    if (widget.still) return p;
    return GestureDetector(onPanUpdate: (d) {
      setState(() => turn = Offset((turn.dx + d.delta.dx * .008).clamp(-1, 1), (turn.dy + d.delta.dy * .008).clamp(-1, 1)));
      if (!ticker.isActive && !GiftScene.frozen && !MediaQuery.disableAnimationsOf(context)) ticker.start();
    }, child: p);
  }
}

class _GiftPainter extends CustomPainter {
  final ValueNotifier<double> time;
  final String kind;
  final Offset turn;
  final bool still;
  _GiftPainter(this.time, this.kind, this.turn, this.still) : super(repaint: time);

  static final _heart = () {
    final p = Path();
    for (var i = 0; i < 96; i++) {
      final t = i / 96 * 2 * pi, x = pow(sin(t), 3) * .94, y = -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) / 17 - .12;
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    return p..close();
  }();
  static final _star = () {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 1.0 : .47, t = i * pi / 5;
      i == 0 ? p.moveTo(0, -r) : p.lineTo(sin(t) * r, -cos(t) * r);
    }
    return p..close();
  }();
  static final _petal = Path()..moveTo(0, .08)..cubicTo(-.72, -.12, -.66, -.98, -.16, -1)..quadraticBezierTo(0, -.94, .16, -1)..cubicTo(.66, -.98, .72, -.12, 0, .08);
  static final _leaf = Path()..moveTo(0, 0)..cubicTo(-.5, -.3, -.38, -.85, 0, -1.15)..cubicTo(.38, -.85, .5, -.3, 0, 0);

  @override
  void paint(Canvas canvas, Size s) {
    if (s.isEmpty) return;
    canvas.clipRect(Offset.zero & s);
    final t = time.value, u = min(s.width, s.height), c = Offset(s.width / 2, s.height * (still ? .44 : .43));
    // It sways a little by itself; a finger turns it further.
    final v = Offset((turn.dx + sin(t * .9) * .3).clamp(-1.0, 1.0), (turn.dy + cos(t * .7) * .16).clamp(-1.0, 1.0));
    final (glow, deep) = switch (kind) { 'box' => (const Color(0xFF7A2E6C), const Color(0xFF1D0B2A)), 'moon' => (const Color(0xFF2B4A92), const Color(0xFF090E2B)), 'rose' => (const Color(0xFF8A2448), const Color(0xFF1C0A1E)), _ => (const Color(0xFF9C2450), const Color(0xFF200920)) };
    canvas.drawRect(Offset.zero & s, Paint()..shader = RadialGradient(center: Alignment(0, still ? -.12 : -.14), radius: .95, colors: [glow, Color.lerp(glow, deep, .62)!, deep], stops: const [0, .5, 1]).createShader(Offset.zero & s));
    _air(canvas, s, u, v, t, false);
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    final open = still ? 0.0 : Curves.easeOutCubic.transform(((t - .7) / 1.2).clamp(0, 1));
    // The shadow on the ground says where the thing floats.
    if (kind != 'moon') _soft(canvas, Rect.fromCenter(center: Offset(-v.dx * u * .05, u * .43), width: u * .62, height: u * .09), Colors.black.withValues(alpha: .5));
    switch (kind) {
      case 'box': _box(canvas, u, v, t, open);
      case 'moon': _moon(canvas, u, v, t);
      case 'rose': _rose(canvas, u, v, t, still ? 1 : .55 + .45 * open);
      default: _bigHeart(canvas, u, v, t);
    }
    canvas.restore();
    _air(canvas, s, u, v, t, true);
  }

  /// A soft glow or shadow, round or flat.
  static void _soft(Canvas c, Rect r, Color col) {
    c
      ..save()
      ..translate(r.center.dx, r.center.dy)
      ..scale(r.width / 2, r.height / 2)
      ..drawCircle(Offset.zero, 1, Paint()..shader = RadialGradient(colors: [col, col.withValues(alpha: col.a * .45), col.withValues(alpha: 0)], stops: const [.1, .5, 1]).createShader(const Rect.fromLTWH(-1, -1, 2, 2)))
      ..restore();
  }

  /// Lights and small hearts, behind the thing or in front of it.
  void _air(Canvas canvas, Size s, double u, Offset v, double t, bool front) {
    final r = Random(front ? 21 : 5), night = kind == 'moon';
    for (var i = 0; i < (front ? 7 : 26); i++) {
      final z = front ? .8 + r.nextDouble() * .5 : r.nextDouble() * .55, x = r.nextDouble(), late = r.nextDouble(), sway = r.nextDouble() * 6.28, speed = .035 + z * .045;
      final y = night && !front ? r.nextDouble() : 1.12 - (late + t * speed) % 1 * 1.24;
      final at = Offset(x * s.width + sin(t * .8 + sway) * u * .02, y * s.height) - v * u * (front ? .13 : -.05) * z, beat = .5 + .5 * sin(t * 1.6 + sway);
      if (night && !front) {
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..scale(u * (.004 + .011 * z) * (.75 + .35 * beat));
        canvas.drawPath(_star, Paint()..color = const Color(0xFFFFF2CF).withValues(alpha: .35 + .6 * beat));
        canvas.restore();
      } else if (!front && i.isEven) {
        final rad = u * (.02 + .05 * z), box = Rect.fromCircle(center: at, radius: rad);
        canvas.drawOval(box, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFC9A0).withValues(alpha: .05 + .1 * beat), const Color(0xFFFFB0B8).withValues(alpha: .16 + .16 * beat), const Color(0x00FFB0B8)], stops: const [0, .86, 1]).createShader(box));
      } else {
        final size = u * (front ? .022 + .02 * z : .012 + .03 * z);
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(sin(t + sway) * .35)
          ..scale(size);
        if (night) {
          canvas.drawPath(_star, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFE9A8), Color(0xFFE9A32B)]).createShader(const Rect.fromLTWH(-1, -1, 2, 2)));
        } else if (kind == 'rose') {
          canvas.drawPath(_petal.shift(const Offset(0, .45)), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFF9DB0), Color(0xFFC21F47)]).createShader(const Rect.fromLTWH(-1, -1, 2, 2)));
        } else {
          canvas.drawPath(_heart, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFF9DB4), Color(0xFFD42A5B)]).createShader(const Rect.fromLTWH(-1, -1, 2, 2))..color = Colors.white.withValues(alpha: front ? 1 : .6));
        }
        canvas.restore();
      }
    }
  }

  /// The side of a thing: its outline drawn from the back to the front.
  void _side(Canvas c, Path p, double depth, Offset v, Color back, Color front) {
    final d = Offset(-v.dx * depth, -v.dy * depth + depth * .22), n = max(8, (d.distance * 1.2).ceil()).clamp(8, 40);
    for (var i = 0; i < n; i++) {
      final k = 1 - i / n;
      c.drawPath(p.shift(d * k), Paint()..color = Color.lerp(front, back, k)!);
    }
  }

  Path _at(Path p, double size, [Offset o = Offset.zero, double turn = 0, double sx = 1]) => p.transform((Matrix4.identity()..translateByDouble(o.dx, o.dy, 0, 1)..rotateZ(turn)..scaleByDouble(size * sx, size, 1, 1)).storage);

  void _bigHeart(Canvas c, double u, Offset v, double t) {
    final q = t % 1.5, beat = 1 + .045 * exp(-pow((q - .15) / .08, 2)) + .03 * exp(-pow((q - .4) / .09, 2)), size = u * .33 * beat, thin = cos(v.dx * .55);
    final p = _at(_heart, size, Offset(0, sin(t) * u * .01), v.dx * .06, thin), box = p.getBounds();
    _soft(c, box.inflate(u * .16), const Color(0xFFFF5C86).withValues(alpha: .42));
    _side(c, p, u * .13, v, const Color(0xFF4A0620), const Color(0xFFA01440));
    c.drawPath(p, Paint()..shader = RadialGradient(center: Alignment(-.45 - v.dx * .4, -.6 - v.dy * .3), radius: 1.15, colors: const [Color(0xFFFF8FA6), Color(0xFFF0365F), Color(0xFFC20F3E)], stops: const [0, .45, 1]).createShader(box));
    // A raised rim, then the inner face.
    c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = u * .012..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withValues(alpha: .75), Colors.white.withValues(alpha: .05), const Color(0xFF6C0626).withValues(alpha: .6)], stops: const [0, .5, 1]).createShader(box));
    final inner = _at(_heart, size * .8, Offset(v.dx * u * .012, sin(t) * u * .01 + v.dy * u * .012), v.dx * .06, thin), ib = inner.getBounds();
    c.drawPath(inner, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [const Color(0xFFFF7592).withValues(alpha: .9), const Color(0xFFE12652).withValues(alpha: .5), const Color(0xFFFF4F78).withValues(alpha: .75)]).createShader(ib));
    c
      ..save()
      ..clipPath(p);
    final shine = Rect.fromCenter(center: Offset(-size * .45 - v.dx * size * .16, -size * .52), width: size * .62, height: size * .34);
    c
      ..translate(shine.center.dx, shine.center.dy)
      ..rotate(-.6);
    final sr = Rect.fromCenter(center: Offset.zero, width: shine.width, height: shine.height);
    c.drawOval(sr, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .85), Colors.white.withValues(alpha: .06)]).createShader(sr));
    c.restore();
  }

  void _box(Canvas c, double u, Offset v, double t, double open) {
    final w = u * .56, h = u * .36, top = u * .02, lh = u * .11, up = open * u * .22 + sin(t * 1.4) * u * .008 * open;
    const back = Color(0xFF3B0A33), side = Color(0xFF7B1C5E);
    final body = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2, top, w, h), Radius.circular(u * .025)));
    if (open > 0) _soft(c, Rect.fromCenter(center: Offset(0, top - u * .04), width: w * 2, height: u * 1.05), const Color(0xFFFFE7A0).withValues(alpha: .85 * open));
    _side(c, body, u * .1, v, back, side);
    Paint face(Rect r, List<Color> l) => Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: l).createShader(r);
    c.drawPath(body, face(body.getBounds(), const [Color(0xFFE85AA0), Color(0xFFC02C7C), Color(0xFF9A1C66)]));
    // Dots on the paper.
    c
      ..save()
      ..clipPath(body);
    for (var y = 0; y < 4; y++) {
      for (var x = 0; x < 7; x++) {
        c.drawCircle(Offset(-w / 2 + (x + (y.isOdd ? .9 : .4)) * w / 6.6, top + (y + .75) * h / 4), u * .011, Paint()..color = Colors.white.withValues(alpha: .28));
      }
    }
    c.drawRect(Rect.fromLTWH(-w / 2, top, w, h * .2), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: .35), Colors.transparent]).createShader(Rect.fromLTWH(0, top, w, h * .2)));
    c.restore();
    const gold = [Color(0xFFFFE9A6), Color(0xFFF2B93B), Color(0xFFC98512)];
    final band = Rect.fromLTWH(-u * .04, top, u * .08, h);
    c.drawRect(band, face(band, gold));
    if (open > 0) {
      // Hearts come out of it.
      for (var i = 0; i < 11; i++) {
        final k = (t * .32 + i / 11) % 1, z = .6 + (i * 37 % 10) / 14, p = _at(_heart, u * .045 * z * min(1, k * 5) * open, Offset(sin(i * 2.4 + t * .8) * w * .42 * (.3 + k) - v.dx * u * .06 * z, top - k * u * .55 * open), sin(t * 2 + i) * .4), a = ((1 - k) * 2.5).clamp(0.0, 1.0);
        c.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [const Color(0xFFFFB3C4).withValues(alpha: a), (i.isEven ? const Color(0xFFF0365F) : const Color(0xFFFF8A3C)).withValues(alpha: a)]).createShader(p.getBounds()));
      }
    }
    c
      ..save()
      ..translate(-v.dx * u * .015 + open * u * .05, top - up)
      ..rotate(open * .16 + v.dx * .02);
    final lid = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-w * .55, -lh, w * 1.1, lh), Radius.circular(u * .022)));
    _side(c, lid, u * .11, v, back, side);
    c.drawPath(lid, face(lid.getBounds(), const [Color(0xFFFF7DB6), Color(0xFFD5398C), Color(0xFFAF2474)]));
    final lb = Rect.fromLTWH(-u * .046, -lh, u * .092, lh);
    c.drawRect(lb, face(lb, gold));
    c.drawLine(Offset(-w * .53, -lh + u * .006), Offset(w * .53, -lh + u * .006), Paint()..color = Colors.white.withValues(alpha: .5)..strokeWidth = u * .006);
    for (final k in [-1.0, 1.0]) {
      final loop = Path()..moveTo(0, -lh)..cubicTo(k * u * .07, -lh - u * .2, k * u * .27, -lh - u * .17, k * u * .22, -lh - u * .05)..cubicTo(k * u * .19, -lh + u * .02, k * u * .06, -lh - u * .01, 0, -lh);
      _side(c, loop, u * .03, v, const Color(0xFF8A5406), const Color(0xFFB87A10));
      c.drawPath(loop, face(loop.getBounds(), k < 0 ? gold : const [Color(0xFFFFDD85), Color(0xFFEBAC2C), Color(0xFFBE7A0C)]));
      final hole = Path()..moveTo(k * u * .04, -lh - u * .025)..cubicTo(k * u * .09, -lh - u * .13, k * u * .2, -lh - u * .13, k * u * .175, -lh - u * .06)..cubicTo(k * u * .15, -lh - u * .02, k * u * .08, -lh - u * .02, k * u * .04, -lh - u * .025);
      c.drawPath(hole, Paint()..color = const Color(0xFF9A5F08).withValues(alpha: .75));
    }
    final knot = Rect.fromCenter(center: Offset(0, -lh - u * .022), width: u * .085, height: u * .07);
    c.drawRRect(RRect.fromRectAndRadius(knot, Radius.circular(u * .024)), face(knot, gold));
    c.restore();
  }

  void _moon(Canvas c, double u, Offset v, double t) {
    final o = Offset(-u * .04, -u * .02 + sin(t * .8) * u * .012), rad = u * .31;
    _soft(c, Rect.fromCircle(center: o, radius: u * .52), const Color(0xFFFFE3A0).withValues(alpha: .34));
    final moon = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: o, radius: rad)), Path()..addOval(Rect.fromCircle(center: o + Offset(rad * .52, -rad * .2), radius: rad * .82)));
    _side(c, moon, u * .09, v, const Color(0xFF6E3F05), const Color(0xFFC07E16));
    final b = Rect.fromCircle(center: o, radius: rad);
    c.drawPath(moon, Paint()..shader = RadialGradient(center: Alignment(-.7 - v.dx * .3, -.5), radius: 1.2, colors: const [Color(0xFFFFF6D0), Color(0xFFFFD66B), Color(0xFFEBA024)]).createShader(b));
    c
      ..save()
      ..clipPath(moon);
    for (final (x, y, r) in const [(-.62, .1, .11), (-.45, .5, .08), (-.72, -.3, .06), (-.1, .8, .07), (-.42, -.68, .05)]) {
      final at = o + Offset(x, y) * rad;
      c.drawCircle(at, r * rad, Paint()..color = const Color(0xFFC98616).withValues(alpha: .42));
      c.drawCircle(at + Offset(r * rad * .22, r * rad * .26), r * rad * .86, Paint()..color = const Color(0xFFFFDF86).withValues(alpha: .75));
    }
    c.restore();
    c.drawPath(moon, Paint()..style = PaintingStyle.stroke..strokeWidth = u * .007..color = Colors.white.withValues(alpha: .55));
    // Stars hang at different distances and so swing apart.
    for (final (x, y, size, z) in const [(.13, .02, .085, 1.0), (.3, -.13, .05, .5), (.27, .2, .038, 1.5)]) {
      final swing = sin(t * 1.3 + x * 9) * .1, at = Offset(x * u + v.dx * u * .06 * z, y * u);
      c.drawLine(Offset(x * u + v.dx * u * .02, -u), at, Paint()..color = const Color(0xFFFFE9B8).withValues(alpha: .45)..strokeWidth = u * .003);
      final star = _at(_star, u * size, at, swing);
      _soft(c, Rect.fromCircle(center: at, radius: u * size * 2.2), const Color(0xFFFFE08A).withValues(alpha: .4));
      _side(c, star, u * .03, v, const Color(0xFF7A4706), const Color(0xFFC98616));
      c.drawPath(star, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF7D6), Color(0xFFFFCB4F), Color(0xFFE99C1E)]).createShader(star.getBounds()));
    }
    // Clouds in front.
    for (final (x, y, size, z) in const [(-.2, .34, .19, .7), (.2, .38, .16, 1.2), (0.0, .43, .22, 1.7)]) {
      final at = Offset(x * u - v.dx * u * .08 * z + sin(t * .4 + z) * u * .015, y * u), p = Path();
      for (final (dx, dy, r) in const [(-.9, .12, .42), (-.35, -.18, .6), (.3, -.1, .52), (.85, .14, .4)]) {
        p.addOval(Rect.fromCircle(center: at + Offset(dx, dy) * u * size, radius: r * u * size));
      }
      c.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(const Color(0xFFB9C6F2), Colors.white, z / 2)!, const Color(0xFF6E82CC)]).createShader(p.getBounds()));
    }
  }

  void _rose(Canvas c, double u, Offset v, double t, double open) {
    final o = Offset(0, -u * .1);
    final stem = Path()..moveTo(0, 0)..cubicTo(u * .02, u * .2, -u * .04, u * .32, u * .01, u * .5);
    for (final (w, col) in [(.03, const Color(0xFF1C4A25)), (.018, const Color(0xFF3E8A45)), (.006, const Color(0xFF8AD07F))]) {
      c.drawPath(stem, Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = u * w..color = col);
    }
    for (final (y, k) in const [(.27, -1.0), (.33, 1.0)]) {
      final l = _at(_leaf, u * .2, Offset(-u * .01, y * u), k * (1.15 + sin(t + k) * .05) + v.dx * .1);
      _side(c, l, u * .018, v, const Color(0xFF123419), const Color(0xFF1F5A2B));
      c.drawPath(l, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: const [Color(0xFF7CC872), Color(0xFF2F7A3C), Color(0xFF1C5229)]).createShader(l.getBounds()));
    }
    _soft(c, Rect.fromCircle(center: o, radius: u * .42), const Color(0xFFFF5C86).withValues(alpha: .35));
    const n = [7, 7, 6, 5, 4, 3];
    for (var k = 0; k < n.length; k++) {
      final size = u * (.31 - k * .047) * (k < 3 ? .6 + .4 * open : 1), at = o + Offset(v.dx * u * .016 * k, v.dy * u * .016 * k - u * .004 * k), hot = k / (n.length - 1);
      for (var i = 0; i < n[k]; i++) {
        final p = _at(_petal, size, at, i * 2 * pi / n[k] + k * .47 + sin(t * .7 + k) * .015, 1.12), b = Rect.fromCircle(center: at, radius: size);
        c.drawPath(p.shift(Offset(-v.dx * u * .008, u * .009)), Paint()..color = const Color(0xFF3C0416).withValues(alpha: .38));
        c.drawPath(p, Paint()..shader = RadialGradient(colors: [Color.lerp(const Color(0xFF6A0424), const Color(0xFF4E0219), hot)!, Color.lerp(const Color(0xFFC3143F), const Color(0xFFA60C33), hot)!, Color.lerp(const Color(0xFFFF6A88), const Color(0xFFE8335C), hot)!], stops: const [.12, .62, 1]).createShader(b));
        c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = u * .0035..color = const Color(0xFFFFB3C2).withValues(alpha: .5));
      }
    }
    final eye = o + v * u * .09;
    for (var i = 0; i < 3; i++) {
      c.drawArc(Rect.fromCircle(center: eye, radius: u * (.034 - i * .01)), i * 2.2 + .4, 4.2, false, Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = u * .009..color = Color.lerp(const Color(0xFFD62A52), const Color(0xFF5E0420), i / 2)!);
    }
    // Two drops of dew.
    for (final (x, y, r) in const [(-.15, -.12, .014), (.12, .09, .01)]) {
      final at = o + Offset(x, y) * u;
      c.drawCircle(at, r * u, Paint()..color = Colors.white.withValues(alpha: .35));
      c.drawCircle(at - Offset(r, r) * u * .35, r * u * .35, Paint()..color = Colors.white.withValues(alpha: .95));
    }
  }

  @override
  bool shouldRepaint(_GiftPainter o) => o.kind != kind || o.turn != turn || o.still != still;
}

/// Opened by the one who received it, or by the sender to see it again.
class GiftPage extends StatelessWidget {
  final J x;
  const GiftPage(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Scaffold(
      backgroundColor: const Color(0xFF1A0B20),
      body: Stack(fit: StackFit.expand, children: [
        Positioned.fill(child: GiftScene(x['s'] ?? 'heart')),
        Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: Container(
          padding: EdgeInsets.fromLTRB(28, 70, 28, 34 + MediaQuery.paddingOf(context).bottom), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xE0160818), Color(0x00160818)])),
          child: Column(children: [
            Text(x['x'], textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontFamily: 'Baloo', fontSize: 25, height: 1.4, fontVariations: [FontVariation('wght', 600)])),
            const SizedBox(height: 6),
            Text(x['out'] == true ? a.name : a.partner, style: const TextStyle(color: Color(0xFFFFD9A0), fontSize: 17)),
          ]),
        ))),
        Positioned(left: 4, top: 4 + MediaQuery.paddingOf(context).top, child: IconButton(tooltip: a.tr('Band karo', 'Close'), color: Colors.white, icon: const Icon(Icons.close, size: 28), onPressed: () => Navigator.pop(context))),
      ]),
    );
  }
}

class GiftMaker extends StatefulWidget {
  const GiftMaker({super.key});
  @override
  State<GiftMaker> createState() => _GiftMakerState();
}

class _GiftMakerState extends State<GiftMaker> {
  final c = TextEditingController();
  String kind = 'heart';
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('Surprise', 'Surprise'), [
      ClipRRect(borderRadius: BorderRadius.circular(22), child: AspectRatio(aspectRatio: .95, child: GiftScene(kind, key: ValueKey(kind)))),
      const SizedBox(height: 8),
      Text(a.tr('Ungli se hila kar dekho', 'Move it with a finger'), textAlign: TextAlign.center, style: context.text.bodySmall),
      const SizedBox(height: 10),
      Chips<String>(options: say(a, gifts), selected: {kind}, onTap: (k) => setState(() => kind = k)),
      const SizedBox(height: 14),
      TextField(controller: c, maxLength: 120, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: a.tr('Saath me do shabd', 'A few words with it'), hintText: a.hindi ? 'ये सिर्फ़ तुम्हारे लिए' : 'Ye sirf tumhare liye')),
      if (a.paired)
        Doing(a.tr('${a.partner} ko bhejo', 'Send to ${a.partner}'), () async {
          final nav = Navigator.of(context), root = nav.context, x = c.text.trim();
          await a.sendLove('gift', x.isEmpty ? (a.hindi ? 'ये सिर्फ़ तुम्हारे लिए' : 'Ye sirf tumhare liye') : x, extra: {'s': kind});
          nav.popUntil((r) => r.isFirst);
          a.showChat();
          a.auto ? a.syncNow().ignore() : root.mounted ? await deliver(root) : null;
        }),
    ]);
  }
}

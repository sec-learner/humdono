import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart' show Festival;
import '../core/dates.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';
import 'wish_page.dart';

/// Two colours and the ink for the small shapes of each look.
const _looks = {
  'diya': (Color(0xFF3A1245), Color(0xFF8E2A3E), Color(0xFFFFC34D)), 'rang': (Color(0xFF7A2482), Color(0xFFC2355B), Color(0xFFFFD166)), 'suraj': (Color(0xFF8F3A12), Color(0xFFB8611A), Color(0xFFFFE08A)),
  'chaand': (Color(0xFF0E2A3F), Color(0xFF17605A), Color(0xFFF4E3A8)), 'raat': (Color(0xFF141B4D), Color(0xFF3B3A8C), Color(0xFFFFE6A3)), 'aag': (Color(0xFF5A1414), Color(0xFFA8401A), Color(0xFFFFB74A)),
  'fatake': (Color(0xFF0C1033), Color(0xFF3A1B5C), Color(0xFFFFD978)), 'toran': (Color(0xFF6E1F1A), Color(0xFF9C3B1B), Color(0xFFFFC24A)), 'rangoli': (Color(0xFF12324A), Color(0xFF5A2A63), Color(0xFFFFCF6B)),
  'ladi': (Color(0xFF10212F), Color(0xFF2C3E63), Color(0xFFFFE3A0)), 'patang': (Color(0xFF1C5C97), Color(0xFF2F6FA3), Color(0xFFFFF0B8)), 'barf': (Color(0xFF12405A), Color(0xFF2B6C86), Color(0xFFFFFFFF)), 'sona': (Color(0xFF0F3A33), Color(0xFF0B2A2A), Color(0xFFE9C46A)),
  'phool': (Color(0xFF7A2350), Color(0xFFAE4468), Color(0xFFFFD0DC)), 'jhanda': (Color(0xFF14315E), Color(0xFF1F5A4C), Color(0xFFFFFFFF)), 'dil': (Color(0xFF7D1738), Color(0xFFB9345A), Color(0xFFFFB3C4)),
};

const Lab festDesigns = {
  'diya': ('Diye', 'Lamps'), 'fatake': ('Aatishbaazi', 'Fireworks'), 'toran': ('Gende ki toran', 'Marigold garland'), 'rangoli': ('Rangoli', 'Rangoli'), 'ladi': ('Lights ki ladi', 'Fairy lights'), 'sona': ('Sunehra', 'Gold border'),
  'phool': ('Phool', 'Flowers'), 'dil': ('Dil', 'Hearts'), 'rang': ('Gulaal', 'Colours'), 'suraj': ('Suraj', 'Sun'), 'chaand': ('Chaand', 'Moon'), 'raat': ('Taare', 'Night sky'), 'aag': ('Aag', 'Fire'), 'patang': ('Patang', 'Kites'), 'barf': ('Barf', 'Snow'), 'jhanda': ('Tiranga', 'Tricolour'),
};

String daysTo(AppState a, int day) => switch (day - a.today) { 0 => a.tr('Aaj', 'Today'), 1 => a.tr('Kal', 'Tomorrow'), final n => a.tr('$n din baad', 'In $n days') };
String festDate(AppState a, int day) => '${weekdayName(weekdayOf(day), a.en)}, ${shortDate(day)}${dateOf(day).year == dateOf(a.today).year ? '' : ' ${dateOf(day).year}'}';

/// The card of a day, made from shapes, so that it is sharp on every phone and
/// weighs nothing. A day this version does not know yet still gets a card.
class FestArt extends StatefulWidget {
  final Festival? fest;
  final String text;
  final String? from;
  final bool still;
  /// One of [festDesigns]. Without it, the day's own.
  final Object? design;
  const FestArt(this.fest, {super.key, required this.text, this.from, this.design, this.still = false});
  @override
  State<FestArt> createState() => _FestArtState();
}

class _FestArtState extends State<FestArt> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 5), value: 1);
  bool begun = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!begun && !widget.still && !MediaQuery.disableAnimationsOf(context)) c.forward(from: 0).ignore();
    begun = true;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, f = widget.fest, id = [widget.design, f?.look].where(_looks.containsKey).firstOrNull as String? ?? 'rang', look = _looks[id]!, small = widget.still, hung = const {'toran', 'ladi'}.contains(id) ? (small ? 14.0 : 24.0) : 0.0;
    return Container(
      clipBehavior: Clip.antiAlias, constraints: BoxConstraints(minHeight: small ? 190 : 300),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: softShadow(context), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [look.$1, look.$2])),
      child: CustomPaint(
        painter: _FestPainter(c, id, look.$3),
        child: Padding(
          padding: small ? EdgeInsets.fromLTRB(16, 18 + hung, 16, 40) : EdgeInsets.fromLTRB(24, 30 + hung, 24, 64),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(f?.emoji ?? '🎉', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: small ? 40 : 60, height: 1.25)),
            SizedBox(height: small ? 6 : 12),
            if (f != null) Text(f.title.get(a.hindi), textAlign: TextAlign.center, style: TextStyle(color: look.$3, fontFamily: 'Baloo', fontVariations: const [FontVariation('wght', 700)], fontSize: small ? 17 : 24, height: 1.25)),
            SizedBox(height: small ? 6 : 12),
            Text(widget.text, textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontFamily: 'Mukta', fontWeight: FontWeight.w600, fontSize: small ? 16 : 20, height: 1.4)),
            if ((widget.from ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(widget.from!, style: TextStyle(color: look.$3, fontFamily: 'Mukta', fontSize: 16))),
          ]),
        ),
      ),
    );
  }
}

class _FestPainter extends CustomPainter {
  final Animation<double> t;
  final String look;
  final Color ink;
  _FestPainter(this.t, this.look, this.ink) : super(repaint: t);
  @override
  void paint(Canvas c, Size s) {
    final r = Random(7), p = Paint(), w = s.width, h = s.height, u = w / 236;
    double beat(int i) => .72 + .28 * sin(t.value * 14 + i * 1.9);
    // Everything stays near the edges, so that the words are easy to read.
    Offset edge(int i) => Offset(i.isEven ? r.nextDouble() * w * .16 : w * (.84 + r.nextDouble() * .16), h * (.04 + r.nextDouble() * .74));
    void glow(Offset o, double size, [double k = .35]) => c.drawCircle(o, size, Paint()..shader = RadialGradient(colors: [ink.withValues(alpha: k), ink.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: size)));
    void drop(Offset o, double size, Color color) => c.drawPath(Path()..moveTo(o.dx, o.dy - size)..quadraticBezierTo(o.dx + size * .75, o.dy + size * .1, o.dx, o.dy + size * .45)..quadraticBezierTo(o.dx - size * .75, o.dy + size * .1, o.dx, o.dy - size)..close(), Paint()..color = color);
    void stars(int n) {
      for (var i = 0; i < n; i++) {
        c.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * h * .8), (.7 + r.nextDouble() * 1.1) * u, p..color = ink.withValues(alpha: .5 * beat(i)));
      }
    }

    void flower(Offset o, double size, double k) {
      for (var i = 0; i < 6; i++) {
        c.drawCircle(o + Offset.fromDirection(i * pi / 3, size * .62), size * .42, p..color = ink.withValues(alpha: k));
      }
      c.drawCircle(o, size * .32, p..color = const Color(0xFFFFC34D).withValues(alpha: min(1, k * 2)));
    }

    switch (look) {
      case 'diya':
        stars(16);
        for (var i = 0; i < 5; i++) {
          final o = Offset(w * (i + .5) / 5, h - 14 * u), f = beat(i);
          glow(o - Offset(0, 10 * u), 26 * u * f, .4);
          drop(o - Offset(0, 9 * u), 9 * u * f, ink);
          c.drawPath(Path()..moveTo(o.dx - 13 * u, o.dy - 5 * u)..quadraticBezierTo(o.dx, o.dy + 15 * u, o.dx + 13 * u, o.dy - 5 * u)..close(), p..color = const Color(0xFFD9743A));
        }
      case 'rang':
        const colors = [Color(0xFFFFD166), Color(0xFF3DDC97), Color(0xFF5BC8FF), Color(0xFFFF7BAC), Color(0xFFB28DFF)];
        for (var i = 0; i < 26; i++) {
          final o = i < 16 ? edge(i) : Offset(r.nextDouble() * w, h * (.88 + r.nextDouble() * .12)), z = (3 + r.nextDouble() * 11) * u;
          c.drawCircle(o, z * beat(i), p..color = colors[i % 5].withValues(alpha: .42));
        }
      case 'suraj':
        final o = Offset(w / 2, h + 8 * u);
        for (var i = 0; i < 15; i++) {
          final d = pi + (i + .5) * pi / 15;
          c.drawPath(Path()..moveTo(o.dx, o.dy)..lineTo(o.dx + cos(d - .035) * h, o.dy + sin(d - .035) * h)..lineTo(o.dx + cos(d + .035) * h, o.dy + sin(d + .035) * h)..close(), p..color = ink.withValues(alpha: .1 * beat(i)));
        }
        glow(o, 90 * u, .5);
        c.drawCircle(o, 34 * u, p..color = ink);
      case 'chaand':
        stars(24);
        final o = Offset(w * .86, h * .13), z = 15 * u;
        glow(o, z * 2.4, .3);
        c.drawPath(Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: o, radius: z)), Path()..addOval(Rect.fromCircle(center: o + Offset(-z * .45, -z * .2), radius: z * .85))), p..color = ink);
        final base = Path()..moveTo(0, h);
        for (var i = 0; i < 5; i++) {
          final x = w * i / 5, k = w / 5;
          base..lineTo(x, h - 12 * u)..quadraticBezierTo(x + k * .1, h - (i == 2 ? 38 : 28) * u, x + k / 2, h - (i == 2 ? 44 : 32) * u)..quadraticBezierTo(x + k * .9, h - (i == 2 ? 38 : 28) * u, x + k, h - 12 * u);
        }
        c.drawPath(base..lineTo(w, h)..close(), p..color = Colors.black.withValues(alpha: .25));
      case 'raat':
        stars(46);
        for (var i = 0; i < 2; i++) {
          final o = Offset(w * (i == 0 ? .13 : .88), h * (i == 0 ? .2 : .32)), n = min(1.0, t.value * 2);
          for (var k = 0; k < 12; k++) {
            c.drawLine(o + Offset.fromDirection(k * pi / 6, 5 * u * n), o + Offset.fromDirection(k * pi / 6, 15 * u * n), Paint()..color = ink.withValues(alpha: .6 * beat(k))..strokeWidth = 1.4 * u..strokeCap = StrokeCap.round);
          }
        }
        c.drawOval(Rect.fromCenter(center: Offset(w / 2, h + 20 * u), width: w * 1.3, height: 84 * u), p..color = Colors.white.withValues(alpha: .1));
      case 'aag':
        glow(Offset(w / 2, h), 120 * u, .4);
        for (var i = 0; i < 7; i++) {
          final z = (22 - (i - 3).abs() * 4) * u * beat(i);
          drop(Offset(w / 2 + (i - 3) * 17 * u, h - z * .3), z * 1.3, Color.lerp(const Color(0xFFE2571E), ink, i.isEven ? .2 : .8)!.withValues(alpha: .9));
        }
        for (var i = 0; i < 12; i++) {
          c.drawCircle(Offset(r.nextDouble() * w, h * (.35 + r.nextDouble() * .5)), 1.4 * u, p..color = ink.withValues(alpha: .6 * beat(i)));
        }
      case 'jhanda':
        for (final (i, col) in const [Color(0xFFFF9933), Colors.white, Color(0xFF2FA84F)].indexed) {
          final y = h - (27 - i * 9) * u, path = Path()..moveTo(0, y);
          for (var n = 0; n <= 12; n++) {
            final x = w * n / 12;
            path.lineTo(x, y + sin(x / w * 7 + t.value * 9) * 3 * u);
          }
          c.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 9.2 * u);
        }
        stars(10);
      case 'dil':
        for (var i = 0; i < 16; i++) {
          final o = i < 11 ? edge(i) : Offset(r.nextDouble() * w, h * (.88 + r.nextDouble() * .1)), z = (5 + r.nextDouble() * 9) * u * beat(i);
          c.drawPath(Path()..moveTo(o.dx, o.dy + z)..cubicTo(o.dx - z * 1.5, o.dy, o.dx - z * .8, o.dy - z * 1.1, o.dx, o.dy - z * .3)..cubicTo(o.dx + z * .8, o.dy - z * 1.1, o.dx + z * 1.5, o.dy, o.dx, o.dy + z)..close(), p..color = ink.withValues(alpha: .4));
        }
      case 'fatake':
        stars(30);
        const colors = [Color(0xFFFFD978), Color(0xFFFF7BAC), Color(0xFF7BE0FF), Color(0xFF9BFF9B), Color(0xFFFFA45C)];
        for (final (i, o) in [Offset(w * .15, h * .16), Offset(w * .87, h * .2), Offset(w * .12, h * .93), Offset(w * .88, h * .9), Offset(w * .37, h * .94), Offset(w * .63, h * .96)].indexed) {
          final n = ((t.value * 2.2 - i * .18).clamp(0.0, 1.0)), z = (i < 2 ? 30 : 20) * u * Curves.easeOut.transform(n);
          for (var k = 0; k < 16; k++) {
            final d = k * pi / 8 + i;
            c.drawLine(o + Offset.fromDirection(d, z * .35), o + Offset.fromDirection(d, z * (k.isEven ? 1 : .75)), Paint()..color = colors[i % 5].withValues(alpha: .8)..strokeWidth = 1.5 * u..strokeCap = StrokeCap.round);
            c.drawCircle(o + Offset.fromDirection(d, z * (k.isEven ? 1.12 : .87)), 1.3 * u, p..color = colors[(i + 1) % 5].withValues(alpha: .9 * beat(k)));
          }
        }
      case 'toran':
        for (var i = 0; i < 4; i++) {
          for (var k = 0; k <= 8; k++) {
            final x = w * (i + k / 8) / 4, y = 5 * u + sin(k / 8 * pi) * 17 * u;
            c.drawCircle(Offset(x, y), 4.6 * u, p..color = k.isEven ? const Color(0xFFFF9F1C) : const Color(0xFFFFC83D));
            c.drawCircle(Offset(x, y), 2 * u, p..color = const Color(0xFFE2711D));
          }
        }
        for (var i = 0; i <= 4; i++) {
          final x = w * i / 4, sway = sin(t.value * 9 + i) * 2 * u;
          for (var k = 0; k < 4; k++) {
            c.drawCircle(Offset(x + sway * k / 3, (9 + k * 8) * u), 4.4 * u, p..color = k.isOdd ? const Color(0xFFFF9F1C) : const Color(0xFFFFC83D));
          }
          c.save();
          c.translate(x + sway, 41 * u);
          c.drawOval(Rect.fromCenter(center: Offset(0, 6 * u), width: 8 * u, height: 17 * u), p..color = const Color(0xFF3F9142));
          c.restore();
        }
        for (var i = 0; i < 9; i++) {
          flower(Offset(w * (i + .5) / 9, h - 8 * u), 9 * u, .6);
        }
      case 'rangoli':
        final o = Offset(w / 2, h + 4 * u), turn = (1 - t.value) * .6;
        for (final (ring, n, size, color) in const [(43.0, 18, 10.5, Color(0xFFE5487A)), (32.0, 14, 9.0, Color(0xFFFFB238)), (21.5, 10, 7.5, Color(0xFF3FC1A5)), (12.0, 8, 6.0, Color(0xFFFFF1C9))]) {
          for (var k = 0; k < n; k++) {
            c.save();
            c.translate(o.dx, o.dy);
            c.rotate(k * 2 * pi / n + turn * (n.isEven && ring > 30 ? 1 : -1));
            drop(Offset(0, -ring * u + 4 * u), size * u, color.withValues(alpha: .85));
            c.drawCircle(Offset(0, -(ring + 8) * u), 1.3 * u, p..color = Colors.white.withValues(alpha: .7));
            c.restore();
          }
        }
        c.drawCircle(o, 6 * u, p..color = const Color(0xFFE5487A));
        for (var i = 0; i < 14; i++) {
          c.drawCircle(edge(i), 1.8 * u, p..color = [ink, const Color(0xFFE5487A), const Color(0xFF3FC1A5)][i % 3].withValues(alpha: .7));
        }
      case 'ladi':
        stars(14);
        const colors = [Color(0xFFFF6B6B), Color(0xFFFFD93D), Color(0xFF6BCB77), Color(0xFF4DA8FF), Color(0xFFFF8AD8)];
        for (final (row, top, deep) in const [(0, 4.0, 20.0), (1, 190.0, 12.0)]) {
          final y0 = row == 0 ? top * u : h - 34 * u, wire = Path()..moveTo(0, y0);
          for (var i = 0; i < 3; i++) {
            wire.quadraticBezierTo(w * (i + .5) / 3, y0 + deep * 2 * u, w * (i + 1) / 3, y0);
          }
          c.drawPath(wire, Paint()..color = Colors.white.withValues(alpha: .35)..style = PaintingStyle.stroke..strokeWidth = 1.2 * u);
          for (var i = 0; i < 15; i++) {
            final f = (i % 5 + .5) / 5, q = Offset(w * (i ~/ 5 + f) / 3, y0 + 4 * deep * u * f * (1 - f) + 5 * u), col = colors[(i + row) % 5];
            c.drawCircle(q, 11 * u * beat(i), Paint()..shader = RadialGradient(colors: [col.withValues(alpha: .6), col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: q, radius: 11 * u)));
            c.drawOval(Rect.fromCenter(center: q, width: 5.5 * u, height: 8 * u), p..color = col);
          }
        }
      case 'patang':
        for (var i = 0; i < 3; i++) {
          c.drawOval(Rect.fromCenter(center: Offset(w * (.2 + i * .33), h * (.93 - (i % 2) * .05)), width: 92 * u, height: 26 * u), p..color = Colors.white.withValues(alpha: .16));
        }
        for (final (i, x, y, z, col, two) in const [(0, .13, .15, 17.0, Color(0xFFFF5D5D), Color(0xFFFFD166)), (1, .87, .24, 20.0, Color(0xFFFFC233), Color(0xFFE5487A)), (2, .09, .8, 12.0, Color(0xFF58D68D), Color(0xFFFFFFFF)), (3, .92, .76, 13.0, Color(0xFFFF8AD8), Color(0xFF5B3FA0))]) {
          final o = Offset(w * x, h * y + sin(t.value * 8 + i * 2) * 5 * u), s0 = z * u;
          c.save();
          c.translate(o.dx, o.dy);
          c.rotate(.35 * (i.isEven ? 1 : -1) + sin(t.value * 7 + i) * .08);
          c.drawPath(Path()..moveTo(0, -s0)..lineTo(s0 * .8, 0)..lineTo(0, s0)..lineTo(-s0 * .8, 0)..close(), p..color = col);
          c.drawPath(Path()..moveTo(0, -s0)..lineTo(s0 * .8, 0)..lineTo(0, s0)..close(), p..color = two);
          c.drawPath(Path()..moveTo(0, s0 * .9)..lineTo(s0 * .3, s0 * 1.4)..lineTo(-s0 * .3, s0 * 1.4)..close(), p..color = col);
          c.drawPath(Path()..moveTo(0, s0 * 1.4)..quadraticBezierTo(s0, s0 * 2, 0, s0 * 3), Paint()..color = Colors.white.withValues(alpha: .6)..style = PaintingStyle.stroke..strokeWidth = u);
          c.restore();
        }
      case 'barf':
        for (var i = 0; i < 40; i++) {
          final y = (r.nextDouble() + t.value * .25) % 1;
          c.drawCircle(Offset(r.nextDouble() * w, y * h), (1 + r.nextDouble() * 1.6) * u, p..color = Colors.white.withValues(alpha: .5));
        }
        for (var i = 0; i < 6; i++) {
          final o = Offset(w * const [.12, .3, .86, .95, .05, .7][i], h * const [.12, .25, .1, .3, .36, .22][i]), z = (7 + r.nextDouble() * 5) * u;
          for (var k = 0; k < 6; k++) {
            final d = k * pi / 3 + t.value, line = Paint()..color = Colors.white.withValues(alpha: .6)..strokeWidth = 1.3 * u..strokeCap = StrokeCap.round, tip = o + Offset.fromDirection(d, z), mid = o + Offset.fromDirection(d, z * .6);
            c.drawLine(o, tip, line);
            c.drawLine(mid, mid + Offset.fromDirection(d + .8, z * .35), line);
            c.drawLine(mid, mid + Offset.fromDirection(d - .8, z * .35), line);
          }
        }
        c.drawOval(Rect.fromCenter(center: Offset(w * .2, h + 8 * u), width: w * .9, height: 52 * u), p..color = Colors.white.withValues(alpha: .75));
        c.drawOval(Rect.fromCenter(center: Offset(w * .8, h + 12 * u), width: w, height: 58 * u), p..color = Colors.white.withValues(alpha: .9));
      case 'sona':
        final line = Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 1.6 * u, box = Rect.fromLTWH(8 * u, 8 * u, w - 16 * u, h - 16 * u);
        c.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(14 * u)), line);
        c.drawRRect(RRect.fromRectAndRadius(box.deflate(5 * u), Radius.circular(10 * u)), line..strokeWidth = .7 * u);
        for (final q in [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight]) {
          final o = Offset.lerp(q, box.center, .07)!;
          for (var k = 0; k < 8; k++) {
            c.save();
            c.translate(o.dx, o.dy);
            c.rotate(k * pi / 4);
            drop(Offset(0, -7 * u), 6 * u, ink.withValues(alpha: .9));
            c.restore();
          }
          c.drawCircle(o, 2.6 * u, p..color = const Color(0xFF0F3A33));
        }
        for (var i = 0; i < 12; i++) {
          c.drawCircle(edge(i), 1.1 * u, p..color = ink.withValues(alpha: .7 * beat(i)));
        }
      default: // flowers
        for (var i = 0; i < 9; i++) {
          flower(edge(i), (6 + r.nextDouble() * 6) * u * beat(i), .32);
        }
        for (var i = 0; i < 9; i++) {
          flower(Offset(w * (i + .5) / 9, h - (i.isEven ? 8 : 15) * u), 11 * u, .55);
        }
    }
  }

  @override
  bool shouldRepaint(_FestPainter old) => old.look != look;
}

/// Every day that is still to come, nearest first.
class FestPage extends StatefulWidget {
  const FestPage({super.key});
  @override
  State<FestPage> createState() => _FestPageState();
}

class _FestPageState extends State<FestPage> {
  String group = 'all';
  @override
  Widget build(BuildContext context) {
    final a = context.app, all = a.festivals, has = {for (final (_, e) in all) e.group}, l = [for (final x in all) if (group == 'all' || x.$2.group == group) x];
    return SubPage(a.tr('Tyohaar aur khaas din', 'Festivals and special days'), [
      Text(a.tr('Kisi din ko dabao: wish bhejo, saath karne ke idea dekho, yaad on karo.', 'Tap a day to send a wish, find ideas for the two of you, or set a reminder.')),
      const SizedBox(height: 12),
      Chips<String>(options: {'all': a.tr('Sab', 'All'), for (final e in say(a, festGroups).entries) if (has.contains(e.key)) e.key: e.value}, selected: {group}, onTap: (k) => setState(() => group = k)),
      const SizedBox(height: 14),
      if (l.isEmpty) Panel(child: Text(a.tr('Yahan abhi kuch nahi hai.', 'Nothing here yet.')))
      else Rows([
        for (final (d, e) in l)
          ListTile(
            leading: Text(e.emoji, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 28)),
            title: Text(e.title.get(a.hindi)), subtitle: Text('${festDate(a, d)}${e.moon ? a.tr(' (chaand par)', ' (depends on the moon)') : ''}\n${daysTo(a, d)}'), isThreeLine: true,
            trailing: IconButton(tooltip: a.follows(e) ? a.tr('Yaad on hai', 'Reminder is on') : a.tr('Yaad band hai', 'Reminder is off'), icon: Icon(a.follows(e) ? Icons.notifications_active : Icons.notifications_none, color: a.follows(e) ? context.pal.neel : context.pal.mut), onPressed: () => a.follow(e, !a.follows(e))),
            onTap: () => context.go(FestDay(e.id)),
          ),
      ]),
      Text(a.tr('Panchang ke hisaab se kuch tyohaar alag jagah ek din aage peeche hote hain. Eid ki date chaand dikhne par tay hoti hai.', 'Some festivals fall a day apart from place to place, by the local almanac. Eid is fixed when the moon is seen.'), style: context.text.bodySmall),
    ]);
  }
}

class FestDay extends StatefulWidget {
  final String id;
  const FestDay(this.id, {super.key});
  @override
  State<FestDay> createState() => _FestDayState();
}

class _FestDayState extends State<FestDay> {
  late final c = Draft(context.appNow, 'fest-${widget.id}');
  int line = 0;
  String? design;
  @override
  void initState() {
    super.initState();
    c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, e = a.festival(widget.id), day = e == null ? null : a.eventDay(e);
    if (e == null) return SubPage('', [Text(a.tr('Ye din ab list me nahi hai.', 'This day is no longer in the list.'))]);
    final own = c.text.trim(), text = own.isNotEmpty ? own : e.wishes.isEmpty ? e.title.get(a.hindi) : e.wishes[line % e.wishes.length].get(a.hindi);
    return SubPage(e.title.get(a.hindi), [
      if (day != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${daysTo(a, day)}, ${festDate(a, day)}', style: context.text.titleMedium)),
      FestArt(e, text: text, design: design, key: ValueKey(design)),
      Heading(a.tr('Card ka design', 'Card design')),
      SizedBox(height: 104, child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final k in {if (festDesigns.containsKey(e.look)) e.look, ...festDesigns.keys})
          Padding(padding: const EdgeInsets.only(right: 10), child: Semantics(button: true, selected: (design ?? e.look) == k, label: a.tr(festDesigns[k]!.$1, festDesigns[k]!.$2), excludeSemantics: true, child: GestureDetector(
            key: ValueKey('design-$k'), onTap: () => setState(() => design = k),
            child: Container(
              width: 76, clipBehavior: Clip.antiAlias, foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: (design ?? e.look) == k ? context.pal.haldi : Colors.transparent, width: 4)),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_looks[k]!.$1, _looks[k]!.$2])),
              child: CustomPaint(painter: _FestPainter(const AlwaysStoppedAnimation(1), k, _looks[k]!.$3), child: Center(child: Text(e.emoji, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 22)))),
            ),
          ))),
      ])),
      Heading(a.tr('Line chuno', 'Pick a line')),
      if (e.wishes.isNotEmpty) Rows([
        for (final (i, x) in e.wishes.indexed)
          ListTile(
            dense: true, selected: own.isEmpty && i == line % e.wishes.length, leading: Icon(own.isEmpty && i == line % e.wishes.length ? Icons.check_circle : Icons.circle_outlined, size: 20),
            title: Text(x.get(a.hindi), style: context.text.bodyLarge), onTap: () {
              c.clear();
              setState(() => line = i);
            },
          ),
      ]),
      TextField(controller: c, maxLength: 160, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: a.tr('Ya apne shabdon me', 'Or in your own words'))),
      Doing(a.paired ? a.tr('${a.partner} ko wish bhejo', 'Send the wish to ${a.partner}') : a.tr('Wish bhejo', 'Send the wish'), () async {
        if (!a.paired) return context.sheet(SendSheet(text: text)).ignore();
        final v = design;
        c.clear();
        await sendNow(context, 'fest', text, {'e': e.id, 'v': ?v});
      }),
      const SizedBox(height: 10),
      Heading(a.tr('Saath me kya karein', 'Do it together')),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final x in [e.body, ...e.tips]) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.favorite, size: 18, color: context.pal.haldi), const SizedBox(width: 10), Expanded(child: Text(x.get(a.hindi)))])),
        Wrap(spacing: 8, children: [
          TextButton.icon(onPressed: () => context.go(const WishPage('cook')), icon: const Icon(Icons.restaurant_outlined), label: Text(a.tr('Khana chuno', 'Pick a dish'))),
          TextButton.icon(onPressed: () => context.go(const WishPage('bring')), icon: const Icon(Icons.shopping_bag_outlined), label: Text(a.tr('Kuch mangao', 'Ask to bring'))),
        ]),
      ])),
      Rows([SwitchListTile(title: Text(a.tr('Yaad dilao', 'Remind me')), subtitle: Text(a.tr('3 din pehle, aur us din subah', '3 days before, and on the morning itself')), value: a.follows(e), onChanged: (v) => a.follow(e, v))]),
      if (e.moon) Text(a.tr('Asli date chaand dikhne par tay hoti hai, ek din aage peeche ho sakti hai.', 'The real date is fixed when the moon is seen. It can be a day earlier or later.'), style: context.text.bodySmall),
    ]);
  }
}

/// A wish that came, on the whole screen.
class FestCardPage extends StatelessWidget {
  final J x;
  const FestCardPage(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, e = a.festival(x['e'] as String?);
    return SubPage('', [
      FestArt(e, text: x['x'], design: x['v'], from: x['out'] == true ? a.name : a.partner),
      const SizedBox(height: 18),
      if (e != null) Doing(x['out'] == true ? a.tr('Is din ke idea dekho', 'See ideas for this day') : a.tr('Wapas wish karo', 'Wish them back'), () async => context.go(FestDay(e.id)).ignore()),
    ]);
  }
}

/// On "Today", from three days before.
class FestCard extends StatelessWidget {
  const FestCard({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, next = a.festivals.where((x) => x.$1 - a.today <= 3 && a.follows(x.$2)).firstOrNull;
    if (next == null) return const SizedBox.shrink();
    final (day, e) = next;
    final look = _looks[e.look] ?? _looks['rang']!, sent = a.allLove.any((x) => x['k'] == 'fest' && x['out'] == true && x['e'] == e.id && a.today - (x['d'] as int) < 30);
    return Semantics(button: true, child: GestureDetector(onTap: () => context.go(FestDay(e.id)), child: Panel(
      color: look.$1, light: LinearGradient(colors: [look.$1, look.$2]),
      child: Row(children: [
        Text(e.emoji, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 38)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${daysTo(a, day)}: ${e.title.get(a.hindi)}', style: context.text.titleMedium!.copyWith(color: look.$3)),
          Text(sent ? a.tr('Wish bhej di. Aur idea dekho.', 'Wish sent. See more ideas.') : day == a.today ? a.tr('${a.partner} ko wish bhejo', 'Send ${a.partner} a wish') : e.body.get(a.hindi), style: const TextStyle(color: Colors.white)),
        ])),
        const Icon(Icons.chevron_right, color: Colors.white),
      ]),
    )));
  }
}

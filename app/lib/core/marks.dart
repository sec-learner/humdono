import 'dart:math';
import 'dart:ui';
import 'photo.dart';

enum Pen { pencil, marker, ring, arrow }

/// One line drawn on a photo. Places are parts of the photo's width and
/// height, so the same line fits the preview and the full photo.
class Stroke {
  final Pen pen;
  final Color color;
  final double wide; // a part of the shorter side
  final List<Offset> at;
  Stroke(this.pen, this.color, this.wide, Offset start) : at = [start];

  void paint(Canvas c, Size s) {
    final p = [for (final o in at) Offset(o.dx * s.width, o.dy * s.height)], w = wide * s.shortestSide * (pen == Pen.marker ? 3.2 : 1);
    final line = Paint()..color = pen == Pen.marker ? color.withValues(alpha: .42) : color..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final a = p.first, b = p.last, moved = (b - a).distance;
    switch (pen) {
      case Pen.pencil || Pen.marker:
        if (p.length == 1) return c.drawCircle(a, w / 2, Paint()..color = line.color);
        final path = Path()..moveTo(a.dx, a.dy);
        for (var i = 1; i < p.length - 1; i++) {
          final m = (p[i] + p[i + 1]) / 2;
          path.quadraticBezierTo(p[i].dx, p[i].dy, m.dx, m.dy);
        }
        c.drawPath(path..lineTo(b.dx, b.dy), line);
      case Pen.ring:
        if (moved > w) c.drawOval(Rect.fromPoints(a, b), line);
      case Pen.arrow:
        if (moved <= w) return;
        final turn = (b - a).direction, head = min(moved * .5, w * 4.5);
        c.drawLine(a, b, line);
        c.drawPath(Path()..moveTo(b.dx - cos(turn - .5) * head, b.dy - sin(turn - .5) * head)..lineTo(b.dx, b.dy)..lineTo(b.dx - cos(turn + .5) * head, b.dy - sin(turn + .5) * head), line);
    }
  }
}

/// All marks as a clear sheet that is laid over the photo.
Future<Raster?> inkOf(List<Stroke> marks, int w, int h) async {
  if (marks.isEmpty) return null;
  final r = PictureRecorder(), c = Canvas(r), s = Size(w.toDouble(), h.toDouble());
  c.clipRect(Offset.zero & s);
  for (final m in marks) {
    m.paint(c, s);
  }
  final p = r.endRecording(), i = await p.toImage(w, h), d = await i.toByteData(format: ImageByteFormat.rawStraightRgba);
  p.dispose();
  i.dispose();
  return Raster(d!.buffer.asUint8List(), w, h);
}

import 'dart:math';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../core/photo.dart';
import 'kit.dart';
import 'labels.dart';

/// What the chat is written on. Kept on this phone; each has their own.
const Lab walls = {'auto': ('Din ke saath', 'With the day'), 'rose': ('Gulaab', 'Rose'), 'marigold': ('Genda', 'Marigold'), 'sea': ('Samandar', 'Sea'), 'night': ('Taare', 'Stars'), 'plain': ('Saada', 'Plain'), 'own': ('Apni photo', 'Your photo')};

class ChatWall extends StatelessWidget {
  final String kind;
  final Uint8List? own;
  final Widget? child;
  const ChatWall(this.kind, {super.key, this.own, this.child});
  @override
  Widget build(BuildContext context) {
    final p = context.pal, dark = Theme.of(context).brightness == Brightness.dark, hour = DateTime.now().hour;
    if (kind == 'own' && own != null) {
      return Stack(fit: StackFit.expand, children: [
        Image.memory(own!, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true),
        ColoredBox(color: p.bg.withValues(alpha: dark ? .45 : .22)),
        ?child,
      ]);
    }
    final k = kind != 'auto' && kind != 'own' ? kind : hour < 5 || hour >= 20 ? 'night' : hour < 11 ? 'marigold' : hour < 16 ? 'sea' : 'rose';
    return CustomPaint(painter: _WallPainter(k, p, dark), child: child);
  }
}

class _WallPainter extends CustomPainter {
  final String k;
  final Pal p;
  final bool dark;
  _WallPainter(this.k, this.p, this.dark);
  @override
  void paint(Canvas canvas, Size s) {
    canvas.clipRect(Offset.zero & s);
    final (a, b, c) = switch (k) { 'rose' => (p.her, p.haldi, 0), 'marigold' => (p.haldi, p.her, 1), 'sea' => (p.him, p.neel, 2), 'night' => (p.neel, p.him, 3), _ => (p.bg, p.bg, -1) };
    final m = dark ? .20 : .17;
    canvas.drawRect(Offset.zero & s, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(p.bg, a, m)!, p.bg, Color.lerp(p.bg, b, m)!]).createShader(Offset.zero & s));
    if (c < 0) return;
    // Two soft lights, then small drawings on a loose grid, all very faint.
    for (final (o, col, r) in [(Offset(s.width * .9, s.height * .12), a, .75), (Offset(s.width * .05, s.height * .8), b, .7)]) {
      final box = Rect.fromCircle(center: o, radius: s.width * r);
      canvas.drawRect(box, Paint()..shader = RadialGradient(colors: [col.withValues(alpha: .15), col.withValues(alpha: 0)]).createShader(box));
    }
    final rnd = Random(4), line = Paint()..color = Color.lerp(a, p.ink, .3)!.withValues(alpha: dark ? .15 : .12)..style = PaintingStyle.stroke..strokeWidth = 1.4..strokeCap = StrokeCap.round, fill = Paint()..color = a.withValues(alpha: dark ? .16 : .11);
    const step = 74.0;
    for (var y = 0; y * step < s.height + step; y++) {
      for (var x = 0; x * step < s.width + step; x++) {
        final at = Offset(x * step + (y.isOdd ? step / 2 : 0) + rnd.nextDouble() * 16 - 8, y * step + rnd.nextDouble() * 16 - 8), z = 9 + rnd.nextDouble() * 7;
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(rnd.nextDouble() * 1.4 - .7);
        _draw(canvas, c, (x + y) % 3, z, line, fill);
        canvas.restore();
      }
    }
  }

  void _draw(Canvas canvas, int c, int which, double z, Paint line, Paint fill) {
    void heart() => canvas.drawPath(Path()..moveTo(0, z * .8)..cubicTo(-z * 1.5, -z * .2, -z * .7, -z * 1.2, 0, -z * .4)..cubicTo(z * .7, -z * 1.2, z * 1.5, -z * .2, 0, z * .8), line);
    void flower(int n) {
      for (var i = 0; i < n; i++) {
        canvas
          ..save()
          ..rotate(i * 2 * pi / n)
          ..drawOval(Rect.fromCenter(center: Offset(0, -z * .62), width: z * .55, height: z * .8), i.isEven || c == 1 ? fill : line)
          ..restore();
      }
      canvas.drawCircle(Offset.zero, z * .22, line);
    }

    void star() {
      final q = Path();
      for (var i = 0; i < 8; i++) {
        final r = i.isEven ? z * .8 : z * .22, t = i * pi / 4;
        i == 0 ? q.moveTo(0, -r) : q.lineTo(sin(t) * r, -cos(t) * r);
      }
      canvas.drawPath(q..close(), fill);
    }

    switch ((c, which)) {
      case (0, 0) || (1, 2) || (3, 2): heart();
      case (0, _): flower(5);
      case (1, _): flower(which == 0 ? 10 : 7);
      case (2, 0): canvas..drawArc(Rect.fromCircle(center: Offset(-z * .5, 0), radius: z * .5), pi, pi, false, line)..drawArc(Rect.fromCircle(center: Offset(z * .5, 0), radius: z * .5), 0, pi, false, line);
      case (2, 1): canvas.drawCircle(Offset.zero, z * .4, line);
      case (2, _): canvas..drawCircle(Offset.zero, z * .16, fill)..drawCircle(Offset(z * .7, -z * .3), z * .1, fill);
      case (_, 0): star();
      default: canvas.drawCircle(Offset.zero, z * .14, fill);
    }
  }

  @override
  bool shouldRepaint(_WallPainter o) => o.k != k || o.p != p || o.dark != dark;
}

class WallSheet extends StatelessWidget {
  const WallSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, now = a.setting('wall', 'auto');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Chat ka rang', 'Chat background'), style: context.text.titleLarge),
      Text(a.tr('Sirf aapke phone par badalta hai.', 'It changes only on your phone.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final e in say(a, walls).entries)
          Semantics(button: true, selected: now == e.key, child: GestureDetector(
            onTap: () async {
              if (e.key == 'own') {
                final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                if (f == null) return;
                final m = await makePhoto(await readPhoto(await f.readAsBytes(), 1300));
                await a.setOwnPic('wall', m.data);
              }
              await a.put({'settings': {...a.map('settings'), 'wall': e.key, 'wallN': a.setting('wallN', 0) + 1}});
            },
            child: SizedBox(width: 92, child: Column(children: [
              Container(width: 92, height: 116, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)), foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(width: now == e.key ? 3 : 1, color: now == e.key ? context.pal.haldi : context.pal.line)), child: ChatWall(e.key, child: e.key == 'own' ? const Center(child: Icon(Icons.add_photo_alternate_outlined)) : null)),
              Text(e.value, textAlign: TextAlign.center, style: context.text.bodySmall),
            ])),
          )),
      ]),
    ]);
  }
}

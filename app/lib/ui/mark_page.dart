import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import '../core/marks.dart';
import '../core/movie.dart';
import '../core/photo.dart' show Made;
import 'kit.dart';

const _inks = [(Color(0xFFFF3B30), 'Laal', 'Red'), (Color(0xFFFFD60A), 'Peela', 'Yellow'), (Color(0xFF34C759), 'Hara', 'Green'), (Color(0xFF2F80FF), 'Neela', 'Blue'), (Color(0xFFFF4FA3), 'Gulabi', 'Pink'), (Color(0xFFFF9500), 'Narangi', 'Orange'), (Color(0xFFFFFFFF), 'Safed', 'White'), (Color(0xFF111111), 'Kaala', 'Black')];

/// Draws on a photo with a finger. The list given is changed in place, so
/// whoever opened this page finds the marks there, however it was left.
class MarkPage extends StatefulWidget {
  final Made photo;
  final List<Stroke> marks;
  const MarkPage(this.photo, this.marks, {super.key});
  @override
  State<MarkPage> createState() => _MarkPageState();
}

class _MarkPageState extends State<MarkPage> {
  final undone = <Stroke>[];
  final tick = ValueNotifier(0);
  Pen pen = Pen.pencil;
  Color ink = _inks.first.$1;
  double wide = .014;
  int? finger; // only the first one draws
  List<Stroke> get marks => widget.marks;
  @override
  void dispose() {
    tick.dispose();
    super.dispose();
  }

  Offset _part(Offset o, Size s) => Offset((o.dx / s.width).clamp(0, 1), (o.dy / s.height).clamp(0, 1));

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, m = widget.photo;
    return Scaffold(
      appBar: AppBar(title: Text(a.tr('Photo par likho', 'Draw on the photo')), actions: [
        IconButton(tooltip: a.tr('Aakhri wala hatao', 'Undo'), icon: const Icon(Icons.undo), onPressed: marks.isEmpty ? null : () => setState(() => undone.add(marks.removeLast()))),
        IconButton(tooltip: a.tr('Wapas lao', 'Redo'), icon: const Icon(Icons.redo), onPressed: undone.isEmpty ? null : () => setState(() => marks.add(undone.removeLast()))),
        IconButton(tooltip: a.tr('Sab hatao', 'Clear all'), icon: const Icon(Icons.delete_outline), onPressed: marks.isEmpty ? null : () => setState(() {
          // Comes back one by one with "redo".
          undone.addAll(marks.reversed);
          marks.clear();
        })),
      ]),
      body: SafeArea(child: Column(children: [
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8), child: Center(child: AspectRatio(aspectRatio: m.w / m.h, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: LayoutBuilder(builder: (context, box) {
          final s = box.biggest;
          return RawGestureDetector(
            // Nothing else may take the finger away in the middle of a line.
            gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
            child: Listener(
              key: const ValueKey('paper'), behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (finger != null) return;
                finger = e.pointer;
                setState(() {
                  undone.clear();
                  marks.add(Stroke(pen, ink, wide, _part(e.localPosition, s)));
                });
              },
              onPointerMove: (e) {
                if (e.pointer != finger || marks.isEmpty) return;
                marks.last.at.add(_part(e.localPosition, s));
                tick.value++;
              },
              onPointerUp: (e) => e.pointer == finger ? _up() : null, onPointerCancel: (e) => e.pointer == finger ? _up() : null,
              child: Stack(fit: StackFit.expand, children: [
                Image(image: picOf(m.data), fit: BoxFit.fill, gaplessPlayback: true, semanticLabel: a.tr('Aapki photo', 'Your photo')),
                RepaintBoundary(child: CustomPaint(painter: _Ink(marks, tick, marks.length))),
              ]),
            ),
          );
        })))))),
        SizedBox(height: 50, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          for (final (c, hg, en) in _inks)
            Semantics(button: true, selected: ink == c, label: a.tr(hg, en), child: GestureDetector(
              key: ValueKey('ink-$en'), behavior: HitTestBehavior.opaque, onTap: () => setState(() => ink = c),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Center(child: Container(width: 36, height: 36, decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: ink == c ? p.haldi : p.line, width: ink == c ? 5 : 1.5))))),
            )),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.center, children: [
          for (final (k, icon, hg, en) in const [(Pen.pencil, Icons.edit, 'Pencil', 'Pencil'), (Pen.marker, Icons.border_color, 'Highlighter', 'Highlighter'), (Pen.ring, Icons.circle_outlined, 'Gola', 'Circle'), (Pen.arrow, Icons.arrow_outward, 'Teer', 'Arrow')])
            ChoiceChip(showCheckmark: false, avatar: Icon(icon, size: 18), label: Text(a.tr(hg, en)), selected: pen == k, onSelected: (_) => setState(() => pen = k)),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 12, 10), child: Row(children: [
          const Icon(Icons.line_weight, size: 20),
          Expanded(child: Slider(value: wide, min: .006, max: .04, semanticFormatterCallback: (v) => a.tr('Motaai ${(v * 1000).round()}', 'Thickness ${(v * 1000).round()}'), onChanged: (v) => setState(() => wide = v))),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(a.tr('Ho gaya', 'Done'))),
        ])),
      ])),
    );
  }

  void _up() {
    finger = null;
    // A tap with the circle or the arrow draws nothing, so it is not kept.
    final m = marks.lastOrNull;
    if (m != null && (m.pen == Pen.ring || m.pen == Pen.arrow) && (m.at.last - m.at.first).distance < .02) setState(marks.removeLast);
  }
}

class _Ink extends CustomPainter {
  final List<Stroke> marks;
  final int n;
  _Ink(this.marks, Listenable tick, this.n) : super(repaint: tick);
  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    for (final m in marks) {
      m.paint(c, s);
    }
  }

  @override
  bool shouldRepaint(_Ink old) => true;
}

import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';

const Lab gifts = {'heart': ('Dil', 'Heart'), 'box': ('Tohfa', 'Gift'), 'moon': ('Chaand sitara', 'Moon and star')};
const _tints = {'heart': [.82, .025, .12], 'box': [.42, .03, .2], 'moon': [.9, .16, .28]};

/// The 3D scene of shaders/gift.frag. It is drawn small and enlarged, and gets
/// smaller still on a phone that cannot keep up.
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
  static ui.FragmentProgram? _program;
  static final _stills = <String, ui.Image>{}; // one picture of each, however often it is in the chat
  static bool _broken = false, _used = false;
  ui.FragmentShader? shader;
  late final Ticker ticker = createTicker((d) {
    time.value = before + d.inMicroseconds / 1e6;
    // Left lying open, it goes to rest and spares the battery.
    if (d.inSeconds > 90) _rest();
  });
  double before = 0;
  void _rest() {
    before = time.value;
    ticker.stop();
  }

  void _touch(DragUpdateDetails d) {
    setState(() => turn = Offset(turn.dx - d.delta.dx * .012, (turn.dy - d.delta.dy * .008).clamp(-.7, .7)));
    if (!ticker.isActive && !tired && !GiftScene.frozen && !MediaQuery.disableAnimationsOf(context)) ticker.start();
  }

  bool tired = false;
  final time = ValueNotifier(0.0);
  Offset turn = Offset.zero;
  double dots = 250; // across
  void _slow(List<FrameTiming> l) {
    // Too many late frames in a row: fewer dots, and in the end no motion.
    final ms = l.fold(0, (int n, f) => n + f.rasterDuration.inMilliseconds) / l.length;
    if (ms > 26 && dots > 110) {
      setState(() => dots *= .75);
    } else if (ms > 60 && ticker.isActive) {
      tired = true;
      _rest();
    }
  }

  @override
  void initState() {
    super.initState();
    if (!widget.still) SchedulerBinding.instance.addTimingsCallback(_slow);
    _load().ignore();
  }

  /// Some phones have a graphics driver that brings the whole app down. The
  /// first scene of a run is noted, and the note goes when the app is left in
  /// the normal way. A note still there at the next start means that it was
  /// not: then a flat heart for a month.
  static Future<bool> _safe(AppState a) async {
    if (_used) return true;
    final g = a.map('gl');
    if (g['d'] is int && a.today - (g['d'] as int) < 30) return false;
    _used = true;
    await a.put({'gl': {'d': a.today}});
    late final AppLifecycleListener l;
    l = AppLifecycleListener(onHide: () {
      a.put({'gl': null}).ignore();
      l.dispose();
    });
    return true;
  }

  Future<void> _load() async {
    if (_broken) return;
    try {
      if (!await _safe(context.appNow)) {
        _broken = true;
        return;
      }
      _program ??= await ui.FragmentProgram.fromAsset('shaders/gift.frag');
    } catch (e) {
      debugPrint('no 3D here: $e');
      _broken = true;
    }
    if (!mounted) return;
    setState(() => shader = _program?.fragmentShader());
    if (shader != null && !widget.still && !GiftScene.frozen && !MediaQuery.disableAnimationsOf(context)) ticker.start();
  }

  @override
  void dispose() {
    if (!widget.still) SchedulerBinding.instance.removeTimingsCallback(_slow);
    ticker.dispose();
    time.dispose();
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (shader == null) return const ColoredBox(color: Color(0xFF2A1230), child: Center(child: Icon(Icons.favorite, color: Color(0xFFE0507A), size: 90)));
    if (widget.still) return RawImage(image: _stills[widget.kind] ??= _draw(shader!, widget.kind, 420, 460, 0, Offset.zero), fit: BoxFit.cover, width: double.infinity, height: double.infinity);
    return GestureDetector(onPanUpdate: _touch, child: RepaintBoundary(child: CustomPaint(painter: _GiftPainter(shader!, time, widget.kind, turn, dots), size: Size.infinite)));
  }
}

/// Drawn small and stretched: a quarter of the dots, and nobody sees it.
ui.Image _draw(ui.FragmentShader shader, String kind, int w, int h, double time, Offset turn) {
  final i = gifts.keys.toList().indexOf(kind);
  for (final (n, v) in [w.toDouble(), h.toDouble(), time + 1.1, (i < 0 ? 0 : i).toDouble(), turn.dx, turn.dy, ..._tints[kind] ?? _tints['heart']!].indexed) {
    shader.setFloat(n, v);
  }
  final r = ui.PictureRecorder();
  Canvas(r).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..shader = shader);
  final p = r.endRecording(), img = p.toImageSync(w, h);
  p.dispose();
  return img;
}

class _GiftPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final ValueListenable<double> time;
  final String kind;
  final Offset turn;
  final double dots;
  _GiftPainter(this.shader, this.time, this.kind, this.turn, this.dots) : super(repaint: time);
  @override
  void paint(Canvas canvas, Size s) {
    if (s.isEmpty) return;
    final k = dots / s.shortestSide, w = (s.width * k).ceil(), h = (s.height * k).ceil(), img = _draw(shader, kind, w, h, time.value, turn);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Offset.zero & s, Paint()..filterQuality = FilterQuality.low);
    img.dispose();
  }

  @override
  bool shouldRepaint(_GiftPainter o) => o.kind != kind || o.turn != turn || o.dots != dots || o.shader != shader;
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
    return SubPage(a.tr('3D surprise', '3D surprise'), [
      ClipRRect(borderRadius: BorderRadius.circular(22), child: AspectRatio(aspectRatio: .95, child: GiftScene(kind, key: ValueKey(kind)))),
      const SizedBox(height: 8),
      Text(a.tr('Ungli se ghuma kar dekho', 'Drag to turn it around'), textAlign: TextAlign.center, style: context.text.bodySmall),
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

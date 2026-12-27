import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/files.dart';
import 'kit.dart';

/// Every emoji this phone can draw, with English and Hindi words to find it.
class Emoji {
  final String char, name, words;
  final List<String> skins;
  Emoji(this.char, this.name, this.words, this.skins);
  static List<List<Emoji>>? _all;
  static Future<List<List<Emoji>>> all() async {
    if (_all != null) return _all!;
    final List<dynamic> raw = jsonDecode(await rootBundle.loadString('assets/emoji.json'));
    // Only new ones can be missing; the rest came with Android 7 and before.
    final gone = await Files.missing([for (final g in raw) for (final e in g) if ((e[3] as num) > 4) e[0] as String]);
    return _all = [
      for (final g in raw) [for (final e in g) if (!gone.contains(e[0])) Emoji(e[0], e[1], '${e[1]} ${e[2]}'.toLowerCase(), e.length > 4 ? (e[4] as String).split(' ') : const [])],
    ];
  }
}

// ignore: valid_regexps, the check does not know the unicode flag
final _only = RegExp(r'^[\p{Extended_Pictographic}\p{Regional_Indicator}\u{1F3FB}-\u{1F3FF}\u{E0020}-\u{E007F}\u200d\ufe0f\s]+$', unicode: true);
/// One to six emoji and nothing else.
List<String>? emojiOnly(String s) {
  if (s.isEmpty || s.length > 80 || !_only.hasMatch(s)) return null;
  final l = [for (final c in s.characters) if (c.trim().isNotEmpty) c];
  return l.isEmpty || l.length > 6 ? null : l;
}

// ---------- how each one behaves ----------
enum Act { beat, laugh, kiss, cry, fire, party, sleep, angry, wave, clap, spin, jump, fly, drive, shine, eat, think, shock, pop }

const _acts = {
  Act.beat: '❤🧡💛💚💙💜🖤🤍🤎💓💗💖💕💞💘💝❣🫀💌🩷🩵🩶♥💑🫶💟',
  Act.laugh: '😂🤣😄😆😁😀😃😹😝😜🤪😛😸😺🙃😅🤭',
  Act.kiss: '😘😗😙😚💋😍🥰😻🤩💏🤗🫂😊☺',
  Act.cry: '😢😭🥺😿😥😓😪☔🌧⛈💧💦😔😞🥹☹🙁',
  Act.fire: '🔥🌶💥🌋☄🥵🧨',
  Act.party: '🎉🎊🥳🎆🎇🎂🍾🪅🏆🎈🎁🥂🍻🪔🏅🥇',
  Act.sleep: '😴🥱💤🌙🌛🌜🛌🛏🌚🌝',
  Act.angry: '😡😠🤬👿💢😤😾👊',
  Act.wave: '👋🤚✋🖐🙋☝👆👉👈🤙🫰✌🤞🤟',
  Act.clap: '👏🙌🙏🤝👍👌💪👎🤲',
  Act.spin: '😵🌀🎡⚽🏀🌎🌍🌏💿🍩🏐🎾🥎🏏🌻🌼🌸💮☸🎱🪀⚙',
  Act.jump: '🐵🐒🐶🐕🐩🐱🐈🦁🐯🐴🦄🐮🐷🐭🐹🐰🐇🐻🐼🐨🐸🐔🐣🐤🐥🐧🐢🐘🦊🐿🤸🕺💃⛹🏃🤾🦘🐐🐑🐪',
  Act.fly: '🦋🐦🕊✈🚀🛸🐝🦅🚁🪁🦜🦉🐞🦇🪽👻🧚🎐🍃🍂🍁💸',
  Act.drive: '🚗🚕🚌🏍🚲🚂🛵🛺🚙🚓🚑🚒🚚🚛🚜🏎🛴🚆🚄🚅🚢⛵🚤🐎🏇🐌',
  Act.shine: '⭐🌟✨💎☀🌞💍👑💡🌅🌄🌈😇🔆🌠⚡💫',
  Act.think: '🤔🙄😏🧐🤨😒😑😐🤷🤦😬🫤🙈🙉🙊',
  Act.shock: '😱😨😮😲🤯😳😰😧😦🥶💀☠',
};
final Map<int, Act> _byRune = {for (final e in _acts.entries) for (final c in e.value.characters) c.runes.first: e.key};
Act actOf(String e) {
  final r = e.runes.first, a = _byRune[r];
  if (a != null) return a;
  if (r >= 0x1F32D && r <= 0x1F37F || r >= 0x1F950 && r <= 0x1F96F || r >= 0x1F9C0 && r <= 0x1F9CB || r == 0x2615) return Act.eat;
  if (r >= 0x1F980 && r <= 0x1F9AE || r >= 0x1F400 && r <= 0x1F43E) return Act.jump;
  return Act.pop;
}

/// Position, turn and size at moment [t] of one beat, 0 to 1. Starts and ends
/// at rest. Lengths are in parts of the emoji's own size.
({double x, double y, double turn, double sx, double sy}) poseOf(Act a, double t) {
  final s = sin(t * 2 * pi), up = sin(t * pi), ease = 1 - t;
  double thump(double at) => exp(-pow((t - at) / .08, 2).toDouble());
  ({double x, double y, double turn, double sx, double sy}) p({double x = 0, double y = 0, double turn = 0, double sx = 1, double? sy}) => (x: x, y: y, turn: turn, sx: sx, sy: sy ?? sx);
  return switch (a) {
    Act.beat => p(sx: 1 + .22 * thump(.22) + .15 * thump(.48)),
    Act.laugh => p(turn: .2 * sin(t * 8 * pi) * up, y: -.07 * sin(t * 8 * pi).abs(), sx: 1 + .05 * up),
    Act.kiss => p(sx: 1 + .24 * thump(.45), turn: -.12 * up, x: .05 * up),
    Act.cry => p(x: .025 * sin(t * 20 * pi) * up, y: .05 * up, sx: 1 + .04 * up, sy: 1 - .06 * up),
    Act.fire => p(sx: 1 + .05 * sin(t * 10 * pi) * up, sy: 1 + .16 * sin(t * 6 * pi + 1).abs() * up, turn: .05 * sin(t * 12 * pi) * up),
    Act.party => p(y: -.2 * sin(t * 2 * pi).abs() * ease, turn: .22 * sin(t * 6 * pi) * ease, sx: 1 + .12 * up),
    Act.sleep => p(turn: .1 * s, y: .05 * s, sx: 1 + .04 * s),
    Act.angry => p(x: .06 * sin(t * 24 * pi) * up, sx: 1 + .14 * up),
    Act.wave => p(turn: .38 * sin(t * 6 * pi) * up),
    Act.clap => p(sx: 1 - .16 * sin(t * 6 * pi).abs() * up, sy: 1 + .07 * sin(t * 6 * pi).abs() * up),
    Act.spin => p(turn: 2 * pi * Curves.easeInOut.transform(t)),
    Act.jump => p(y: -.34 * sin(t * 2 * pi).abs(), sx: 1 + .08 * cos(t * 4 * pi) - .08, sy: 1 - .08 * cos(t * 4 * pi) + .08),
    Act.fly => p(x: .2 * s, y: -.16 * sin(t * 4 * pi).abs() * up - .1 * up, turn: .16 * s),
    Act.drive => p(x: -.35 * s, y: -.02 * sin(t * 24 * pi).abs()),
    Act.shine => p(sx: 1 + .13 * up, turn: .16 * s),
    Act.eat => p(sx: 1 - .13 * (thump(.2) + thump(.5) + thump(.8)), y: .05 * up),
    Act.think => p(turn: .17 * s, y: -.03 * up),
    Act.shock => p(sx: 1 + .22 * thump(.2), y: -.14 * thump(.2), x: .03 * sin(t * 26 * pi) * ease),
    Act.pop => p(sx: 1 + .17 * thump(.3) - .07 * thump(.55), y: -.08 * thump(.3)),
  };
}

/// Moves a few times in its own way, then rests. A tap plays it again.
class BigEmoji extends StatefulWidget {
  final String emoji;
  final double size;
  final int again; // a new number plays it once more
  const BigEmoji(this.emoji, {super.key, this.size = 64, this.again = 0});
  @override
  State<BigEmoji> createState() => _BigEmojiState();
}

class _BigEmojiState extends State<BigEmoji> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) _play(3);
    started = true;
  }

  @override
  void didUpdateWidget(BigEmoji old) {
    super.didUpdateWidget(old);
    if (old.again != widget.again || old.emoji != widget.emoji) _play(2);
  }

  Future<void> _play(int n) async {
    if (MediaQuery.disableAnimationsOf(context)) return;
    try {
      for (var i = 0; i < n && mounted; i++) {
        await c.forward(from: 0).orCancel;
      }
    } on TickerCanceled catch (_) {}
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = actOf(widget.emoji), s = widget.size;
    return RepaintBoundary(child: AnimatedBuilder(
      animation: c, child: Text(widget.emoji, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: s, height: 1.25)),
      builder: (_, child) {
        final p = poseOf(a, c.value % 1);
        return Transform(alignment: Alignment.center, transform: Matrix4.translationValues(p.x * s, p.y * s, 0)..rotateZ(p.turn)..scaleByDouble(p.sx, p.sy, 1, 1), child: child);
      },
    ));
  }
}

/// A short moment over the whole screen, different for each kind: hearts
/// rise, tears fall, a party bursts, a car drives past.
void burst(BuildContext context, String emoji) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final o = Overlay.maybeOf(context, rootOverlay: true);
  if (o == null) return;
  late final OverlayEntry e;
  e = OverlayEntry(builder: (_) => Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: _Burst(emoji, onEnd: () => e.remove())))));
  o.insert(e);
}

class _Burst extends StatefulWidget {
  final String emoji;
  final VoidCallback onEnd;
  const _Burst(this.emoji, {required this.onEnd});
  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onEnd();
    })
    ..forward();
  late final painter = _BurstPainter(c, widget.emoji);
  @override
  void dispose() {
    c.dispose();
    painter.free();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: painter, size: Size.infinite));
}

class _BurstPainter extends CustomPainter {
  final Animation<double> t;
  final Act act;
  late final List<TextPainter> glyphs;
  _BurstPainter(this.t, String emoji) : act = actOf(emoji), super(repaint: t) {
    glyphs = [
      for (final g in switch (act) {
        Act.kiss => ['❤️', '💕', emoji],
        Act.cry => ['💧'],
        Act.sleep => ['💤', '⭐'],
        Act.party => ['🎉', '🎊', '⭐', emoji],
        Act.angry => ['💢', emoji],
        Act.shine => ['✨', emoji],
        _ => [emoji],
      }) TextPainter(text: TextSpan(text: g, style: const TextStyle(fontSize: 34)), textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling)..layout(),
    ];
  }
  void free() {
    for (final g in glyphs) {
      g.dispose();
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final r = Random(5), n = switch (act) { Act.drive => 3, Act.fly => 9, Act.cry => 26, _ => 20 };
    for (var i = 0; i < n; i++) {
      final a = r.nextDouble(), b = r.nextDouble(), k = r.nextDouble(), late = r.nextDouble() * .35, v = ((t.value - late) / (1 - late)).clamp(0.0, 1.0);
      if (v <= 0 || v >= 1) continue;
      var x = a * s.width, y = 0.0, turn = 0.0, size = .7 + k * .8;
      switch (act) {
        case Act.cry:
          y = -30 + v * v * (s.height + 60);
          size *= .6;
        case Act.party || Act.shock || Act.pop || Act.clap || Act.angry || Act.spin:
          // Thrown from below the middle, then pulled down again.
          final dir = -pi / 2 + (a - .5) * 2.6, far = s.width * (.5 + b * .7);
          x = s.width / 2 + cos(dir) * far * v;
          y = s.height * .72 + sin(dir) * far * 1.5 * v + s.height * .75 * v * v;
          turn = (k - .5) * 9 * v;
        case Act.drive:
          x = s.width * 1.15 - v * s.width * 1.4;
          y = s.height * (.45 + .15 * i) - 3 * sin(v * 60).abs();
          size = 1.8;
        case Act.fly:
          x = -40 + v * (s.width + 80);
          y = s.height * (.15 + b * .6) + sin(v * 9 + i) * 34;
          turn = sin(v * 9 + i) * .3;
        case Act.laugh || Act.jump || Act.eat || Act.wave || Act.think:
          y = s.height + 30 - sin(v * pi) * s.height * (.3 + b * .5);
          turn = sin(v * 14 + i) * .5;
        case Act.shine:
          y = b * s.height;
          size *= sin(v * pi) * 1.3;
          turn = v * 2;
        default: // hearts, kisses, fire and sleep rise
          y = s.height + 40 - v * s.height * (.55 + b * .6);
          x += sin(v * 6 + i) * 22;
          turn = sin(v * 5 + i) * .3;
      }
      if (size <= .02) continue;
      final g = glyphs[i % glyphs.length], fade = v < .1 ? v * 10 : v > .75 ? (1 - v) * 4 : 1.0;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(turn)
        ..scale(size * (.5 + .5 * fade));
      g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}

// ---------- choosing one ----------
class EmojiPicker extends StatefulWidget {
  final ValueChanged<String> onPick;
  final double height;
  const EmojiPicker({super.key, required this.onPick, this.height = 330});
  @override
  State<EmojiPicker> createState() => _EmojiPickerState();
}

class _EmojiPickerState extends State<EmojiPicker> {
  static const _tabs = ['', '🕘', '😀', '👋', '🐻', '🍎', '✈️', '🎉', '💡', '❤️', '🏳️'];
  final find = TextEditingController();
  List<List<Emoji>>? all;
  int tab = 0;
  @override
  void initState() {
    super.initState();
    Emoji.all().then((l) => mounted ? setState(() => all = l) : null);
    find.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    find.dispose();
    super.dispose();
  }

  void _pick(String e) {
    context.appNow.usedEmoji(e).ignore();
    widget.onPick(e);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, l = all, q = find.text.trim().toLowerCase();
    final recent = a.recentEmoji;
    final List<Emoji> show = l == null ? const []
        : q.isNotEmpty ? [for (final g in l) for (final e in g) if (e.words.contains(q) || e.char == q) e]
        : tab == 1 ? [for (final r in recent) Emoji(r, r, '', const [])]
        // All of them in one place, the ones used last on top.
        : tab == 0 ? [for (final r in recent.take(12)) Emoji(r, r, '', const []), for (final g in l) ...g]
        : l[tab - 2];
    return SizedBox(height: widget.height, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: TextField(controller: find, decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: a.tr('Dhoondho: dil, hansi, love…', 'Search: love, laugh, dil…')))),
      if (q.isEmpty) SizedBox(height: 44, child: Row(children: [
        for (var i = 0; i < _tabs.length; i++) Expanded(child: InkWell(
          onTap: () => setState(() => tab = i),
          child: Container(alignment: Alignment.center, decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: tab == i ? p.haldi : Colors.transparent))), child: i == 0 ? Text(a.tr('Sab', 'All'), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)) : i == 1 ? Icon(Icons.history, size: 20, color: p.mut, semanticLabel: a.tr('Haal ke', 'Recent')) : Text(_tabs[i], textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 19))),
        )),
      ])),
      Expanded(child: l == null
          ? const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)))
          : show.isEmpty
          ? Center(child: Text(q.isNotEmpty ? a.tr('Kuch nahi mila', 'Nothing found') : a.tr('Jo bhejoge wo yahan dikhega', 'The ones you use will show here')))
          : GridView.builder(
              key: ValueKey('$tab$q'), padding: const EdgeInsets.all(8), gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 48), itemCount: show.length,
              itemBuilder: (context, i) => Semantics(button: true, label: show[i].name, excludeSemantics: true, child: InkWell(
                borderRadius: BorderRadius.circular(10), onTap: () => _pick(show[i].char),
                onLongPress: show[i].skins.isEmpty ? null : () => _skins(show[i]),
                child: Stack(alignment: Alignment.center, children: [
                  Text(show[i].char, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 27)),
                  if (show[i].skins.isNotEmpty) Positioned(right: 3, bottom: 3, child: Container(width: 5, height: 5, decoration: BoxDecoration(color: p.mut, shape: BoxShape.circle))),
                ]),
              )),
            )),
    ]));
  }

  Future<void> _skins(Emoji e) async {
    final c = await showDialog<String>(context: context, builder: (c) => Dialog(child: Padding(padding: const EdgeInsets.all(14), child: Wrap(alignment: WrapAlignment.center, children: [
          for (final s in [e.char, ...e.skins]) InkWell(borderRadius: BorderRadius.circular(10), onTap: () => Navigator.pop(c, s), child: Padding(padding: const EdgeInsets.all(8), child: Text(s, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 34)))),
        ]))));
    if (c != null && mounted) _pick(c);
  }
}

/// The picker as a sheet. Null when it was closed.
Future<String?> pickEmoji(BuildContext context) => showModalBottomSheet<String>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (c) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom), child: EmojiPicker(height: min(460, (MediaQuery.sizeOf(c).height - MediaQuery.viewInsetsOf(c).bottom) * .72), onPick: (e) => Navigator.pop(c, e))));

/// The person's own row, the full list behind "+", and the way to change it.
class QuickRow extends StatelessWidget {
  final String? chosen;
  final ValueChanged<String?> onPick; // null takes the reaction back
  const QuickRow({super.key, required this.chosen, required this.onPick});
  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, extra = chosen != null && !a.quick.contains(chosen) ? [chosen!] : const <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(26), boxShadow: softShadow(context), border: Border.all(color: p.line)),
        child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final e in [...extra, ...a.quick])
            Semantics(button: true, selected: e == chosen, child: InkWell(
              borderRadius: BorderRadius.circular(24), onTap: () => onPick(e == chosen ? null : e),
              child: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: e == chosen ? p.soft : null, borderRadius: BorderRadius.circular(24)), child: BigEmoji(e, size: 27)),
            )),
          IconButton.filledTonal(tooltip: a.tr('Saare emoji', 'All emoji'), icon: const Icon(Icons.add), onPressed: () async {
            final e = await pickEmoji(context);
            if (e != null) onPick(e);
          }),
        ]),
      ),
      TextButton.icon(onPressed: () => context.open(const QuickEdit()), icon: const Icon(Icons.edit_outlined, size: 18), label: Text(a.tr('Ye emoji badlo', 'Change these emoji'))),
    ]);
  }
}

class QuickEdit extends StatelessWidget {
  const QuickEdit({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, q = a.quick;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Aapke emoji', 'Your emoji'), style: context.text.titleLarge),
      Text(a.tr('Jise badalna ho use dabao. Hatane ke liye cross.', 'Tap one to change it, or the cross to remove it.')),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (i, e) in q.indexed)
          InputChip(
            label: Text(e, style: const TextStyle(fontSize: 24)), deleteButtonTooltipMessage: a.tr('Hatao', 'Remove'), onDeleted: q.length == 1 ? null : () => a.setQuick([...q]..removeAt(i)),
            onPressed: () async {
              final n = await pickEmoji(context);
              if (n != null && !q.contains(n)) await a.setQuick([...q]..[i] = n);
            },
          ),
        if (q.length < 8) ActionChip(avatar: const Icon(Icons.add), label: Text(a.tr('Jodo', 'Add')), onPressed: () async {
          final n = await pickEmoji(context);
          if (n != null && !q.contains(n)) await a.setQuick([...q, n]);
        }),
      ]),
      const SizedBox(height: 10),
      TextButton(onPressed: () => a.setQuick(null), child: Text(a.tr('Pehle jaisa karo', 'Back to the first set'))),
    ]);
  }
}

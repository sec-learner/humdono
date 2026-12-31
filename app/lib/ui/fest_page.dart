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
  'phool': (Color(0xFF7A2350), Color(0xFFAE4468), Color(0xFFFFD0DC)), 'jhanda': (Color(0xFF14315E), Color(0xFF1F5A4C), Color(0xFFFFFFFF)), 'dil': (Color(0xFF7D1738), Color(0xFFB9345A), Color(0xFFFFB3C4)),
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
  const FestArt(this.fest, {super.key, required this.text, this.from, this.still = false});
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
    final a = context.app, f = widget.fest, look = _looks[f?.look] ?? _looks['rang']!, small = widget.still;
    return Container(
      clipBehavior: Clip.antiAlias, constraints: BoxConstraints(minHeight: small ? 190 : 300),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: softShadow(context), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [look.$1, look.$2])),
      child: CustomPaint(
        painter: _FestPainter(c, _looks.containsKey(f?.look) ? f!.look : 'rang', look.$3),
        child: Padding(
          padding: small ? const EdgeInsets.fromLTRB(16, 18, 16, 40) : const EdgeInsets.fromLTRB(24, 30, 24, 64),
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
  final c = TextEditingController();
  int line = 0;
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
      FestArt(e, text: text),
      const SizedBox(height: 12),
      if (e.wishes.length > 1) Center(child: TextButton.icon(onPressed: () => setState(() {
        c.clear();
        line++;
      }), icon: const Icon(Icons.refresh), label: Text(a.tr('Doosri line', 'Another line')))),
      TextField(controller: c, maxLength: 160, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: a.tr('Ya apne shabdon me', 'Or in your own words'))),
      Doing(a.paired ? a.tr('${a.partner} ko wish bhejo', 'Send the wish to ${a.partner}') : a.tr('Wish bhejo', 'Send the wish'), () => a.paired ? sendNow(context, 'fest', text, {'e': e.id}) : context.sheet(SendSheet(text: text))),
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
      FestArt(e, text: x['x'], from: x['out'] == true ? a.name : a.partner),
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

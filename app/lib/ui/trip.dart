import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'love_page.dart';

const rides = ['🛵', '🚗', '🚌', '🚇', '🛺', '🚲', '🚶'];

/// The way home as a small road. It moves by the clock alone: from when they
/// left to when they said they would be home. Never a location.
class TripBar extends StatefulWidget {
  final J x;
  final Color? ink;
  const TripBar(this.x, {super.key, this.ink});
  @override
  State<TripBar> createState() => _TripBarState();
}

class _TripBarState extends State<TripBar> {
  late final Timer t = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
  @override
  void initState() {
    super.initState();
    t;
  }

  @override
  void dispose() {
    t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, x = widget.x, ink = widget.ink ?? context.pal.ink, trip = a.tripTime(x), near = x['st'] == 'near';
    final at = near ? .93 : trip.part, left = trip.left;
    final ride = rides.contains(x['v']) ? x['v'] as String : '🛵';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(label: near ? a.tr('Bas pahunchne wale', 'Almost there') : null, child: ExcludeSemantics(child: SizedBox(height: 40, child: LayoutBuilder(builder: (_, c) => Stack(children: [
        Positioned(left: 14, right: 14, bottom: 7, child: Container(height: 4, decoration: BoxDecoration(color: ink.withValues(alpha: .2), borderRadius: BorderRadius.circular(3)))),
        Positioned(left: 14, bottom: 7, child: Container(width: (c.maxWidth - 28) * at, height: 4, decoration: BoxDecoration(color: context.pal.haldi, borderRadius: BorderRadius.circular(3)))),
        const Positioned(right: 0, bottom: 8, child: Text('🏠', style: TextStyle(fontSize: 24), textScaler: TextScaler.noScaling)),
        // These emoji look to the left, and home is on the right.
        AnimatedPositioned(duration: const Duration(milliseconds: 600), left: (c.maxWidth - 58) * at, bottom: 8, child: Transform.flip(flipX: true, child: Text(ride, style: const TextStyle(fontSize: 24), textScaler: TextScaler.noScaling))),
      ]))))),
      Text(near || left != null && left <= 1 ? a.tr('Bas pahunchne wale', 'Almost there') : left == null ? a.tr('Raaste me', 'On the way') : a.tr('Lagbhag $left minute aur, ${clock(x['eta'])} tak ghar', 'About $left more minutes, home by ${clock(x['eta'])}'), style: TextStyle(color: ink, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// What was said about the way, one thing to a line. The first versions sent it
/// all in one row. [bare] leaves out the time, which the road below shows.
List<String> wayLines(J x, {bool bare = false}) {
  var s = (x['x'] as String).replaceAllMapped(RegExp(r'(\d) (am|pm)\b'), (m) => '${m[1]}\u00a0${m[2]}');
  if (x['st'] == 'left' && !s.contains('\n')) {
    s = s.replaceFirstMapped(RegExp(r'(tak ghar\.|तक घर।|Raaste me hoon\.|रास्ते में हूँ।) +'), (m) => '${m[1]}\n').replaceFirstMapped(RegExp(r' +(Kuch laana hai\?|कुछ लाना है\?)'), (m) => '\n${m[1]}').replaceFirstMapped(RegExp(r'(laana hai\?|लाना है\?) +'), (m) => '${m[1]}\n');
  }
  final l = [for (final e in s.split('\n')) if (e.trim().isNotEmpty) e.trim()];
  if (bare && l.isNotEmpty) l[0] = l[0].replaceFirst(RegExp(r'[,.।]\s*(Ab |अब )?(lagbhag|लगभग) .*$'), '');
  return l;
}

Future<void> _tell(BuildContext context, String st, String x, [J extra = const {}]) async {
  final a = context.appNow;
  await a.sendLove('way', x, extra: {'st': st, ...extra});
  if (context.mounted) await deliver(context);
}

/// Both ways home that are going on now. Mine can be updated with one tap.
class TripCards extends StatelessWidget {
  const TripCards({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, mine = a.tripOf(true), theirs = a.tripOf(false), h = a.hindi;
    return Column(children: [
      if (theirs != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.tr('${a.partner} raaste me hain', '${a.partner} is on the way'), style: context.text.titleMedium), const SizedBox(height: 8), TripBar(theirs),
      ])),
      if (mine != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.tr('Aap raaste me ho', 'You are on the way'), style: context.text.titleMedium), const SizedBox(height: 8), TripBar(mine), const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), icon: const Icon(Icons.home_outlined), label: Text(a.tr('Pahunch gaye', 'Reached')), onPressed: () => _tell(context, 'safe', h ? 'ठीक से पहुँच गए। 🏠' : 'Theek se pahunch gaye. 🏠')),
          if (mine['st'] != 'near') ActionChip(label: Text(a.tr('Bas 5 minute', '5 minutes away')), onPressed: () => _tell(context, 'near', h ? 'बस 5 मिनट, दरवाज़े पर मिलना।' : 'Bas 5 minute, darwaze par milna.', {'v': ?mine['v']})),
          for (final m in const [10, 20])
            ActionChip(label: Text(a.tr('+$m min', '+$m min')), onPressed: () {
              final now = a.clockNow(), left = a.tripTime(mine).left ?? 0, eta = (now.hour * 60 + now.minute + left + m) % 1440;
              _tell(context, 'delay', h ? 'थोड़ा रुक गए। अब लगभग ${clock(eta)} तक घर।' : 'Thoda ruk gaye. Ab lagbhag ${clock(eta)} tak ghar.', {'eta': eta, 'v': ?mine['v']});
            }),
        ]),
      ])),
    ]);
  }
}

/// "I have left", in one tap, with what would be nice to find at home.
class WayPage extends StatefulWidget {
  const WayPage({super.key});
  @override
  State<WayPage> createState() => _WayPageState();
}

const _ready = [('☕', 'Chai', 'Tea', 'garam chai', 'गरम चाय'), ('🍲', 'Khana', 'Food', 'garam khana', 'गरम खाना'), ('💧', 'Thanda paani', 'Cold water', 'thanda paani', 'ठंडा पानी'), ('🚿', 'Garam paani', 'Hot water', 'nahane ka garam paani', 'नहाने का गरम पानी'), ('🤗', 'Ek hug', 'A hug', 'ek hug', 'एक हग')];

class _WayPageState extends State<WayPage> {
  final note = TextEditingController();
  int mins = 30;
  bool ask = true;
  late String ride = context.appNow.setting('ride', '🛵');
  final Set<int> ready = {};
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _left(AppState a) async {
    final h = a.hindi, now = a.clockNow(), eta = mins == 0 ? null : (now.hour * 60 + now.minute + mins + 4) ~/ 5 * 5 % 1440, own = note.text.trim();
    final want = [for (final (i, r) in _ready.indexed) if (ready.contains(i)) h ? r.$5 : r.$4];
    final x = [
      '$ride ${h ? 'रास्ते में हूँ${eta == null ? '।' : ', लगभग ${clock(eta)} तक घर।'}' : 'Raaste me hoon${eta == null ? '.' : ', lagbhag ${clock(eta)} tak ghar.'}'}',
      if (want.isNotEmpty) '${_ready[(ready.toList()..sort()).first].$1} ${h ? 'मिल जाए तो अच्छा: ${want.join(', ')}' : 'Mil jaye to achha: ${want.join(', ')}'}',
      if (own.isNotEmpty) '💬 $own',
      if (ask) h ? '🛍️ कुछ लाना है?' : '🛍️ Kuch laana hai?',
    ].join('\n');
    await a.set('ride', ride);
    if (mounted) await sendNow(context, 'way', x, {'st': 'left', 'eta': ?eta, 'v': ride});
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, h = a.hindi;
    final quick = [
      (Icons.schedule, a.tr('Aaj der hogi', 'Running late'), 'late', h ? 'आज थोड़ी देर होगी। खाना खा लेना, इंतज़ार मत करना।' : 'Aaj thodi der hogi. Khana kha lena, intezaar mat karna.'),
      (Icons.home_outlined, a.tr('Ghar pahunch gaye', 'Reached home'), 'safe', h ? 'ठीक से पहुँच गए। चिंता मत करना।' : 'Theek se pahunch gaye. Chinta mat karna.'),
      (Icons.work_outline, a.tr('Kaam par pahunch gaye', 'Reached work'), 'work', h ? 'ठीक से पहुँच गए। अब काम शुरू। शाम को मिलते हैं।' : 'Theek se pahunch gaye. Ab kaam shuru. Shaam ko milte hain.'),
      (Icons.directions_car_outlined, a.tr('Abhi chala rahe hain', 'Driving right now'), 'busy', h ? 'अभी गाड़ी चला रहे हैं। रुक कर जवाब देंगे।' : 'Abhi gaadi chala rahe hain. Ruk kar jawab denge.'),
      (Icons.flight_takeoff, a.tr('Safar shuru', 'Trip started'), 'out', h ? 'सफ़र शुरू हो गया। पहुँच कर बताएँगे।' : 'Safar shuru ho gaya. Pahunch kar batayenge.'),
    ];
    return SubPage(a.tr('Ghar aa rahe hain', 'Coming home'), [
      const TripCards(),
      const ToBring(),
      if (a.tripOf(true) == null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.tr('Nikal rahe ho?', 'Heading home?'), style: context.text.titleLarge),
        const SizedBox(height: 12),
        Text(a.tr('Kaise aa rahe ho', 'How'), style: context.text.titleSmall),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final r in rides) ChoiceChip(showCheckmark: false, label: Text(r, style: const TextStyle(fontSize: 22)), selected: ride == r, onSelected: (_) => setState(() => ride = r))]),
        const SizedBox(height: 12),
        Text(a.tr('Kitni der me ghar?', 'How long till home?'), style: context.text.titleSmall),
        const SizedBox(height: 6),
        Chips<int>(options: {10: '10 min', 20: '20 min', 30: '30 min', 45: '45 min', 60: a.tr('1 ghanta', '1 hour'), 90: a.tr('Dedh ghanta', '1½ hours'), 0: a.tr('Pata nahi', 'Not sure')}, selected: {mins}, onTap: (m) => setState(() => mins = m)),
        const SizedBox(height: 12),
        Text(a.tr('Ghar par kya mil jaye to achha?', 'What would be nice to find at home?'), style: context.text.titleSmall),
        const SizedBox(height: 6),
        Chips<int>(options: {for (final (i, r) in _ready.indexed) i: '${r.$1} ${a.tr(r.$2, r.$3)}'}, selected: ready, onTap: (i) => setState(() => ready.contains(i) ? ready.remove(i) : ready.add(i))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(a.tr('Poochho: kuch laana hai?', 'Ask if anything is needed')), value: ask, onChanged: (v) => setState(() => ask = v)),
        TextField(controller: note, maxLength: 80, decoration: InputDecoration(counterText: '', labelText: a.tr('Apni baat jodo (marzi se)', 'Add your own words (optional)'))),
        const SizedBox(height: 12),
        if (a.paired) Doing(a.tr('Nikal gaye, bata do', 'I have left, tell them'), () => _left(a)),
      ])),
      if (a.paired && a.tripOf(false) == null) ...[
        Heading(a.tr('${a.partner} bahar hain?', 'Is ${a.partner} out?')),
        Rows([ListTile(
          leading: const Icon(Icons.help_outline), title: Text(a.tr('Poochho kab tak aana hoga', 'Ask when they will be home')), subtitle: Text(a.tr('Unhe ek tap me jawab dene ke button milenge', 'They get buttons to answer in one tap')), trailing: const Icon(Icons.send_outlined, size: 20),
          onTap: () => sendNow(context, 'way', h ? 'कब तक घर आना होगा? जब फ़ुर्सत हो बता देना।' : 'Kab tak ghar aana hoga? Jab fursat ho bata dena.', {'st': 'ask'}),
        )]),
      ],
      Heading(a.tr('Ek tap me batao', 'Say it in one tap')),
      Rows([
        for (final (i, t, st, x) in quick) ListTile(leading: Icon(i), title: Text(t), subtitle: Text(x), trailing: const Icon(Icons.send_outlined, size: 20), onTap: () => context.open(SendSheet(text: x, kind: 'way', extra: {'st': st}))),
      ]),
      Text(a.tr('Raasta sirf ghadi se chalta hai. Aapki location kabhi nahi jaati.', 'The road moves by the clock only. Your location is never sent.'), style: context.text.bodySmall),
    ]);
  }
}

/// Things the partner is waiting for, until they are bought or a day passes.
class ToBring extends StatelessWidget {
  const ToBring({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = a.toBring.where((x) => x['seen'] != null).toList();
    if (l.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final x in l) Panel(padding: const EdgeInsets.fromLTRB(14, 10, 14, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.shopping_bag_outlined, color: context.pal.haldi), const SizedBox(width: 10),
          Expanded(child: InkWell(onTap: () => openLove(context, x), child: Text(x['o'] is List ? headOf(x) : x['x']))),
          TextButton(onPressed: () async {
            await a.reactLove(x['id'], 'got');
            if (context.mounted) await deliver(context);
          }, child: Text(a.tr('Sab le liya', 'Got it all'))),
        ]),
        if (x['o'] is List) BringList(x),
      ])),
    ]);
  }
}

/// "Please bring: milk, bread" without the names, which stand below as a list.
String headOf(J x) {
  final s = x['x'] as String, tail = (x['o'] as List).join(', ');
  return s.endsWith(tail) ? s.substring(0, s.length - tail.length).trimRight().replaceFirst(RegExp(r':$'), '') : s;
}

/// The one who shops ticks things off; the one who asked sees the ticks.
class BringList extends StatelessWidget {
  final J x;
  final Color? ink;
  const BringList(this.x, {super.key, this.ink});
  @override
  Widget build(BuildContext context) {
    final a = context.app, o = List<String>.from(x['o']), c = ink ?? context.pal.ink, got = gotOf(x), mine = x['out'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, t) in o.indexed)
        InkWell(
          onTap: mine ? null : () async {
            final n = {...got};
            n.contains(i) ? n.remove(i) : n.add(i);
            await a.reactLove(x['id'], n.length == o.length ? 'got' : n.isEmpty ? 'ok' : 'got:${(n.toList()..sort()).join(',')}');
            if (a.auto) a.syncNow().ignore();
          },
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(got.contains(i) ? Icons.check_circle : Icons.circle_outlined, size: 21, color: got.contains(i) ? context.pal.haldi : c.withValues(alpha: .6), semanticLabel: got.contains(i) ? a.tr('Le liya', 'Got it') : a.tr('Baaki', 'To get')),
            const SizedBox(width: 9),
            Flexible(child: Text(t, style: TextStyle(color: c, fontSize: 16, decoration: got.contains(i) ? TextDecoration.lineThrough : null, decorationColor: c))),
          ])),
        ),
    ]);
  }
}

Set<int> gotOf(J x) {
  final n = (x['o'] as List).length, r = '${x['r'] ?? ''}';
  if (r == 'got') return {for (var i = 0; i < n; i++) i};
  return !r.startsWith('got:') ? {} : {for (final s in r.substring(4).split(',')) if (int.tryParse(s) case final int i when i >= 0 && i < n) i};
}

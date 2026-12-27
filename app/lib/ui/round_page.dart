import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart';
import 'emoji.dart' show burst;
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';

/// "Ye ya wo": a whole round goes to the partner first. Nobody has to answer
/// before asking. Each set of answers is a message of its own, `picks`.
class GamePage extends StatefulWidget {
  const GamePage({super.key});

  static List<String> _q(AppState a, Pair2 g) {
    final h = a.hindi, who = g.group == 'kaun' && a.name.isNotEmpty;
    return [g.text.get(h), who ? a.name : g.a.get(h), who ? a.partner : g.b.get(h)];
  }

  static Future<void> send(BuildContext context, String group, List<List<String>> q) {
    final a = context.appNow, r = rounds[group];
    return sendNow(context, 'round', q.length == 1 ? q.first.first : '${r?.$1 ?? '✏️'} ${r == null ? '' : a.hindi ? r.$4 : r.$2}: ${q.length} ${a.hindi ? 'सवाल' : 'sawaal'}', {'q': q, 'gr': group});
  }

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  String group = 'all';
  @override
  Widget build(BuildContext context) {
    final a = context.app, all = a.allLove, open = a.paired;
    final done = {for (final x in all) if (x['k'] == 'picks' && x['out'] == true) x['re']}, sent = {for (final x in all) if (x['k'] == 'round' && x['out'] == true && (x['q'] as List).length > 1) x['gr']};
    final turn = [for (final x in all.reversed) if (x['k'] == 'round' && x['out'] == false && !done.contains(x['id'])) x].take(3);
    final heard = [for (final x in all.reversed) if (x['k'] == 'round' && x['out'] == true && a.picksOf(x['id'], false) != null) x].take(3);
    final sets = {for (final k in rounds.keys) if ([for (final g in a.content.games) if (g.group == k) g] case final l when l.isNotEmpty) k: l};
    final shown = [for (final e in sets.entries) if (group == 'all' || group == e.key) e];
    return SubPage(a.tr('Ye ya wo?', 'This or that?'), [
      Text(open ? a.tr('Ek sawaal ya poora round bhejo. ${a.partner} chat me hi ek tap se jawab denge.', 'Send one question or a whole round. ${a.partner} answers with one tap, right in the chat.') : a.tr('Khelne ke liye pehle partner se judo.', 'Connect with your partner to play.')),
      const SizedBox(height: 14),
      if (turn.isNotEmpty) ...[
        Heading(a.tr('Aapki baari', 'Your turn')),
        Rows([for (final x in turn) ListTile(title: Text(x['x']), trailing: const Icon(Icons.play_arrow), onTap: () => context.go(RoundPage(x['id'])))]),
      ],
      if (heard.isNotEmpty) ...[
        Heading(a.tr('${a.partner} ke jawab', 'Answers from ${a.partner}')),
        Rows([for (final x in heard) ListTile(title: Text(x['x']), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(RoundPage(x['id'])))]),
      ],
      ChipLine<String>(options: {'all': a.tr('Sab', 'All'), for (final k in sets.keys) k: '${rounds[k]!.$1} ${a.tr(rounds[k]!.$2, rounds[k]!.$3)}'}, selected: {group}, onTap: (k) => setState(() => group = k)),
      const SizedBox(height: 14),
      if (open) ...[
        Heading(a.tr('Poora round bhejo', 'Send a whole round')),
        Rows([
          for (final e in shown)
            ListTile(
              leading: Text(rounds[e.key]!.$1, style: const TextStyle(fontSize: 28)), title: Text(a.tr(rounds[e.key]!.$2, rounds[e.key]!.$3)),
              subtitle: Text(sent.contains(e.key) ? a.tr('${e.value.length} sawaal, pehle bheja tha', '${e.value.length} questions, sent before') : a.tr('${e.value.length} sawaal', '${e.value.length} questions')),
              trailing: IconButton(tooltip: a.tr('Poora round bhejo', 'Send the whole round'), icon: const Icon(Icons.send_outlined, size: 20), onPressed: () => GamePage.send(context, e.key, [for (final g in e.value) GamePage._q(a, g)])),
            ),
        ]),
        OutlinedButton.icon(onPressed: () => context.open(const _Own()), icon: const Icon(Icons.edit_outlined), label: Text(a.tr('Apna sawaal banao', 'Make your own question'))),
        const SizedBox(height: 14),
      ],
      Heading(open ? a.tr('Ya sirf ek sawaal poochho', 'Or ask just one question') : a.tr('Sawaal', 'Questions')),
      for (final e in shown)
        for (final q in [for (final g in e.value) GamePage._q(a, g)])
          Panel(padding: const EdgeInsets.fromLTRB(14, 10, 6, 12), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(q[0], style: context.text.titleMedium),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [_Pick('', q[1], false), _Pick('', q[2], false)]),
            ])),
            if (open) IconButton(tooltip: a.tr('Ye poochho', 'Ask this'), icon: const Icon(Icons.send_outlined, size: 20), onPressed: () => GamePage.send(context, e.key, [q])),
          ])),
    ]);
  }
}

/// Sends my answers to a round.
Future<void> sendPicks(BuildContext context, J round, List<int> v) async {
  final a = context.appNow, q = round['q'] as List, n = q.length;
  await a.sendLove('picks', n == 1 ? '${q[0][1 + v[0]]}' : a.hindi ? '$n सवालों के जवाब दे दिए' : '$n sawaalon ke jawab de diye', extra: {'re': round['id'], 'v': v.join()});
  await a.setPlay(round['id'], null);
  if (!context.mounted) return;
  burst(context, '🎉');
  a.auto ? a.syncNow().ignore() : await deliver(context);
}

/// An answer to tap, inside a message. [who] picked it.
class PickButton extends StatelessWidget {
  final String text;
  final List<String> who;
  final Color ink;
  final VoidCallback? onTap;
  const PickButton(this.text, {super.key, this.who = const [], required this.ink, this.onTap});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 6), child: OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(210, 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), foregroundColor: ink, side: BorderSide(color: ink.withValues(alpha: who.isEmpty ? .4 : .85), width: who.isEmpty ? 1 : 1.6), backgroundColor: who.isEmpty ? null : ink.withValues(alpha: .15)),
        onPressed: onTap, child: Text([if (who.isEmpty) text else '✓ $text', ...who].join('  ·  '), textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: who.isEmpty ? null : FontWeight.w700)),
      ));
}

/// The round itself, inside its message: one question at a time with both
/// answers open. The same card later shows what each of the two picked.
class RoundCard extends StatefulWidget {
  final J x;
  final Color ink;
  const RoundCard(this.x, this.ink, {super.key});
  @override
  State<RoundCard> createState() => _RoundCardState();
}

class _RoundCardState extends State<RoundCard> {
  int at = 0;
  bool play = false, sending = false;

  @override
  Widget build(BuildContext context) {
    final a = context.app, x = widget.x, id = x['id'] as String, ink = widget.ink, asked = x['out'] == true, q = [for (final e in x['q'] as List) List<String>.from(e)], n = q.length, one = n == 1;
    final mine = a.picksOf(id, true), theirs = a.picksOf(id, false), so = a.playOf(id);
    final can = mine == null && !sending && (!asked || one || play || so.isNotEmpty), i = (can ? so.length : at).clamp(0, n - 1), e = q[i];
    // Theirs stay closed while mine are open, so that nobody is swayed.
    final see = theirs != null && (mine != null || asked && (one || !can));
    Future<void> choose(int v) async {
      final all = [...so, v];
      if (all.length < n) return a.setPlay(id, all);
      setState(() => sending = true);
      await sendPicks(context, x, all);
      if (mounted) setState(() => sending = play = false);
    }

    final both = mine != null && theirs != null, same = both ? [for (var k = 0; k < n; k++) if (mine[k] == theirs[k]) k].length : 0;
    final say = both
        ? one ? same == 1 ? a.tr('Dono ka ek hi jawab!', 'You both picked the same!') : a.tr('Alag alag, isi me maza hai.', 'Different picks. That is the fun of it.') : a.tr('$n me se $same jawab ek jaise', '$same of $n answers are the same')
        : see ? a.tr('${a.partner} ne jawab de diya', '${a.partner} has answered')
        : theirs != null && can ? a.tr('${a.partner} ne chun liya. Aapke baad khulega.', '${a.partner} has picked. It opens after yours.')
        : mine != null ? a.tr('Aapka jawab chala gaya', 'Your answer is sent')
        : asked ? one ? a.tr('${a.partner} ke jawab ka intezaar. Aap bhi chun sakte ho.', 'Waiting for ${a.partner}. You can pick yours too.') : a.tr('${a.partner} ke jawab ka intezaar', 'Waiting for ${a.partner}')
        : one ? a.tr('Ek chuno', 'Pick one') : null;
    final dim = TextStyle(color: ink.withValues(alpha: .8), fontSize: 14), flat = TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 8), textStyle: const TextStyle(fontFamily: 'Mukta', fontSize: 15, fontWeight: FontWeight.w700));
    Widget step(IconData icon, String t, int to) => IconButton(tooltip: t, color: ink, disabledColor: ink.withValues(alpha: .3), visualDensity: VisualDensity.compact, icon: Icon(icon), onPressed: to < 0 || to >= n ? null : () => setState(() => at = to));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      if (!one) ...[
        SizedBox(width: 210, child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: (can ? i : i + 1) / n, minHeight: 5, color: context.pal.haldi, backgroundColor: ink.withValues(alpha: .18)))),
        const SizedBox(height: 8),
        Text(e[0], key: ValueKey('q$i'), style: TextStyle(color: ink, fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
      ],
      for (final v in const [0, 1])
        PickButton(e[1 + v], ink: ink, who: [if (mine?[i] == v) a.tr('aap', 'you'), if (see && theirs[i] == v) a.partner], onTap: can ? () => choose(v) : null),
      if (!one) can
          ? Row(mainAxisSize: MainAxisSize.min, children: [Text('${i + 1} / $n', style: dim), if (so.isNotEmpty) TextButton(style: flat, onPressed: () => a.setPlay(id, so.sublist(0, so.length - 1)), child: Text(a.tr('Pichhla', 'Previous')))])
          : Row(mainAxisSize: MainAxisSize.min, children: [step(Icons.chevron_left, a.tr('Pichhla', 'Previous'), i - 1), Text('${i + 1} / $n', style: dim), step(Icons.chevron_right, a.tr('Agla', 'Next'), i + 1)]),
      if (say != null) Text(say, style: dim.copyWith(fontWeight: both ? FontWeight.w700 : null)),
      if (!one && !can && !sending && (mine == null || theirs != null)) Wrap(children: [
        if (mine == null) TextButton(style: flat, onPressed: () => setState(() => play = true), child: Text(a.tr('Main bhi khelun', 'Play it too'))),
        if (theirs != null) TextButton(style: flat, onPressed: () => context.go(RoundPage(id)), child: Text(a.tr('Sab ek saath dekho', 'See all at once'))),
      ]),
    ]);
  }
}

class _Own extends StatefulWidget {
  const _Own();
  @override
  State<_Own> createState() => _OwnState();
}

class _OwnState extends State<_Own> {
  final c = [for (var i = 0; i < 3; i++) TextEditingController()];
  @override
  void dispose() {
    for (final x in c) {
      x.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Apna sawaal', 'Your question'), style: context.text.headlineMedium),
      const SizedBox(height: 12),
      TextField(controller: c[0], autofocus: true, maxLength: 90, decoration: InputDecoration(counterText: '', labelText: a.tr('Sawaal', 'Question'), hintText: a.hindi ? 'संडे को क्या करें?' : 'Sunday ko kya karein?')),
      const SizedBox(height: 10),
      for (final (i, h, r) in const [(1, 'फ़िल्म', 'Film'), (2, 'घर पर आराम', 'Ghar par aaram')])
        Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: c[i], maxLength: 30, decoration: InputDecoration(counterText: '', labelText: a.tr('Jawab $i', 'Answer $i'), hintText: a.hindi ? h : r))),
      Doing(a.tr('Bhejo', 'Send'), () async {
        final q = [for (final x in c) x.text.trim()];
        if (q.any((x) => x.isEmpty)) return context.say(a.tr('Sawaal aur dono jawab likho', 'Write the question and both answers'));
        await GamePage.send(context, 'own', [q]);
      }),
    ]);
  }
}

class RoundPage extends StatefulWidget {
  final String id;
  const RoundPage(this.id, {super.key});
  @override
  State<RoundPage> createState() => _RoundPageState();
}

class _RoundPageState extends State<RoundPage> {
  bool play = false, sending = false;

  @override
  Widget build(BuildContext context) {
    final a = context.app, x = a.loveOf(widget.id);
    if (x == null) return SubPage(a.tr('Ye ya wo?', 'This or that?'), [Text(a.tr('Ye round is phone par nahi hai.', 'This round is not on this phone.'))]);
    final q = [for (final e in x['q'] as List) List<String>.from(e)], asked = x['out'] == true, mine = a.picksOf(widget.id, true), theirs = a.picksOf(widget.id, false), picks = a.playOf(widget.id);
    final playing = mine == null && !sending && (play || !asked);
    if (playing && picks.length < q.length) return _play(a, x, q, picks);
    final both = mine != null && theirs != null, show = theirs != null;
    return SubPage(a.tr('Ye ya wo?', 'This or that?'), [
      Text(x['x'], style: context.text.headlineSmall),
      const SizedBox(height: 12),
      if (both)
        _Score([for (var i = 0; i < q.length; i++) if (mine[i] == theirs[i]) i].length, q.length)
      else if (theirs == null) ...[
        Text(asked && mine == null ? a.tr('${a.partner} ke jawab ka intezaar hai. Aate hi yahan dikhega.', 'Waiting for ${a.partner}. The answers will show here.') : a.tr('Aapke jawab chale gaye. ${a.partner} bhi khelenge to dono saath dikhenge.', 'Your answers are sent. When ${a.partner} plays too, you will see both side by side.')),
        const SizedBox(height: 14),
      ],
      if (mine == null && asked)
        OutlinedButton(onPressed: () => setState(() => play = true), child: Text(theirs == null ? a.tr('Tab tak main bhi khelun', 'Play it myself meanwhile') : a.tr('Main bhi khelun, phir milayein', 'Play it too, then compare'))),
      const SizedBox(height: 14),
      for (final (i, e) in q.indexed)
        Panel(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e[0], style: context.text.titleMedium),
          const SizedBox(height: 8),
          if (mine == null && !show) Text('${e[1]}  /  ${e[2]}')
          else Wrap(spacing: 8, runSpacing: 6, children: [
            if (both && mine[i] == theirs[i]) _Pick('💞', a.tr('Dono: ${e[1 + mine[i]]}', 'Both: ${e[1 + mine[i]]}'), true)
            else ...[
              if (show) _Pick('', '${a.partner}: ${e[1 + theirs[i]]}', false),
              if (mine != null) _Pick('', '${a.tr('Aap', 'You')}: ${e[1 + mine[i]]}', false),
            ],
          ]),
        ])),
    ]);
  }

  Widget _play(AppState a, J x, List<List<String>> q, List<int> picks) {
    final i = picks.length, e = q[i], p = context.pal;
    Future<void> choose(int v) async {
      final all = [...picks, v];
      if (all.length < q.length) return a.setPlay(widget.id, all);
      setState(() => sending = true);
      await sendPicks(context, x, all);
      if (mounted) setState(() => sending = false);
    }

    Widget card(int v, Color c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Material(
          color: c, borderRadius: BorderRadius.circular(26), clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: () => choose(v), child: SizedBox(width: double.infinity, child: Center(child: Padding(padding: const EdgeInsets.all(16), child: FittedBox(fit: BoxFit.scaleDown, child: Text(e[1 + v], textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontFamily: 'Baloo', fontSize: 34, fontVariations: [FontVariation('wght', 700)]))))))),
        )));
    return Scaffold(
      appBar: AppBar(title: Text('${i + 1} / ${q.length}'), actions: [if (i > 0) TextButton(onPressed: () => a.setPlay(widget.id, picks.sublist(0, i - 1)), child: Text(a.tr('Pichhla', 'Previous')))]),
      body: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: Column(children: [
        ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: i / q.length, minHeight: 8, color: p.haldi, backgroundColor: p.soft)),
        const SizedBox(height: 18),
        Expanded(child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
          child: Column(key: ValueKey(i), children: [
            Text(e[0], textAlign: TextAlign.center, style: context.text.headlineSmall),
            const SizedBox(height: 10),
            card(0, const Color(0xFFB8345A)), card(1, const Color(0xFF272F6B)),
          ]),
        )),
      ]))),
    );
  }
}

class _Score extends StatelessWidget {
  final int same, of;
  const _Score(this.same, this.of);
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Panel(color: context.pal.soft, child: Column(children: [
      Text('$same / $of', style: context.text.displaySmall),
      Text(same == of ? a.tr('Ek dum same same!', 'Exactly the same!') : same * 2 >= of ? a.tr('Kaafi baatein milti hain', 'You agree on a lot') : a.tr('Alag alag pasand, isi me maza hai', 'Different tastes. That is the fun of it'), textAlign: TextAlign.center),
    ]));
  }
}

class _Pick extends StatelessWidget {
  final String emoji, text;
  final bool strong;
  const _Pick(this.emoji, this.text, this.strong);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: strong ? context.pal.neel : context.pal.soft, borderRadius: BorderRadius.circular(14)),
        child: Text(emoji.isEmpty ? text : '$emoji $text', style: TextStyle(color: strong ? context.pal.onNeel : context.pal.ink)),
      );
}

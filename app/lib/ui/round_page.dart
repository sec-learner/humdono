import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart';
import 'emoji.dart' show burst;
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';

/// "Ye ya wo": a whole round goes to the partner first. Nobody has to answer
/// before asking. Each set of answers is a message of its own, `picks`.
class GamePage extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final a = context.app, all = a.allLove;
    final done = {for (final x in all) if (x['k'] == 'picks' && x['out'] == true) x['re']}, sent = {for (final x in all) if (x['k'] == 'round' && x['out'] == true && (x['q'] as List).length > 1) x['gr']};
    final turn = [for (final x in all.reversed) if (x['k'] == 'round' && x['out'] == false && !done.contains(x['id'])) x].take(3);
    final heard = [for (final x in all.reversed) if (x['k'] == 'round' && x['out'] == true && a.picksOf(x['id'], false) != null) x].take(3);
    return SubPage(a.tr('Ye ya wo?', 'This or that?'), [
      Text(a.tr('Ek poora round ${a.partner} ko bhejo aur jaano unki rai. Aapko pehle jawab nahi dena. Mann ho to baad me aap bhi khelo.', 'Send ${a.partner} a whole round and find out what they think. You do not have to answer first. Play it yourself later if you like.')),
      const SizedBox(height: 14),
      if (turn.isNotEmpty) ...[
        Heading(a.tr('Aapki baari', 'Your turn')),
        Rows([for (final x in turn) ListTile(title: Text(x['x']), trailing: const Icon(Icons.play_arrow), onTap: () => context.go(RoundPage(x['id'])))]),
      ],
      if (heard.isNotEmpty) ...[
        Heading(a.tr('${a.partner} ke jawab', 'Answers from ${a.partner}')),
        Rows([for (final x in heard) ListTile(title: Text(x['x']), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(RoundPage(x['id'])))]),
      ],
      Heading(a.tr('Round chuno', 'Pick a round')),
      for (final e in rounds.entries)
        if ([for (final g in a.content.games) if (g.group == e.key) g] case final l when l.isNotEmpty)
          Panel(padding: EdgeInsets.zero, child: ExpansionTile(
            shape: const Border(), tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), leading: Text(e.value.$1, style: const TextStyle(fontSize: 30)),
            title: Text(a.tr(e.value.$2, e.value.$3), style: context.text.titleMedium),
            subtitle: Text(sent.contains(e.key) ? a.tr('${l.length} sawaal, pehle bheja tha', '${l.length} questions, sent before') : a.tr('${l.length} sawaal', '${l.length} questions')),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
            children: [
              if (a.paired) Padding(padding: const EdgeInsets.only(right: 8, bottom: 6), child: Doing(a.tr('Poora round bhejo', 'Send the whole round'), () => send(context, e.key, [for (final g in l) _q(a, g)]))),
              for (final g in l)
                ListTile(
                  dense: true, contentPadding: EdgeInsets.zero, title: Text(_q(a, g)[0]), subtitle: Text('${_q(a, g)[1]}  /  ${_q(a, g)[2]}'),
                  trailing: a.paired ? IconButton(tooltip: a.tr('Sirf ye poochho', 'Ask only this'), icon: const Icon(Icons.send_outlined, size: 20), onPressed: () => send(context, e.key, [_q(a, g)])) : null,
                ),
            ],
          )),
      if (a.paired)
        OutlinedButton.icon(onPressed: () => context.open(const _Own()), icon: const Icon(Icons.edit_outlined), label: Text(a.tr('Apna sawaal banao', 'Make your own question')))
      else
        Text(a.tr('Khelne ke liye pehle partner se judo.', 'Connect with your partner to play.')),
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
  final List<int> picks = [];
  bool play = false, peek = false, sending = false;

  @override
  Widget build(BuildContext context) {
    final a = context.app, x = a.loveOf(widget.id);
    if (x == null) return SubPage(a.tr('Ye ya wo?', 'This or that?'), [Text(a.tr('Ye round is phone par nahi hai.', 'This round is not on this phone.'))]);
    final q = [for (final e in x['q'] as List) List<String>.from(e)], asked = x['out'] == true, mine = a.picksOf(widget.id, true), theirs = a.picksOf(widget.id, false);
    final playing = mine == null && !sending && (play || !asked);
    if (playing && picks.length < q.length) return _play(a, q);
    final both = mine != null && theirs != null, show = both || theirs != null && peek;
    return SubPage(a.tr('Ye ya wo?', 'This or that?'), [
      Text(x['x'], style: context.text.headlineSmall),
      const SizedBox(height: 12),
      if (both)
        _Score([for (var i = 0; i < q.length; i++) if (mine[i] == theirs[i]) i].length, q.length)
      else if (theirs == null) ...[
        Text(asked && mine == null ? a.tr('${a.partner} ke jawab ka intezaar hai. Aate hi yahan dikhega.', 'Waiting for ${a.partner}. The answers will show here.') : a.tr('Aapke jawab chale gaye. ${a.partner} bhi khelenge to dono saath dikhenge.', 'Your answers are sent. When ${a.partner} plays too, you will see both side by side.')),
        const SizedBox(height: 14),
      ] else if (!peek) ...[
        Text(a.tr('${a.partner} ne jawab de diye!', '${a.partner} has answered!'), style: context.text.titleMedium),
        const SizedBox(height: 12),
        Doing(a.tr('Unke jawab dekho', 'See their answers'), () async {
          burst(context, '🎉');
          setState(() => peek = true);
        }),
        const SizedBox(height: 10),
      ],
      if (mine == null && asked && !peek)
        OutlinedButton(onPressed: () => setState(() => play = true), child: Text(theirs == null ? a.tr('Tab tak main bhi khelun', 'Play it myself meanwhile') : a.tr('Pehle main khelun, phir milayein', 'Let me play first, then compare'))),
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

  Widget _play(AppState a, List<List<String>> q) {
    final i = picks.length, e = q[i], p = context.pal;
    Future<void> choose(int v) async {
      picks.add(v);
      if (picks.length < q.length) return setState(() {});
      setState(() => sending = true);
      final n = q.length;
      await a.sendLove('picks', n == 1 ? e[1 + v] : a.hindi ? '$n सवालों के जवाब दे दिए' : '$n sawaalon ke jawab de diye', extra: {'re': widget.id, 'v': picks.join()});
      if (!mounted) return;
      setState(() => sending = false);
      burst(context, '🎉');
      a.auto ? a.syncNow().ignore() : await deliver(context);
    }

    Widget card(int v, Color c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Material(
          color: c, borderRadius: BorderRadius.circular(26), clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: () => choose(v), child: SizedBox(width: double.infinity, child: Center(child: Padding(padding: const EdgeInsets.all(16), child: FittedBox(fit: BoxFit.scaleDown, child: Text(e[1 + v], textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontFamily: 'Baloo', fontSize: 34, fontVariations: [FontVariation('wght', 700)]))))))),
        )));
    return Scaffold(
      appBar: AppBar(title: Text('${i + 1} / ${q.length}'), actions: [if (i > 0) TextButton(onPressed: () => setState(() => picks.removeLast()), child: Text(a.tr('Pichhla', 'Previous')))]),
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

import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'love_page.dart';

Future<void> _go(BuildContext context, String kind, String x, J extra) async {
  final a = context.appNow, nav = Navigator.of(context), root = nav.context;
  await a.sendLove(kind, x, extra: extra);
  nav.popUntil((r) => r.isFirst);
  a.showChat();
  a.auto ? a.syncNow().ignore() : root.mounted ? await deliver(root) : null;
}

/// This or that: my pick goes along, hidden until the partner has picked too.
class GamePage extends StatelessWidget {
  const GamePage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, h = a.hindi, sent = {for (final x in a.allLove) if (x['k'] == 'game') x['g']?['id']};
    final all = [...a.content.games]..sort((x, y) => (sent.contains(x.id) ? 1 : 0) - (sent.contains(y.id) ? 1 : 0));
    return SubPage(a.tr('Ye ya wo?', 'This or that?'), [
      Text(a.tr('Apna jawab chuno. ${a.partner} ko pehle sawaal dikhega, aur jawab dene ke baad aapka jawab khulega.', 'Pick your answer. ${a.partner} sees the question first, and your answer opens after theirs.')),
      const SizedBox(height: 14),
      for (final Pair2 g in all)
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g.text.get(h), style: context.text.titleMedium),
          if (sent.contains(g.id)) Text(a.tr('Khel chuke ho', 'Played before'), style: context.text.bodySmall),
          const SizedBox(height: 10),
          Row(children: [
            for (final (i, t) in [g.a, g.b].indexed) ...[
              if (i == 1) const SizedBox(width: 10),
              Expanded(child: FilledButton.tonal(onPressed: !a.paired ? null : () => _go(context, 'game', g.text.get(h), {'g': {'id': g.id, 'a': g.a.get(h), 'b': g.b.get(h), 'm': i}}), child: Text(t.get(h), textAlign: TextAlign.center))),
            ],
          ]),
        ])),
      if (!a.paired) Text(a.tr('Khelne ke liye pehle partner se judo.', 'Connect with your partner to play.')),
    ]);
  }
}

/// The days that made the two of them, on one line. Both can add.
class StoryPage extends StatefulWidget {
  const StoryPage({super.key});
  @override
  State<StoryPage> createState() => _StoryPageState();
}

class _StoryPageState extends State<StoryPage> {
  final c = TextEditingController();
  int? day;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal;
    final l = [for (final x in a.allLove) if (x['k'] == 'mile' && x['dt'] is int) x]..sort((x, y) => (x['dt'] as int) - (y['dt'] as int));
    return SubPage(a.tr('Hamari kahani', 'Our story'), [
      if (l.isEmpty) Text(a.tr('Pehli mulaqat, shaadi, pehla ghar. Jo din yaad rakhne hain, yahan jodo.', 'The day you met, your wedding, your first home. Add the days worth keeping.')),
      for (final (i, x) in l.indexed)
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 34, child: Column(children: [
            Container(width: 2, height: 10, color: i == 0 ? Colors.transparent : p.line),
            Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: (x['out'] == true) == a.wife ? p.her : p.him, border: Border.all(color: p.card, width: 3), boxShadow: softShadow(context))),
            Expanded(child: Container(width: 2, color: i == l.length - 1 ? Colors.transparent : p.line)),
          ])),
          Expanded(child: Panel(padding: const EdgeInsets.fromLTRB(16, 10, 6, 12), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${shortDate(x['dt'])} ${dateOf(x['dt']).year}', style: context.text.bodySmall),
              Text(x['x'], style: context.text.titleMedium),
            ])),
            IconButton(tooltip: a.tr('Hatao', 'Remove'), icon: Icon(Icons.close, size: 18, color: p.mut), onPressed: () async {
              if (await context.sure(a.tr('Ise hata dein?', 'Remove this?'), a.tr('Sirf aapke phone se hatega.', 'It is removed only from your phone.'), a.tr('Hatao', 'Remove'))) await a.dropLove(x['id']);
            }),
          ]))),
        ])),
      const SizedBox(height: 10),
      Heading(a.tr('Ek din jodo', 'Add a day')),
      TextField(controller: c, maxLength: 80, decoration: InputDecoration(hintText: a.tr('jaise: pehli mulaqat', 'e.g. the day we met'))),
      OutlinedButton.icon(icon: const Icon(Icons.event_outlined), label: Text(day == null ? a.tr('Tareekh chuno', 'Choose the date') : '${shortDate(day!)} ${dateOf(day!).year}'), onPressed: () async {
        final now = dateOf(a.today), t = DateTime(now.year, now.month, now.day), d = await showDatePicker(context: context, initialDate: t, firstDate: DateTime(1950), lastDate: t);
        if (d != null && mounted) setState(() => day = dayOf(d));
      }),
      const SizedBox(height: 10),
      Doing(a.tr('Jodo', 'Add'), !a.paired ? null : () async {
        if (c.text.trim().isEmpty || day == null) return context.say(a.tr('Naam aur tareekh dono daalo.', 'Add both a name and a date.'));
        await a.sendLove('mile', c.text.trim(), extra: {'dt': day});
        c.clear();
        setState(() => day = null);
        a.auto ? a.syncNow().ignore() : context.mounted ? await deliver(context) : null;
      }),
      if (!a.paired) Text(a.tr('Ye aap dono ke phone par dikhta hai, isliye pehle partner se judo.', 'It shows on both phones, so connect with your partner first.')),
    ]);
  }
}

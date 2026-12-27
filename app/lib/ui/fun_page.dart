import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'love_page.dart';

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

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../core/content.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'labels.dart';

class IdeasPage extends StatefulWidget {
  const IdeasPage({super.key});
  @override
  State<IdeasPage> createState() => _IdeasPageState();
}

class _IdeasPageState extends State<IdeasPage> {
  String kind = 'all', cost = 'all';
  final c = TextEditingController(), price = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> _plan(Idea i) async {
    final a = context.appNow, t = dateOf(a.today), d = DateTime(t.year, t.month, t.day);
    final x = await showDatePicker(context: context, initialDate: d.add(const Duration(days: 1)), firstDate: d.add(const Duration(days: 1)), lastDate: d.add(const Duration(days: 365)));
    if (x == null) return;
    await a.put({'reminders': [...a.list('reminders'), {'id': hex(randomBytes(6)), 'type': 'custom', 'title': i.title.get(a.hindi), 't': 10 * 60, 'rep': 'once', 'day': dayOf(x), 'wds': [], 'on': true}]});
    if (mounted) context.say(a.tr('${shortDate(dayOf(x))} ka plan ban gaya. Subah 10 baje yaad aayegi.', 'Planned for ${shortDate(dayOf(x))}. We will remind you at 10 am.'));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, gifts = a.list('gifts');
    final ideas = a.content.ideas.where((i) => (kind == 'all' || i.kind == kind) && (cost == 'all' || i.cost == cost)).toList();
    return SubPage(a.tr('Date aur gift planner', 'Date and gift planner'), [
      Chips<String>(options: {'all': a.tr('Sab', 'All'), 'date': a.tr('Date', 'Date'), 'gift': a.tr('Gift', 'Gift')}, selected: {kind}, onTap: (k) => setState(() => kind = k)),
      const SizedBox(height: 10),
      Chips<String>(options: {'all': a.tr('Koi bhi kharcha', 'Any cost'), ...say(a, costs)}, selected: {cost}, onTap: (k) => setState(() => cost = k)),
      const SizedBox(height: 14),
      if (kind != 'date') ...[
        Heading(a.tr('Meri gift list', 'My gift list'), sub: a.tr('Surprise hai: partner ko kabhi nahi dikhti', 'It\'s a surprise: your partner never sees this')),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: TextField(controller: c, maxLength: 60, decoration: InputDecoration(counterText: '', labelText: a.tr('Kya', 'What')))),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: TextField(controller: price, maxLength: 6, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(counterText: '', labelText: '₹'))),
          IconButton(tooltip: a.tr('Jodo', 'Add'), icon: const Icon(Icons.add), onPressed: () async {
            if (c.text.trim().isEmpty) return;
            await a.put({'gifts': [...gifts, {'id': hex(randomBytes(6)), 'x': c.text.trim(), 'p': int.tryParse(price.text), 'got': false}]});
            c.clear();
            price.clear();
          }),
        ]),
        const SizedBox(height: 10),
        if (gifts.isNotEmpty) ...[
          Rows([for (final g in gifts) CheckboxListTile(controlAffinity: ListTileControlAffinity.leading, value: g['got'] == true, onChanged: (v) => a.put({'gifts': [for (final x in gifts) x['id'] == g['id'] ? {...x, 'got': v} : x]}), title: Text(g['x']), subtitle: g['p'] == null ? null : Text('₹${g['p']}'), secondary: IconButton(tooltip: a.tr('Hatao', 'Remove'), icon: const Icon(Icons.close), onPressed: () => a.put({'gifts': gifts.where((x) => x['id'] != g['id']).toList()})))]),
          Text(a.tr('Baaki kharcha: ₹${gifts.where((g) => g['got'] != true).fold<int>(0, (n, g) => n + (g['p'] as int? ?? 0))}', 'Still to spend: ₹${gifts.where((g) => g['got'] != true).fold<int>(0, (n, g) => n + (g['p'] as int? ?? 0))}'), style: context.text.bodySmall),
        ],
        Heading(a.tr('Ideas', 'Ideas')),
      ],
      if (ideas.isEmpty) Text(a.tr('Is kharche me abhi koi idea nahi. Doosra chuno.', 'No ideas at this price yet. Try another.')),
      if (ideas.isNotEmpty) Rows([
        for (final i in ideas)
          ListTile(title: Text(i.title.get(a.hindi)), subtitle: Text('${i.body.get(a.hindi)}\n${say(a, costs)[i.cost]}'), leading: Text(i.kind == 'date' ? '💑' : '🎁', style: const TextStyle(fontSize: 22)), trailing: i.kind == 'date'
              ? IconButton(tooltip: a.tr('Din chuno', 'Pick a day'), icon: const Icon(Icons.event_outlined), onPressed: () => _plan(i))
              : IconButton(tooltip: a.tr('List me daalo', 'Add to list'), icon: const Icon(Icons.playlist_add), onPressed: () => a.put({'gifts': [...gifts, {'id': hex(randomBytes(6)), 'x': i.title.get(a.hindi), 'got': false}]}))),
      ]),
    ]);
  }
}

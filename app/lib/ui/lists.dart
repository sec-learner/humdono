import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'reminders_page.dart';

/// Today's medicines with a tick each. Shows nothing when there are none.
class MedsToday extends StatelessWidget {
  const MedsToday({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, meds = a.medsOn(a.today), taken = a.takenOn(a.today);
    if (meds.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Heading(a.tr('Aaj ki dawai', 'Today\'s medicines')),
      Rows([
        for (final m in meds)
          CheckboxListTile(
            value: taken.contains(m['id']), onChanged: (_) => a.tickMed(m['id']),
            title: Text(m['title']),
            subtitle: Text([clock(m['t']), if (m['stock'] != null) AppState.lowStock(m) ? a.tr('sirf ${m['stock']} bachi, nayi le aao', 'only ${m['stock']} left, buy more') : a.tr('${m['stock']} bachi', '${m['stock']} left')].join(', ')),
          ),
      ]),
    ]);
  }
}

class ChoreRow extends StatelessWidget {
  final J c;
  const ChoreRow(this.c, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, days = List<int>.from(c['wds'] ?? const []), done = a.choreDone(c);
    return ListTile(
      leading: a.choreDue(c) ? Checkbox(value: done, onChanged: (_) => a.saveChore({...c, 'done': done ? null : a.today})) : const SizedBox(width: 48),
      title: Text(c['title'], style: done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
      subtitle: days.isEmpty ? null : Text(days.map((d) => weekdayName(d, a.en)).join(', ')),
      trailing: const Icon(Icons.more_horiz), onTap: () => context.sheet(ChoreSheet(old: c)),
    );
  }
}

/// Says it gently when one person owns most of the list.
class ChoreBalance extends StatelessWidget {
  const ChoreBalance({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, all = a.chores, mine = all.where((c) => c['mine'] == true).length, theirs = all.length - mine;
    if (all.length < 4 || (mine - theirs).abs() < 3) return const SizedBox.shrink();
    return Panel(color: context.pal.soft, child: Text(mine > theirs
        ? a.tr('Aapke paas $mine kaam hain, ${a.partner} ke paas $theirs. Ek kaam badal lein?', 'You have $mine chores and ${a.partner} has $theirs. Swap one?')
        : a.tr('${a.partner} ke paas $theirs kaam hain, aapke paas $mine. Ek kaam aap le lo?', '${a.partner} has $theirs chores and you have $mine. Take one?')));
  }
}

class ShoppingList extends StatefulWidget {
  const ShoppingList({super.key});
  @override
  State<ShoppingList> createState() => _ShoppingListState();
}

class _ShoppingListState extends State<ShoppingList> {
  late final c = Draft(context.appNow, 'shop');
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = c.text.trim();
    if (t.isEmpty) return;
    c.clear();
    await context.appNow.saveShared('shop', {'id': hex(randomBytes(6)), 'title': t, 'got': false});
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, items = a.shopping, got = items.where((x) => x['got'] == true).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Heading(a.tr('Bazaar ki list', 'Shopping list'), action: got.isEmpty ? null : TextButton(onPressed: () async {
        for (final x in got) {
          await a.saveShared('shop', {...x, 'gone': true});
        }
      }, child: Text(a.tr('Liye hue hatao', 'Remove bought')))),
      TextField(controller: c, maxLength: 60, onSubmitted: (_) => _add(), decoration: InputDecoration(counterText: '', hintText: a.tr('jaise: atta, doodh, pad', 'e.g. flour, milk, pads'), suffixIcon: IconButton(tooltip: a.tr('Jodo', 'Add'), icon: const Icon(Icons.add), onPressed: _add))),
      const SizedBox(height: 10),
      if (items.isNotEmpty)
        Rows([for (final x in items) CheckboxListTile(controlAffinity: ListTileControlAffinity.leading, value: x['got'] == true, onChanged: (v) => a.saveShared('shop', {...x, 'got': v}), title: Text(x['title'], style: x['got'] == true ? const TextStyle(decoration: TextDecoration.lineThrough) : null))]),
    ]);
  }
}

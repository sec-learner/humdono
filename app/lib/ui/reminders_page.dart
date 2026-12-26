import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/alarms.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import 'day_page.dart';
import 'kit.dart';
import 'labels.dart';
import 'lists.dart';

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key});
  static IconData icon(String t) => switch (t) { 'medicine' => Icons.medication_outlined, 'checkup' => Icons.local_hospital_outlined, 'tiffin' => Icons.lunch_dining_outlined, 'birthday' => Icons.cake_outlined, 'anniversary' => Icons.favorite_outline, _ => Icons.alarm };

  @override
  Widget build(BuildContext context) {
    final a = context.app, rs = a.list('reminders');
    String sub(Map r) {
      if (dateTypes.contains(r['type'])) return a.tr('${shortDate(r['day'])}, har saal. 7 din aur 1 din pehle bhi.', '${shortDate(r['day'])}, every year. Also 7 days and 1 day before.');
      final t = clock(r['t']);
      return switch (r['rep']) {
        'daily' => a.tr('Roz $t', 'Daily $t'),
        'weekly' => '${List<int>.from(r['wds']).map((w) => weekdayName(w, a.en)).join(', ')} $t',
        'monthly' => a.tr('Har mahine ${dateOf(r['day']).day} ko, $t', 'On day ${dateOf(r['day']).day} of every month, $t'),
        _ => '${shortDate(r['day'])}, $t',
      };
    }

    return Body([
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(a.tr('Yaad dilao', 'Reminders'), style: context.text.headlineMedium)),
        FilledButton.icon(onPressed: () => context.go(const ReminderEditor()), icon: const Icon(Icons.add), label: Text(a.tr('Naya', 'New'))),
      ]),
      const SizedBox(height: 12),
      const NotifyHealth(),
      const MedsToday(),
      if (rs.isEmpty)
        Panel(child: Text(a.tr('Dawai, checkup, tiffin, birthday: jo yaad rakhna mushkil hai, wo yahan daal do.', 'Medicine, checkup, tiffin, birthday: put here whatever is hard to remember.')))
      else
        Rows([
          for (final r in rs)
            ListTile(leading: Icon(icon(r['type'])), title: Text(r['title']), subtitle: Text(sub(r)), onTap: () => context.go(ReminderEditor(old: r)), trailing: Switch(value: r['on'] == true, onChanged: (v) => a.put({'reminders': [for (final x in rs) x['id'] == r['id'] ? {...x, 'on': v} : x]}))),
        ]),
      Rows([
        ListTile(leading: const Icon(Icons.work_outline), title: Text(a.tr('${a.partner} ka kaam ka waqt', '${a.partner}\'s work hours')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const PartnerWorkPage())),
        if (a.periodOn) ListTile(leading: const Icon(Icons.badge_outlined), title: Text(a.tr('Mera kaam ka waqt', 'My work hours')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(Builder(builder: (c) => SubPage(c.app.tr('Mera kaam ka waqt', 'My work hours'), const [WorkEditor('work')])))),
      ]),
      Heading(a.tr('Ghar ke kaam', 'Chores'), sub: a.tr('Har kaam ka ek maalik: yaad rakhna bhi usi ka', 'Each chore has one owner, who also remembers it'), action: TextButton(onPressed: () => context.sheet(const ChoreSheet()), child: Text(a.tr('Kaam jodo', 'Add chore')))),
      if (a.chores.isEmpty)
        Panel(child: Text(a.tr('Shuru me sirf 3 kaam likho. Jaise: doodh, bijli ka bill, bachche ka homework.', 'Start with just 3 chores. For example: milk, electricity bill, kids\' homework.')))
      else
        for (final mine in [true, false])
          if (a.chores.any((c) => c['mine'] == mine)) ...[
            Padding(padding: const EdgeInsets.fromLTRB(2, 4, 2, 6), child: Text(mine ? a.tr('Mera zimma', 'Mine') : a.tr('${a.partner} ka zimma', '${a.partner}\'s'), style: TextStyle(fontWeight: FontWeight.w700, color: mine == a.wife ? context.pal.her : context.pal.him))),
            Rows([for (final c in a.chores.where((c) => c['mine'] == mine)) ChoreRow(c)]),
          ],
      const ChoreBalance(),
      const ShoppingList(),
    ]);
  }
}

/// Says so when the phone is blocking reminders, instead of failing silently.
class NotifyHealth extends StatefulWidget {
  const NotifyHealth({super.key});
  @override
  State<NotifyHealth> createState() => _NotifyHealthState();
}

class _NotifyHealthState extends State<NotifyHealth> with WidgetsBindingObserver {
  bool ok = true, exact = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (!mounted) return;
    final a = context.appNow, o = await a.notify.allowed(), e = await a.notify.exactAllowed();
    if (!mounted || (o == ok && e == exact)) return;
    if (e && !exact) a.reschedule().ignore();
    setState(() {
      ok = o;
      exact = e;
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    if (ok && exact) return const SizedBox.shrink();
    return Panel(color: context.pal.soft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(!ok ? a.tr('Notification band hain, isliye koi yaad nahi aayegi.', 'Notifications are off, so no reminder will reach you.') : a.tr('Phone ne theek waqt par yaad dilana band rakha hai. Yaad thodi der se aa sakti hai.', 'Your phone is blocking exact reminders. They may come a little late.')),
      const SizedBox(height: 10),
      Doing(a.tr('Permission do', 'Allow'), () async {
        if (!ok) {
          if (!await a.notify.ask() && context.mounted) context.say(a.tr('Phone ki Settings > Apps > Humdono > Notifications se on karo.', 'Turn it on in phone Settings > Apps > Humdono > Notifications.'));
        } else {
          await a.notify.askExact();
        }
        await check();
      }),
    ]));
  }
}

class ReminderEditor extends StatefulWidget {
  final J? old;
  final String? start; // type to begin with
  const ReminderEditor({super.key, this.old, this.start});
  @override
  State<ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<ReminderEditor> {
  late final title = TextEditingController(text: widget.old?['title'] ?? '');
  late String type = widget.old?['type'] ?? widget.start ?? 'medicine', rep = widget.old?['rep'] ?? (widget.start == null ? 'daily' : 'once');
  late int t = widget.old?['t'] ?? 9 * 60;
  late final stock = TextEditingController(text: widget.old?['stock']?.toString() ?? '');
  late int day = widget.old?['day'] ?? context.appNow.today;
  late Set<int> wds = {...List<int>.from(widget.old?['wds'] ?? [weekdayOf(context.appNow.today)])};
  @override
  void dispose() {
    title.dispose();
    stock.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = context.appNow, isDate = dateTypes.contains(type), name = title.text.trim();
    if (!isDate && rep == 'weekly' && wds.isEmpty) return context.say(a.tr('Kam se kam ek din chuno.', 'Choose at least one day.'));
    if (!isDate && rep == 'once' && !atTime(day, t).isAfter(a.clockNow())) return context.say(a.tr('Ye waqt nikal chuka hai. Aage ka chuno.', 'That time has passed. Pick a later one.'));
    final r = {'id': widget.old?['id'] ?? hex(randomBytes(6)), 'type': type, 'title': name.isEmpty ? say(a, reminderTypes)[type] : name, 't': t, 'rep': isDate ? 'yearly' : rep, 'day': day, 'wds': wds.toList()..sort(), 'on': true, if (type == 'medicine' && int.tryParse(stock.text) != null) 'stock': int.parse(stock.text)};
    await a.put({'reminders': [...a.list('reminders').where((x) => x['id'] != r['id']), r]});
    await a.notify.ask();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, isDate = dateTypes.contains(type), d = dateOf(day);
    return SubPage(widget.old == null ? a.tr('Naya reminder', 'New reminder') : a.tr('Reminder badlo', 'Edit reminder'), [
      Chips<String>(options: say(a, reminderTypes), selected: {type}, onTap: (k) => setState(() => type = k)),
      const SizedBox(height: 16),
      TextField(controller: title, maxLength: 60, decoration: InputDecoration(labelText: a.tr('Kya yaad dilana hai', 'What should we remind you about'), hintText: isDate ? a.tr('${a.partner} ka birthday', '${a.partner}\'s birthday') : a.tr('jaise: ${a.partner} ki BP ki dawai', 'e.g. ${a.partner}\'s BP medicine'))),
      if (!isDate) ...[Chips<String>(options: say(a, repeats), selected: {rep}, onTap: (k) => setState(() => rep = k)), const SizedBox(height: 14)],
      if (!isDate && rep == 'weekly') ...[
        Chips<int>(options: {for (var i = 1; i <= 7; i++) i: weekdayName(i, a.en)}, selected: wds, onTap: (w) => setState(() => wds.contains(w) ? wds.remove(w) : wds.add(w))),
        const SizedBox(height: 14),
      ],
      Rows([
        TimeRow(label: a.tr('Waqt', 'Time'), minutes: t, onChanged: (v) => setState(() => t = v)),
        if (isDate || rep == 'once' || rep == 'monthly')
          ListTile(title: Text(a.tr('Date', 'Date')), trailing: Text(shortDate(day), style: context.text.titleMedium), onTap: () async {
            final x = await showDatePicker(context: context, initialDate: DateTime(d.year, d.month, d.day), firstDate: DateTime(1940), lastDate: DateTime(d.year + 5));
            if (x != null) setState(() => day = dayOf(x));
          }),
      ]),
      if (type == 'medicine') Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: stock, keyboardType: TextInputType.number, maxLength: 4, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: a.tr('Kitni goli bachi hai (zaroori nahi)', 'How many pills are left (optional)'), helperText: a.tr('5 bachne par naya lane ki yaad aayegi', 'We remind you to buy more when 5 are left')))),
      if (rep == 'monthly' && !isDate && d.day > 28) Text(a.tr('Har mahine 28 ko aayega, kyunki kuch mahine chhote hote hain.', 'It will come on the 28th, because some months are short.'), style: context.text.bodySmall),
      if (privateTypes.contains(type) && a.setting('hidePrivate', true)) Text(a.tr('Lock screen par sirf “Ek care reminder hai” dikhega.', 'The lock screen will only say “You have a care reminder”.'), style: context.text.bodySmall),
      const SizedBox(height: 16),
      Doing(a.tr('Save karo', 'Save'), _save),
      if (widget.old != null)
        Center(child: TextButton(style: TextButton.styleFrom(foregroundColor: context.pal.bad), onPressed: () async {
          await a.put({'reminders': a.list('reminders').where((x) => x['id'] != widget.old!['id']).toList()});
          if (context.mounted) Navigator.pop(context);
        }, child: Text(a.tr('Hatao', 'Remove')))),
    ]);
  }
}

class ChoreSheet extends StatefulWidget {
  final J? old;
  const ChoreSheet({super.key, this.old});
  @override
  State<ChoreSheet> createState() => _ChoreSheetState();
}

class _ChoreSheetState extends State<ChoreSheet> {
  late final c = TextEditingController(text: widget.old?['title'] ?? '');
  late bool mine = widget.old?['mine'] ?? true;
  late Set<int> wds = {...List<int>.from(widget.old?['wds'] ?? const [])};
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(controller: c, autofocus: widget.old == null, maxLength: 60, decoration: InputDecoration(labelText: a.tr('Kaam', 'Chore'))),
      Text(a.tr('Iska maalik kaun?', 'Who owns it?'), style: context.text.titleMedium),
      const SizedBox(height: 8),
      Chips<bool>(options: {true: a.tr('Main', 'Me'), false: a.partner}, selected: {mine}, onTap: (v) => setState(() => mine = v)),
      const SizedBox(height: 14),
      Text(a.tr('Kis din? (khaali chhodo to roz)', 'Which days? (leave empty for daily)'), style: context.text.titleMedium),
      const SizedBox(height: 8),
      Chips<int>(options: {for (var i = 1; i <= 7; i++) i: weekdayName(i, a.en)}, selected: wds, onTap: (w) => setState(() => wds.contains(w) ? wds.remove(w) : wds.add(w))),
      const SizedBox(height: 18),
      Doing(a.tr('Save karo', 'Save'), () async {
        if (c.text.trim().isEmpty) return;
        await a.saveChore({'id': widget.old?['id'] ?? hex(randomBytes(6)), 'title': c.text.trim(), 'mine': mine, 'wds': wds.toList()..sort(), 'done': widget.old?['done']});
        if (context.mounted) Navigator.pop(context);
      }),
      if (widget.old != null)
        Center(child: TextButton(style: TextButton.styleFrom(foregroundColor: context.pal.bad), onPressed: () async {
          await a.saveChore({...widget.old!, 'gone': true});
          if (context.mounted) Navigator.pop(context);
        }, child: Text(a.tr('Hatao', 'Remove')))),
    ]);
  }
}

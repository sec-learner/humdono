import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import 'home.dart';
import 'kit.dart';

class DayPage extends StatelessWidget {
  const DayPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Body([
      const SizedBox(height: 8),
      Text(a.tr('Aaj mera din', 'My day today'), style: context.text.headlineMedium),
      const SizedBox(height: 6),
      Text(a.shares('day') && a.paired ? a.tr('${a.partner} ko dikhta hai', '${a.partner} can see this') : a.tr('Sirf aapko dikhta hai', 'Only you can see this'), style: context.text.bodySmall),
      const SizedBox(height: 10),
      const DayMoodChips(),
      const SizedBox(height: 14),
      Heading(a.tr('Mera kaam ka waqt', 'My work hours'), sub: a.tr('Ek baar set karo. Badle tabhi chhedo.', 'Set it once. Touch it only when it changes.')),
      const WorkEditor('work'),
    ]);
  }
}

const _defaultWork = {'days': [1, 2, 3, 4, 5, 6], 'start': 600, 'end': 1140, 'leave': 540, 'before': 15, 'off': <int>[], 'remind': true};

/// Edits my own hours ('work') or the ones I keep for my partner ('pwork').
class WorkEditor extends StatelessWidget {
  final String doc;
  const WorkEditor(this.doc, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, w = a.map(doc), mine = doc == 'work';
    if (w.isEmpty) return Doing(a.tr('Waqt set karo', 'Set hours'), () => a.put({doc: _defaultWork}));
    void set(String k, dynamic v) => a.put({doc: {...w, k: v}});
    final days = {...List<int>.from(w['days'])}, off = [for (final d in w['off'] as List) if (d >= a.today) d as int];
    void toggleOff(int d) => set('off', off.contains(d) ? (off..remove(d)) : [...off, d]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Chips<int>(options: {for (var i = 1; i <= 7; i++) i: weekdayName(i, a.en)}, selected: days, onTap: (d) {
        days.contains(d) ? days.remove(d) : days.add(d);
        set('days', days.toList()..sort());
      }),
      const SizedBox(height: 12),
      Rows([
        TimeRow(label: a.tr('Ghar se nikalna', 'Leave home'), minutes: w['leave'], onChanged: (v) => set('leave', v)),
        TimeRow(label: a.tr('Shift shuru', 'Shift starts'), minutes: w['start'], onChanged: (v) => set('start', v)),
        TimeRow(label: a.tr('Shift khatam', 'Shift ends'), minutes: w['end'], onChanged: (v) => set('end', v)),
        SwitchListTile(
          title: Text(mine ? a.tr('Nikalne se 15 minute pehle yaad', 'Remind me 15 minutes before I leave') : a.tr('Mujhe unke nikalne se 15 minute pehle yaad', 'Remind me 15 minutes before they leave')),
          value: mine ? w['remind'] == true : a.setting('remindPartnerLeave', false),
          onChanged: (v) => mine ? set('remind', v) : a.set('remindPartnerLeave', v),
        ),
      ]),
      if (mine) ...[
        Rows([SwitchListTile(title: Text(a.tr('Shift khatam hone par yaad: partner ko bata do', 'When my shift ends, remind me to tell my partner')), value: w['tellHome'] == true, onChanged: (v) => set('tellHome', v))]),
      ],
      Text(a.tr('Chhutti', 'Days off'), style: context.text.titleMedium),
      const SizedBox(height: 8),
      Chips<int>(
        options: {a.today: a.tr('Aaj', 'Today'), a.today + 1: a.tr('Kal', 'Tomorrow'), for (final d in off) if (d > a.today + 1) d: shortDate(d), -1: a.tr('Aur date', 'Another date')},
        selected: off.toSet(),
        onTap: (d) async {
          if (d != -1) return toggleOff(d);
          final t = dateOf(a.today), x = await showDatePicker(context: context, firstDate: DateTime(t.year, t.month, t.day), lastDate: DateTime(t.year + 1, t.month, t.day), initialDate: DateTime(t.year, t.month, t.day));
          if (x != null && !off.contains(dayOf(x))) toggleOff(dayOf(x));
        },
      ),
    ]);
  }
}

class PartnerWorkPage extends StatelessWidget {
  const PartnerWorkPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    final shared = a.peer['work'] != null;
    return SubPage(a.tr('${a.partner} ka kaam ka waqt', '${a.partner}\'s work hours'), [
      Text(shared ? a.tr('${a.partner} apna waqt khud share karte hain, isliye wahi dikhega.', '${a.partner} shares their own hours, so you see those.') : a.tr('Aap khud bhi likh sakte ho. Unhone share kiya to unka wala dikhega.', 'You can also fill this in yourself. If they share theirs, you will see that instead.')),
      const SizedBox(height: 16),
      if (shared)
        Rows([SwitchListTile(title: Text(a.tr('Mujhe unke nikalne se pehle yaad', 'Remind me before they leave')), value: a.setting('remindPartnerLeave', false), onChanged: (v) => a.set('remindPartnerLeave', v))])
      else
        const WorkEditor('pwork'),
    ]);
  }
}

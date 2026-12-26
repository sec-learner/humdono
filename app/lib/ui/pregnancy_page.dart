import 'package:material_ui/material_ui.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import '../core/insights.dart';
import 'kit.dart';
import 'premium_page.dart';
import 'reminders_page.dart';
import 'us_page.dart' show TextPage;

Future<void> pickDue(BuildContext context) async {
  final a = context.appNow, t = dateOf(a.today), d = DateTime(t.year, t.month, t.day);
  final x = await showDatePicker(context: context, helpText: a.tr('Doctor ki batayi due date', 'Due date given by your doctor'), initialDate: a.due == null ? d.add(const Duration(days: 180)) : DateTime(dateOf(a.due!).year, dateOf(a.due!).month, dateOf(a.due!).day), firstDate: d.subtract(const Duration(days: 14)), lastDate: d.add(const Duration(days: 280)));
  if (x != null) await a.put({'preg': {...a.map('preg'), 'due': dayOf(x)}});
}

/// Stops at once and asks nothing. The reason is nobody's business.
Future<void> stopPregnancy(BuildContext context) async {
  final a = context.appNow;
  if (await context.sure(a.tr('Pregnancy mode band karein?', 'Turn off pregnancy mode?'), a.tr('Hafte dikhna band ho jayenge aur partner ko bhi nahi dikhenge. Period log pehle jaisa mil jayega.', 'The weeks will stop showing, for your partner too. Your period log comes back as it was.'), a.tr('Band karo', 'Turn off'))) {
    await a.put({'preg': null, 'share': {...a.map('share'), 'preg': false}});
  }
}

class PregnancyPage extends StatefulWidget {
  const PregnancyPage({super.key});
  @override
  State<PregnancyPage> createState() => _PregnancyPageState();
}

class _PregnancyPageState extends State<PregnancyPage> {
  final c = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, due = a.due;
    if (due == null) return const SizedBox.shrink();
    final p = pregnancy(due, a.today), qs = [for (final q in a.map('preg')['ask'] as List? ?? const []) (q as Map).cast<String, dynamic>()];
    void setQs(List v) => a.put({'preg': {...a.map('preg'), 'ask': v}});
    final guide = a.content.lessons.where((l) => l.id == 'g-preg').firstOrNull;
    return Body([
      const SizedBox(height: 8),
      Text(a.tr('Hafta ${p.week}, din ${p.day}', 'Week ${p.week}, day ${p.day}'), style: context.text.headlineMedium),
      const SizedBox(height: 6),
      Text(p.left >= 0 ? a.tr('Due date ${shortDate(due)}, lagbhag ${p.left} din baaki. Bachche apni date khud chunte hain.', 'Due date ${shortDate(due)}, about ${p.left} days to go. Babies pick their own date.') : a.tr('Due date nikal chuki hai. Doctor ke sampark me raho.', 'The due date has passed. Stay in touch with your doctor.')),
      const SizedBox(height: 14),
      Semantics(label: a.tr('40 me se ${p.week} hafte', '${p.week} of 40 weeks'), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(minHeight: 14, value: (p.week / 40).clamp(0, 1), color: context.pal.her, backgroundColor: context.pal.soft))),
      const SizedBox(height: 16),
      Doing(a.tr('Checkup ki date jodo', 'Add checkup date'), () async => context.go(const ReminderEditor(start: 'checkup')).ignore()),
      Heading(a.tr('Doctor se poochhna hai', 'Questions for the doctor'), sub: a.tr('Sirf aapke phone par', 'Only on your phone')),
      TextField(controller: c, maxLength: 120, decoration: InputDecoration(counterText: '', hintText: a.tr('Jo yaad aaye, likh do', 'Write it down when you think of it'), suffixIcon: IconButton(tooltip: a.tr('Jodo', 'Add'), icon: const Icon(Icons.add), onPressed: () {
        if (c.text.trim().isEmpty) return;
        setQs([...qs, {'id': hex(randomBytes(4)), 'x': c.text.trim(), 'ok': false}]);
        c.clear();
      }))),
      const SizedBox(height: 10),
      if (qs.isNotEmpty) Rows([for (final q in qs) CheckboxListTile(controlAffinity: ListTileControlAffinity.leading, value: q['ok'] == true, onChanged: (v) => setQs([for (final x in qs) x['id'] == q['id'] ? {...x, 'ok': v} : x]), title: Text(q['x']), secondary: IconButton(tooltip: a.tr('Hatao', 'Remove'), icon: const Icon(Icons.close), onPressed: () => setQs(qs.where((x) => x['id'] != q['id']).toList())))]),
      Panel(color: context.pal.soft, child: Text(a.tr('Khoon aana, tez pet ya sar dard, dhundhla dikhna, paani aana ya bachche ki halchal kam lagna: intezaar mat karo, turant doctor ya hospital se baat karo.', 'Bleeding, strong stomach pain or headache, blurred vision, leaking water, or the baby moving less: do not wait. Call your doctor or hospital right away.'))),
      if (guide != null) Rows([ListTile(title: Text(guide.title.get(a.hindi)), trailing: Icon(a.premium ? Icons.chevron_right : Icons.lock_outline), onTap: () => context.go(a.premium ? TextPage(guide.title, guide.body, health: true) : const PremiumPage()))]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: () => pickDue(context), child: Text(a.tr('Date badlo', 'Change date'))),
        TextButton(onPressed: () => stopPregnancy(context), child: Text(a.tr('Band karo', 'Turn off'))),
      ]),
    ]);
  }
}

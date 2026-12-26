import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import '../core/cycle.dart';
import 'cycle_page.dart' show NoteSheet;
import 'kit.dart';
import 'labels.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime m = () {
    final t = dateOf(context.appNow.today);
    return DateTime.utc(t.year, t.month);
  }();

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, c = a.cycle, first = dayOf(m), n = DateTime.utc(m.year, m.month + 1, 0).day, lead = m.weekday - 1;
    void move(int by) => setState(() => m = DateTime.utc(m.year, m.month + by));
    return SubPage(a.tr('Calendar', 'Calendar'), [
      Row(children: [
        IconButton(tooltip: a.tr('Pichhla mahina', 'Previous month'), onPressed: () => move(-1), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text('${shortDate(first).split(' ').last} ${m.year}', textAlign: TextAlign.center, style: context.text.titleLarge)),
        IconButton(tooltip: a.tr('Agla mahina', 'Next month'), onPressed: first > a.today + 40 ? null : () => move(1), icon: const Icon(Icons.chevron_right)),
      ]),
      Row(children: [for (var i = 1; i <= 7; i++) Expanded(child: Text(weekdayName(i, a.en).characters.take(3).toString(), textAlign: TextAlign.center, style: context.text.bodySmall))]),
      GridView.count(
        crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          for (var i = 0; i < lead; i++) const SizedBox(),
          for (var d = first; d < first + n; d++)
            () {
              final bleed = a.periodOnDay(d) != null, soon = c != null && !c.late && d >= c.from && d <= c.to && d > a.today, log = a.dayLog(d);
              final has = (log['sym'] as List? ?? const []).isNotEmpty || (log['note'] as String? ?? '').isNotEmpty || log['flow'] != null;
              return Semantics(
                button: d <= a.today, excludeSemantics: true,
                label: '${shortDate(d)}${bleed ? ', ${a.tr('period', 'period')}' : ''}${soon ? ', ${a.tr('period aa sakta hai', 'period may start')}' : ''}${has ? ', ${a.tr('kuch likha hai', 'something logged')}' : ''}',
                child: Padding(padding: const EdgeInsets.all(2), child: InkWell(
                  borderRadius: BorderRadius.circular(12), onTap: d > a.today ? null : () => context.sheet(DaySheet(d)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: bleed ? p.her : soon ? p.her.withValues(alpha: .25) : null, border: d == a.today ? Border.all(color: p.haldi, width: 2) : null),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('${dateOf(d).day}', style: TextStyle(color: bleed ? p.card : d > a.today && !soon ? p.mut : p.ink, fontWeight: d == a.today ? FontWeight.w700 : null)),
                      Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: has ? (bleed ? p.card : p.haldi) : Colors.transparent)),
                    ])),
                  ),
                )),
              );
            }(),
        ],
      ),
      Wrap(spacing: 16, runSpacing: 6, children: [
        for (final (col, t) in [(p.her, a.tr('Period', 'Period')), (p.her.withValues(alpha: .25), a.tr('Andaza', 'Estimate')), (p.haldi, a.tr('Kuch likha hai', 'Something logged'))])
          Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 12, height: 12, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(4))), const SizedBox(width: 6), Text(t, style: context.text.bodySmall)]),
      ]),
      const SizedBox(height: 12),
      Text(a.tr('Kisi din par tap karke symptoms, note ya period likho.', 'Tap a day to log symptoms, a note or a period.'), style: context.text.bodySmall),
    ]);
  }
}

class DaySheet extends StatelessWidget {
  final int day;
  const DaySheet(this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, log = a.dayLog(day), sym = {...List<String>.from(log['sym'] ?? const [])}, inside = a.periodOnDay(day);
    final note = log['note'] as String? ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${weekdayName(weekdayOf(day), a.en)}, ${shortDate(day)}', style: context.text.titleLarge),
      const SizedBox(height: 12),
      Chips<String>(options: say(a, symptoms), selected: sym, onTap: (k) {
        sym.contains(k) ? sym.remove(k) : sym.add(k);
        a.logDay(day, {'sym': sym.toList()});
      }),
      if (inside != null) ...[Heading(a.tr('Flow', 'Flow')), Chips<String>(options: say(a, flows), selected: {?log['flow'] as String?}, onTap: (k) => a.logDay(day, {'flow': log['flow'] == k ? null : k}))],
      const SizedBox(height: 10),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.lock_outline), title: Text(note.isEmpty ? a.tr('Niji note likho', 'Write a private note') : note), onTap: () => context.sheet(NoteSheet(day))),
      if (inside == null && periodClash(a.periods, day, a.today) == null)
        Doing(a.tr('Period is din shuru hua', 'Period started this day'), quiet: true, () async => a.startPeriod(day).ignore()),
      if (inside != null && inside == a.periods.first && inside.end != day) Doing(a.tr('Period is din khatam hua', 'Period ended this day'), quiet: true, () => a.endPeriod(day)),
    ]);
  }
}

class InsightsPage extends StatelessWidget {
  const InsightsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, gaps = cycleGaps(a.periods).reversed.take(6).toList().reversed.toList(), i = a.pattern;
    Widget part(String title, Map<String, int> m) {
      final e = m.entries.toList()..sort((x, y) => y.value - x.value);
      return e.isEmpty ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Heading(title),
        Rows([for (final x in e.take(5)) ListTile(title: Text(say(a, symptoms)[x.key] ?? x.key), trailing: Text(a.tr('${i.cycles} me se ${x.value} baar', '${x.value} of ${i.cycles} times'), style: context.text.bodySmall))]),
      ]);
    }

    return SubPage(a.tr('Mera pattern', 'My pattern'), [
      Text(a.tr('Cycle kitne din ka raha', 'Length of each cycle'), style: context.text.titleMedium),
      const SizedBox(height: 10),
      if (gaps.isEmpty)
        Text(a.tr('Do period likhne ke baad yahan dikhega.', 'This appears after you log two periods.'))
      else
        Panel(child: Column(children: [
          for (final g in gaps)
            Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: g / 60, child: Container(height: 16, decoration: BoxDecoration(color: context.pal.her, borderRadius: const BorderRadius.horizontal(right: Radius.circular(4))))))),
              const SizedBox(width: 10),
              Text(a.tr('$g din', '$g days')),
            ])),
        ])),
      part(a.tr('Period se pehle ke 5 din', '5 days before a period'), i.before),
      part(a.tr('Period ke dauraan', 'During a period'), i.during),
      if (i.cycles == 0) Text(a.tr('Symptoms likhte rahoge to yahan dikhega ki kaun si cheez baar baar hoti hai.', 'Keep logging symptoms and you will see here which ones come back.')),
      const SizedBox(height: 8),
      Text(a.tr('Ye sirf aapke likhe hue ki ginti hai, koi jaanch nahi. Kuch pareshan kare to doctor ko dikhao.', 'This only counts what you logged. It is not a diagnosis. If something worries you, see a doctor.'), style: context.text.bodySmall),
    ]);
  }
}

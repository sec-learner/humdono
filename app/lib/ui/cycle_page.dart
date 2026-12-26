import 'package:material_ui/material_ui.dart';
import '../core/cycle.dart';
import '../core/dates.dart';
import 'calendar_page.dart';
import 'kit.dart';
import 'labels.dart';
import 'report.dart';

class CyclePage extends StatelessWidget {
  const CyclePage({super.key});

  Future<int?> _pick(BuildContext context, {int? first}) async {
    final a = context.appNow, t = dateOf(a.today);
    final d = await showDatePicker(context: context, initialDate: DateTime(t.year, t.month, t.day), firstDate: first == null ? DateTime(t.year - 2) : DateTime(dateOf(first).year, dateOf(first).month, dateOf(first).day), lastDate: DateTime(t.year, t.month, t.day));
    return d == null ? null : dayOf(d);
  }

  Future<void> _start(BuildContext context, int day) async {
    final a = context.appNow, clash = await a.startPeriod(day);
    if (clash != null && context.mounted) context.say(a.tr('Is date ke paas pehle se ek period likha hai. Use neeche se hata kar dobara likho.', 'A period is already logged close to this date. Remove it below, then log it again.'));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, c = a.cycle, log = a.dayLog(a.today), ps = a.periods;
    final ph = c?.phase == null ? null : a.content.phases[c!.phase];
    final open = ps.isNotEmpty && ps.first.end == null && a.today - ps.first.start < 12;
    final sym = {...List<String>.from(log['sym'] ?? const [])};
    return Body([
      const SizedBox(height: 8),
      if (c == null) ...[
        Text(a.tr('Pichhla period kab shuru hua tha?', 'When did your last period start?'), style: context.text.headlineMedium),
        const SizedBox(height: 6),
        Text(a.tr('Ek date se bhi andaza shuru ho jaata hai. Teen baar likhne ke baad behtar hota hai.', 'One date is enough to start. It gets better after three.')),
      ] else ...[
        Text(c.late ? a.tr('Is baar thoda alag chal raha hai', 'A bit different this time') : ph!.name.get(a.hindi), style: context.text.headlineMedium),
        const SizedBox(height: 6),
        Text(c.late ? a.tr('Andaze ki range nikal gayi. Der hone ki kai wajah ho sakti hain. Chinta ho to doctor se poochho.', 'The estimated range has passed. There can be many reasons for a late period. If you are worried, ask a doctor.') : ph!.her.get(a.hindi)),
        const SizedBox(height: 16),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.tr('Agla period', 'Next period'), style: context.text.bodySmall),
          Text(rangeText(c.from, c.to, a.en), style: context.text.titleLarge),
          const SizedBox(height: 12),
          Semantics(label: a.tr('Cycle ka din ${c.day}', 'Cycle day ${c.day}'), child: SizedBox(height: 44, width: double.infinity, child: CustomPaint(painter: _Ribbon(c, a.today, context.pal)))),
          const SizedBox(height: 8),
          Text(c.sure ? a.tr('Din ${c.day}. Aapka cycle aam taur par ${c.length} din ka hai.', 'Day ${c.day}. Your cycle is usually ${c.length} days.') : a.tr('Din ${c.day}. Abhi ye kachcha andaza hai, har baar likhne se sudhrega.', 'Day ${c.day}. This is a rough estimate and improves each time you log.'), style: context.text.bodySmall),
        ])),
      ],
      const SizedBox(height: 8),
      if (open)
        Doing(a.tr('Period aaj khatam hua', 'Period ended today'), () => a.endPeriod(a.today))
      else
        Doing(a.tr('Period aaj shuru hua', 'Period started today'), () => _start(context, a.today)),
      const SizedBox(height: 10),
      if (c != null) Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => context.go(const CalendarPage()), icon: const Icon(Icons.calendar_month_outlined), label: Text(a.tr('Calendar', 'Calendar')))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: () => context.go(const InsightsPage()), icon: const Icon(Icons.insights), label: Text(a.tr('Pattern', 'Pattern')))),
      ]),
      Center(child: TextButton(
          onPressed: () async {
            final d = await _pick(context, first: open ? ps.first.start : null);
            if (d == null || !context.mounted) return;
            open ? await a.endPeriod(d) : await _start(context, d);
          },
          child: Text(a.tr('Kisi aur din ki date likho', 'Log another date')))),
      Heading(a.tr('Aaj kaisa lag raha hai', 'How do you feel today'), sub: a.shares('symptoms') && a.paired ? a.tr('Symptoms ${a.partner} ko dikhte hain', '${a.partner} can see your symptoms') : a.tr('Sirf aapko dikhta hai', 'Only you can see this')),
      Chips<String>(options: say(a, symptoms), selected: sym, onTap: (k) {
        sym.contains(k) ? sym.remove(k) : sym.add(k);
        a.logDay(a.today, {'sym': sym.toList()});
      }),
      if (c?.bleeding == true) ...[
        Heading(a.tr('Flow', 'Flow')),
        Chips<String>(options: say(a, flows), selected: {?log['flow'] as String?}, onTap: (k) => a.logDay(a.today, {'flow': log['flow'] == k ? null : k})),
      ],
      const SizedBox(height: 14),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.lock_outline), title: Text(log['note'] == null || log['note'] == '' ? a.tr('Niji note likho', 'Write a private note') : log['note'], maxLines: 2, overflow: TextOverflow.ellipsis), subtitle: Text(a.tr('Kabhi share nahi hota', 'Never shared')), onTap: () => context.sheet(NoteSheet(a.today))),
      if (ps.isNotEmpty) ...[
        Heading(a.tr('Pichhle period', 'Past periods'), action: TextButton(onPressed: () => context.go(const ReportPage()), child: Text(a.tr('Doctor report', 'Doctor report')))),
        Rows([
          for (final (i, x) in ps.take(12).indexed)
            ListTile(
              title: Text(x.end == null ? '${shortDate(x.start)} ${a.tr('se', 'onwards')}' : rangeText(x.start, x.end!, a.en)),
              subtitle: i + 1 < ps.length ? Text(a.tr('Pichhle se ${x.start - ps[i + 1].start} din baad', '${x.start - ps[i + 1].start} days after the one before')) : null,
              trailing: IconButton(tooltip: a.tr('Hatao', 'Remove'), icon: const Icon(Icons.delete_outline), onPressed: () async {
                if (await context.sure(a.tr('Ye period hata dein?', 'Remove this period?'), shortDate(x.start), a.tr('Hatao', 'Remove'))) await a.removePeriod(x);
              }),
            ),
        ]),
      ],
      const SizedBox(height: 8),
      Text(a.tr('Ye sirf andaza hai. Pregnancy rokne ya jaanchne ke liye iska istemal mat karo.', 'This is only an estimate. Do not use it to prevent or confirm a pregnancy.'), style: context.text.bodySmall),
    ]);
  }
}

/// The cycle as a strip of days, with the next period as a soft band.
class _Ribbon extends CustomPainter {
  final CycleInfo c;
  final int today;
  final Pal p;
  _Ribbon(this.c, this.today, this.p);
  @override
  void paint(Canvas canvas, Size s) {
    final end = (today > c.to ? today : c.to) + 1, n = end - c.lastStart, w = s.width / n;
    void band(int from, int to, Color col) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB((from - c.lastStart) * w, 12, (to - c.lastStart + 1) * w, 32), const Radius.circular(10)), Paint()..color = col);
    band(c.lastStart, end - 1, p.soft);
    band(c.lastStart, c.lastStart + 4, p.her);
    band(c.from, c.to, p.her.withValues(alpha: .38));
    final x = (today - c.lastStart + .5) * w;
    canvas.drawLine(Offset(x, 4), Offset(x, 40), Paint()..color = p.ink..strokeWidth = 3..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_Ribbon o) => o.c != c || o.today != today || o.p != p;
}

class NoteSheet extends StatefulWidget {
  final int day;
  const NoteSheet(this.day, {super.key});
  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final c = TextEditingController(text: context.appNow.dayLog(widget.day)['note'] ?? '');
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(children: [
      TextField(controller: c, autofocus: true, minLines: 4, maxLines: 8, maxLength: 1000, decoration: InputDecoration(labelText: a.tr('Niji note', 'Private note'))),
      Doing(a.tr('Save karo', 'Save'), () async {
        await a.logDay(widget.day, {'note': c.text.trim()});
        if (context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}

import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import 'kit.dart';

/// One question a day for both. The partner's answer opens only after yours,
/// so nobody just copies or skips.
class QuestionCard extends StatefulWidget {
  const QuestionCard({super.key});
  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  late final c = Draft(context.appNow, 'question${context.appNow.today}');
  late bool edit = c.text.isNotEmpty, fresh = false;
  @override
  void initState() {
    super.initState();
    edit;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, q = a.question, p = context.pal;
    if (q == null) return const SizedBox.shrink();
    final mine = a.answerOn(a.today), theirs = a.peerAnswerOn(a.today);
    Widget line(Color col, String who, String x) => Padding(padding: const EdgeInsets.only(top: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 10, height: 10, margin: const EdgeInsets.only(top: 7, right: 10), decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          Expanded(child: Text('$who: $x')),
        ]));
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Aaj ka sawaal', 'Today\'s question'), style: context.text.bodySmall),
      Text(q.text.get(a.hindi), style: context.text.titleMedium),
      if (mine != null) line(a.wife ? p.her : p.him, a.tr('Aap', 'You'), mine['x']),
      if (theirs != null && mine != null) line(a.wife ? p.him : p.her, a.partner, theirs['q'] == q.id ? theirs['x'] : '${theirs['t']} ${theirs['x']}'),
      if (theirs != null && mine == null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(a.tr('${a.partner} ne jawab de diya hai. Aapke jawab ke baad khulega.', '${a.partner} has answered. It opens after you answer.'), style: context.text.bodySmall)),
      if (mine == null && edit) ...[
        const SizedBox(height: 10),
        TextField(controller: c, autofocus: fresh, maxLength: 200, maxLines: null, decoration: InputDecoration(labelText: a.tr('Aapka jawab', 'Your answer'), helperText: a.paired ? a.tr('${a.partner} ko dikhega', '${a.partner} will see this') : a.tr('Jab tak jude nahi, sirf aapko dikhega', 'Only you see this until you connect'))),
        Doing(a.tr('Jawab do', 'Send answer'), () async {
          final x = c.text.trim();
          if (x.isEmpty) return;
          await a.answer(x);
          c.clear();
        }),
      ] else if (mine == null)
        Align(alignment: Alignment.centerLeft, child: TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => setState(() => edit = fresh = true), child: Text(a.tr('Jawab likho', 'Write an answer')))),
    ]));
  }
}

class AnswersPage extends StatelessWidget {
  const AnswersPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, days = a.map('answers').keys.map(int.parse).toList()..sort((x, y) => y - x);
    return SubPage(a.tr('Sawaal jawab', 'Questions and answers'), [
      if (days.isEmpty) Text(a.tr('Roz “Aaj” page par ek sawaal aata hai. Jawab yahan jama hote rahenge.', 'A new question comes on the “Today” page every day. Your answers collect here.')),
      for (final d in days)
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(shortDate(d), style: context.text.bodySmall),
          Text(a.answerOn(d)!['t'], style: context.text.titleMedium),
          const SizedBox(height: 6),
          Text('${a.tr('Aap', 'You')}: ${a.answerOn(d)!['x']}'),
          if (a.peerAnswerOn(d) case final p?) Text('${a.partner}: ${p['x']}'),
        ])),
    ]);
  }
}

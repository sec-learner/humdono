import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import 'kit.dart';

class MonthPage extends StatefulWidget {
  const MonthPage({super.key});
  @override
  State<MonthPage> createState() => _MonthPageState();
}

class _MonthPageState extends State<MonthPage> {
  bool last = false;
  @override
  Widget build(BuildContext context) {
    final a = context.app, m = last ? a.lastMonth : dateOf(a.today), r = a.monthOf(m);
    Widget n(int v, String l) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$v', style: context.text.headlineMedium), Text(l, style: context.text.bodySmall)]));
    return SubPage(a.tr('Mahine ka hisaab', 'Your month'), [
      Chips<bool>(options: {false: a.tr('Is mahine', 'This month'), true: a.tr('Pichhle mahine', 'Last month')}, selected: {last}, onTap: (v) => setState(() => last = v)),
      const SizedBox(height: 16),
      Panel(child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [n(r.tasks, a.tr('care kaam kiye', 'caring things done')), n(r.answers, a.tr('sawaalon ke jawab', 'questions answered'))]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [n(r.thanksOut, a.tr('baar Thank you kaha', 'thank yous said')), n(r.thanksIn, a.tr('baar Thank you mila', 'thank yous received'))]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [n(r.loveOut, a.tr('pyar ke message bheje', 'love messages sent')), n(r.loveIn, a.tr('pyar ke message mile', 'love messages received'))]),
      ])),
      if (r.top != null) Panel(color: context.pal.soft, child: Text(a.tr('Sabse zyada kiya: ${r.top}', 'You did this most: ${r.top}'))),
      Text(r.tasks == 0 ? a.tr('Abhi khaali hai. Aaj ek kaam se shuru ho jayega.', 'Nothing here yet. One small thing today will start it.') : a.tr('Ye mukabla nahi hai. Bas yaad rakhne ke liye ki chhoti baatein judti jaati hain.', 'This is not a contest. It just shows how small things add up.')),
    ]);
  }
}

/// Four seconds in, six out. A longer breath out is the calming part.
class BreathPage extends StatefulWidget {
  const BreathPage({super.key});
  @override
  State<BreathPage> createState() => _BreathPageState();
}

class _BreathPageState extends State<BreathPage> {
  Timer? t;
  int s = -1;
  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _start() {
    t?.cancel();
    setState(() => s = 0);
    t = Timer.periodic(const Duration(seconds: 1), (x) {
      if (s >= 59) x.cancel();
      setState(() => s++);
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, on = s >= 0 && s < 60, inn = on && s % 10 < 4;
    return SubPage(a.tr('1 minute saans', '1 minute to breathe'), [
      const SizedBox(height: 20),
      SizedBox(height: 260, child: Center(child: AnimatedContainer(
        duration: Duration(seconds: inn ? 4 : on ? 6 : 1), curve: Curves.easeInOut,
        width: inn ? 240 : 130, height: inn ? 240 : 130, decoration: BoxDecoration(shape: BoxShape.circle, color: context.pal.him.withValues(alpha: .25), border: Border.all(color: context.pal.him, width: 3)),
      ))),
      const SizedBox(height: 16),
      Text(s < 0 ? a.tr('Aaram se baitho', 'Sit comfortably') : !on ? a.tr('Ho gaya. Kaisa lag raha hai?', 'Done. How do you feel?') : inn ? a.tr('Saans andar', 'Breathe in') : a.tr('Dheere se bahar', 'Slowly out'), textAlign: TextAlign.center, style: context.text.headlineMedium),
      const SizedBox(height: 20),
      if (!on) Doing(s < 0 ? a.tr('Shuru karo', 'Start') : a.tr('Ek baar aur', 'Once more'), () async => _start()),
      const SizedBox(height: 14),
      Text(a.tr('Udaasi ya ghabrahat baar baar ho to akele mat jhelo. Tele-MANAS ka free number 14416 hai, 24 ghante.', 'If you often feel low or anxious, don\'t carry it alone. Tele-MANAS is free, 24 hours a day: 14416.'), textAlign: TextAlign.center, style: context.text.bodySmall),
    ]);
  }
}

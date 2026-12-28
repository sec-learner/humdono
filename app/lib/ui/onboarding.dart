import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import 'backup_page.dart';
import '../app_state.dart';
import 'kit.dart';
import 'settings_page.dart' show EmailField, badEmail;

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int step = 0;
  final me = TextEditingController(), them = TextEditingController(), mail = TextEditingController();
  bool? wife, married;
  bool adult = false, periodOn = true;
  int? last;
  int length = 28, every = 1, at = 19 * 60;
  @override
  void dispose() {
    me.dispose();
    them.dispose();
    mail.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final a = context.appNow;
    if (every > 0 || a.map('link').isNotEmpty) await a.notify.ask();
    final m = mail.text.trim();
    if (m.isNotEmpty) await a.setEmail(m, later: true);
    await a.put({
      'settings': {...a.map('settings'), 'periodOn': periodOn, 'usualLen': length, 'nudgeEvery': every, 'nudgeAt': at},
      if (wife! && periodOn && last != null) 'periods': [{'s': last}],
      'profile': {'name': me.text.trim(), 'partner': them.text.trim(), 'gender': wife! ? 'f' : 'm', 'mode': wife! ? 'wife' : 'husband', 'married': married},
    });
    a.greet().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, h = context.text.headlineMedium;
    final steps = [
      [
        const SizedBox(height: 40),
        const Align(alignment: Alignment.centerLeft, child: Mark(size: 92)),
        const SizedBox(height: 28),
        Text(a.tr('Roz ek chhota kaam, ek dusre ke liye.', 'One small thing every day, for each other.'), style: h!.copyWith(fontSize: 34)),
        const SizedBox(height: 12),
        Text(a.tr('Aapka data aapke phone par rehta hai. Phone number nahi chahiye.', 'Your data stays on your phone. No phone number needed.'), style: context.text.bodyLarge),
        const SizedBox(height: 24),
        Chips<String>(options: const {'en': 'English', 'hg': 'Hinglish'}, selected: {a.en ? 'en' : 'hg'}, onTap: (k) => a.set('lang', k)),
        if (a.map('link').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Text(a.tr('Aapke partner ka nyota mil gaya. Do minute me jud jaoge.', 'Your partner\'s invitation is here. You will be connected in two minutes.'), style: context.text.titleMedium)),
        const SizedBox(height: 24),
        Doing(a.tr('Naya hoon, shuru karo', 'I\'m new, start'), () async => setState(() => step = 1)),
        const SizedBox(height: 10),
        Doing(a.server.on ? a.tr('Mera login hai', 'I have a login') : a.tr('Mere paas purana backup hai', 'I have an old backup'), quiet: true, () async => context.go(a.server.on ? const LoginPage() : const RestorePage()).ignore()),
      ],
      [
        Text(a.tr('Aap kaun ho?', 'Who are you?'), style: h),
        const SizedBox(height: 14),
        Chips<bool>(options: {true: a.tr('Mahila', 'Woman'), false: a.tr('Purush', 'Man')}, selected: {?wife}, onTap: (v) => setState(() => wife = v)),
        Heading(a.tr('Rishta', 'Relationship')),
        Chips<bool>(options: {true: a.tr('Shaadi-shuda', 'Married'), false: a.tr('Girlfriend / boyfriend', 'Girlfriend / boyfriend')}, selected: {?married}, onTap: (v) => setState(() => married = v)),
        const SizedBox(height: 18),
        TextField(controller: me, maxLength: 24, decoration: InputDecoration(labelText: a.tr('Aapka naam', 'Your name'))),
        TextField(controller: them, maxLength: 24, decoration: InputDecoration(labelText: a.tr('Partner ka naam', 'Your partner\'s name'))),
        if (a.server.on) Padding(padding: const EdgeInsets.only(bottom: 10), child: EmailField(mail)),
        CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: adult, onChanged: (v) => setState(() => adult = v!), title: Text(a.tr('Meri umar 18 ya usse zyada hai', 'I am 18 or older'))),
        const SizedBox(height: 8),
        Doing(a.tr('Aage', 'Next'), wife != null && married != null && adult ? () async {
          final m = mail.text.trim();
          if (m.isNotEmpty && !AppState.goodEmail(m)) return context.say(badEmail(a));
          setState(() => step = wife! ? 2 : 3);
        } : null),
      ],
      [
        Text(a.tr('Period ka andaza chahiye?', 'Do you want period estimates?'), style: h),
        const SizedBox(height: 6),
        Text(a.tr('Zaroori nahi hai. Baad me Settings se on ya off kar sakti ho.', 'It\'s optional. You can turn it on or off later in Settings.')),
        const SizedBox(height: 14),
        Chips<bool>(options: {true: a.tr('Haan', 'Yes'), false: a.tr('Nahi', 'No')}, selected: {periodOn}, onTap: (v) => setState(() => periodOn = v)),
        const SizedBox(height: 14),
        if (periodOn)
          Rows([
            ListTile(title: Text(a.tr('Pichhla period kab shuru hua', 'When did your last period start')), subtitle: Text(last == null ? a.tr('Yaad nahi to chhod do', 'Skip it if you don\'t remember') : shortDate(last!)), trailing: const Icon(Icons.calendar_today_outlined), onTap: () async {
              final t = dateOf(a.today), d = DateTime(t.year, t.month, t.day);
              final x = await showDatePicker(context: context, initialDate: d, firstDate: d.subtract(const Duration(days: 90)), lastDate: d);
              if (x != null) setState(() => last = dayOf(x));
            }),
            ListTile(title: Text(a.tr('Aam taur par kitne din me', 'Usual cycle length in days')), trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: a.tr('Kam', 'Less'), onPressed: length > 20 ? () => setState(() => length--) : null, icon: const Icon(Icons.remove)),
              Text('$length', style: context.text.titleMedium),
              IconButton(tooltip: a.tr('Zyada', 'More'), onPressed: length < 45 ? () => setState(() => length++) : null, icon: const Icon(Icons.add)),
            ])),
          ]),
        Doing(a.tr('Aage', 'Next'), () async => setState(() => step = 3)),
      ],
      [
        Text(a.tr('Kis waqt yaad dilayein?', 'When should we remind you?'), style: h),
        const SizedBox(height: 6),
        Text(a.tr('Kisi roz ki aadat ke saath jodo, to yaad rehna aasaan hota hai.', 'Tie it to something you already do daily. It is easier to remember.')),
        const SizedBox(height: 14),
        Chips<int>(options: {8 * 60: a.tr('Subah ki chai, 8 am', 'Morning tea, 8 am'), 13 * 60: a.tr('Lunch ke baad, 1 pm', 'After lunch, 1 pm'), 19 * 60: a.tr('Shaam ko, 7 pm', 'Evening, 7 pm'), 21 * 60: a.tr('Khane ke baad, 9 pm', 'After dinner, 9 pm')}, selected: {at}, onTap: (v) => setState(() => at = v)),
        Heading(a.tr('Kitni baar', 'How often')),
        Chips<int>(options: {1: a.tr('Roz', 'Daily'), 2: a.tr('Do din me ek baar', 'Every 2 days'), 0: a.tr('Kabhi nahi', 'Never')}, selected: {every}, onTap: (v) => setState(() => every = v)),
        const SizedBox(height: 24),
        Doing(a.tr('Aaj ka kaam dikhao', 'Show today\'s idea'), _finish),
      ],
    ];
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => step = step == 3 && !wife! ? 1 : step - 1);
      },
      child: Scaffold(
        appBar: step == 0 ? null : AppBar(leading: BackButton(onPressed: () => setState(() => step = step == 3 && !wife! ? 1 : step - 1))),
        body: SafeArea(child: Body(key: ValueKey(step), steps[step])),
      ),
    );
  }
}

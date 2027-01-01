import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart' show Tx;
import '../services/server.dart';
import 'backup_page.dart';
import 'fest_page.dart';
import 'kit.dart';
import 'lock.dart';
import 'pregnancy_page.dart';
import 'premium_page.dart' show PremiumPage, serverError;
import 'reminders_page.dart' show NotifyHealth;
import 'us_page.dart' show TextPage;
import 'wish_page.dart' show CreditsPage;

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, lock = a.map('lock'), page = a.content.pages;
    ListTile text(String id, Tx fallback) => ListTile(title: Text((page[id]?.title ?? fallback).get(a.hindi)), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(TextPage(page[id]!.title, page[id]!.body)));
    return SubPage(a.tr('Settings', 'Settings'), [
      Heading(a.tr('Profile', 'Profile'), sub: a.tr('Mode badalne se koi data nahi mitta', 'Changing mode never deletes data')),
      Text(a.tr('App ki bhasha', 'App language'), style: context.text.bodySmall),
      const SizedBox(height: 6),
      Chips<String>(options: const {'en': 'English', 'hg': 'Hinglish'}, selected: {a.en ? 'en' : 'hg'}, onTap: (k) => a.set('lang', k)),
      const SizedBox(height: 12),
      Text(a.tr('Kaam, sawaal aur shayari kis lipi me', 'Script for daily ideas, questions and shayari'), style: context.text.bodySmall),
      const SizedBox(height: 6),
      Chips<String>(options: const {'hi': 'हिन्दी', 'hg': 'Hinglish'}, selected: {a.hindi ? 'hi' : 'hg'}, onTap: (k) => a.set('script', k)),
      const SizedBox(height: 14),
      Chips<String>(options: {'wife': a.tr('Wife mode', 'Wife mode'), 'husband': a.tr('Husband mode', 'Husband mode')}, selected: {a.mode}, onTap: (k) => a.put({'profile': {...a.profile, 'mode': k}})),
      const SizedBox(height: 12),
      Rows([
        ListTile(title: Text(a.tr('Naam', 'Name')), subtitle: Text('${a.name.isEmpty ? a.tr('Aap', 'You') : a.name}, ${a.partner}'), trailing: const Icon(Icons.edit_outlined), onTap: () => context.sheet(const NamesSheet())),
        SwitchListTile(title: Text(a.tr('Shaadi-shuda', 'Married')), value: a.married, onChanged: (v) => a.put({'profile': {...a.profile, 'married': v}})),
        if (a.wife) SwitchListTile(title: Text(a.tr('Period tracking', 'Period tracking')), subtitle: Text(a.tr('Band karne par purana data rahega', 'Your old data stays if you turn this off')), value: a.setting('periodOn', true), onChanged: (v) => a.set('periodOn', v)),
      ]),
      if (a.wife) Rows([ListTile(title: Text(a.tr('Pregnancy mode', 'Pregnancy mode')), subtitle: Text(a.due == null ? a.tr('Hafte ginta hai, period log ruk jaata hai', 'Counts the weeks and pauses the period log') : a.tr('On hai', 'On')), trailing: const Icon(Icons.chevron_right), onTap: () => a.due == null ? pickDue(context) : stopPregnancy(context))]),
      Heading(a.tr('Roop', 'Look')),
      Chips<String>(options: {'auto': a.tr('Phone jaisa', 'Same as phone'), 'light': a.tr('Din', 'Light'), 'dark': a.tr('Raat', 'Dark')}, selected: {a.setting('look', 'auto')}, onTap: (k) => a.set('look', k)),
      const SizedBox(height: 10),
      Chips<String>(options: {'neel': a.tr('Neel', 'Indigo'), 'jamun': a.tr('Jamun', 'Plum'), 'mehndi': a.tr('Mehndi', 'Henna')}, selected: {a.premium ? a.setting('tone', 'neel') : 'neel'}, onTap: (k) => k != 'neel' && !a.premium ? context.go(const PremiumPage()) : a.set('tone', k)),
      Heading(a.tr('Roz ki yaad', 'Daily reminder'), sub: a.tr('App na kholo to yaad kam hoti jaati hai, aur 30 din baad ruk jaati hai', 'If you stay away, reminders get fewer and stop after 30 days')),
      Chips<int>(options: {1: a.tr('Roz', 'Daily'), 2: a.tr('Do din me ek baar', 'Every 2 days'), 0: a.tr('Kabhi nahi', 'Never')}, selected: {a.setting('nudgeEvery', 1)}, onTap: (v) => a.set('nudgeEvery', v)),
      const SizedBox(height: 12),
      const NotifyHealth(),
      Rows([
        if (a.setting('nudgeEvery', 1) > 0) TimeRow(label: a.tr('Kis waqt', 'What time'), minutes: a.setting('nudgeAt', 19 * 60), onChanged: (v) => a.set('nudgeAt', v)),
        SwitchListTile(title: Text(a.tr('Lock screen par dawai ka naam chhupao', 'Hide medicine names on the lock screen')), value: a.setting('hidePrivate', true), onChanged: (v) => a.set('hidePrivate', v)),
        SwitchListTile(title: Text(a.tr('Widget par pyar ka message', 'Love message on the widget')), subtitle: Text(a.tr('Kholne ke baad din bhar home screen par dikhega. Phone dekhne wala koi bhi padh sakta hai.', 'After you open it, it stays on your home screen that day. Anyone looking at your phone can read it.')), value: a.setting('widgetLove', false), onChanged: (v) => a.set('widgetLove', v)),
        SwitchListTile(title: Text(a.tr('Tyohaar aur khaas din ki yaad', 'Reminders for festivals and special days')), value: a.setting('festivals', true), onChanged: (v) => a.set('festivals', v)),
        ListTile(title: Text(a.tr('Kaun se tyohaar', 'Choose the festivals')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const FestPage())),
        ListTile(title: Text(a.tr('Test notification bhejo', 'Send a test notification')), subtitle: Text(a.tr('Yaad na aaye to: phone Settings > Battery > Humdono > No restrictions. Xiaomi, Vivo, Oppo me Autostart bhi on karo.', 'Not getting reminders? Phone Settings > Battery > Humdono > No restrictions. On Xiaomi, Vivo and Oppo also turn on Autostart.')), onTap: () => a.notify.test(a.tr('Yaad aise dikhegi', 'This is how a reminder looks'), a.tr('Notification theek chal raha hai.', 'Notifications are working.'))),
      ]),
      Heading(a.tr('Suraksha', 'Security')),
      Rows([
        SwitchListTile(title: Text(a.tr('App lock (PIN)', 'App lock (PIN)')), value: lock.isNotEmpty, onChanged: (v) async {
          if (v) return context.sheet(const PinSheet()).ignore();
          await a.put({'lock': null});
          await setSecure(false);
        }),
        if (lock.isNotEmpty) SwitchListTile(title: Text(a.tr('Fingerprint se bhi khule', 'Also open with fingerprint')), value: lock['bio'] == true, onChanged: (v) => a.put({'lock': {...lock, 'bio': v}})),
        ListTile(title: Text(a.tr('Backup', 'Backup')), subtitle: a.backupDue ? Text(a.tr('Ek mahina ho gaya, naya backup bana lo', 'It\'s been a month, make a new backup')) : null, trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const BackupPage())),
      ]),
      Heading(a.tr('App ke baare me', 'About the app')),
      Rows([
        if (a.server.on) SwitchListTile(title: Text(a.tr('Anonymous ginti bhejo', 'Send anonymous counts')), subtitle: Text(a.tr('App kitni baar khuli, bas itna. Naam ya health data nahi.', 'How often the app is opened, that\'s all. No name, no health data.')), value: a.setting('stats', false), onChanged: (v) => a.set('stats', v)),
        if (a.server.on) ListTile(title: Text(a.tr('Mera email', 'My email')), subtitle: Text(a.email.isEmpty ? a.tr('Zaroori nahi. Sirf isliye ki hum madad kar sakein.', 'Optional. Only so that we can help you.') : '${a.email}\n${a.tr('User code', 'User code')} ${a.userCode}'), trailing: const Icon(Icons.chevron_right), onTap: () => context.sheet(const EmailSheet())),
        if (a.server.on) ListTile(title: Text(a.tr('Feedback do', 'Send feedback')), trailing: const Icon(Icons.chevron_right), onTap: () => context.sheet(const FeedbackSheet())),
        for (final id in ['privacy', 'terms', 'delete-data']) if (page[id] != null) text(id, const Tx('', '')),
        ListTile(title: Text(a.tr('Photo kiski hain', 'Photo credits')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const CreditsPage())),
        ListTile(title: Text(a.tr('Licences', 'Licences')), trailing: const Icon(Icons.chevron_right), onTap: () => showLicensePage(context: context, applicationName: 'Humdono')),
      ]),
      Text(a.tr('Humdono medical device nahi hai. Ye kisi bimaari ki pehchaan ya ilaaj nahi karta, aur pregnancy rokne ka tareeka nahi hai.', 'Humdono is not a medical device. It does not diagnose or treat any illness and is not a method of birth control.'), style: context.text.bodySmall),
      const SizedBox(height: 20),
      Center(child: TextButton(style: TextButton.styleFrom(foregroundColor: context.pal.bad), onPressed: () async {
        final cloud = a.map('cloud').isNotEmpty;
        if (!await context.sure(a.tr('Sab data mita dein?', 'Delete all data?'), a.tr('Is phone se sab kuch hamesha ke liye mit jayega.${cloud ? ' Cloud backup bhi mitega.' : ''}', 'Everything on this phone will be gone forever.${cloud ? ' The cloud backup will be deleted too.' : ''}'), a.tr('Mitao', 'Delete'), danger: true)) return;
        try {
          if (cloud) await a.cloudDelete();
          if (a.email.isNotEmpty) await a.setEmail('');
        } on ServerError catch (e) {
          // Stop here: wiping now would throw away the only key that can delete the cloud copy.
          if (context.mounted) context.say(serverError(context, e));
          return;
        }
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        await setSecure(false);
        await a.eraseAll();
      }, child: Text(a.tr('Sab data mitao', 'Delete all data')))),
    ]);
  }
}

class NamesSheet extends StatefulWidget {
  const NamesSheet({super.key});
  @override
  State<NamesSheet> createState() => _NamesSheetState();
}

class _NamesSheetState extends State<NamesSheet> {
  late final me = TextEditingController(text: context.appNow.name), them = TextEditingController(text: context.appNow.profile['partner'] ?? '');
  @override
  void dispose() {
    me.dispose();
    them.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(children: [
      TextField(controller: me, maxLength: 24, decoration: InputDecoration(labelText: a.tr('Aapka naam', 'Your name'))),
      TextField(controller: them, maxLength: 24, decoration: InputDecoration(labelText: a.tr('Partner ka naam', 'Your partner\'s name'))),
      Doing(a.tr('Save karo', 'Save'), () async {
        await a.put({'profile': {...a.profile, 'name': me.text.trim(), 'partner': them.text.trim()}});
        if (context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}

class FeedbackSheet extends StatefulWidget {
  const FeedbackSheet({super.key});
  @override
  State<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<FeedbackSheet> {
  late final c = Draft(context.appNow, 'feedback');
  late final mail = TextEditingController(text: context.appNow.email);
  String kind = 'bug';
  @override
  void dispose() {
    c.dispose();
    mail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Chips<String>(options: {'bug': a.tr('Dikkat', 'Problem'), 'idea': a.tr('Sujhav', 'Suggestion'), 'other': a.tr('Kuch aur', 'Something else')}, selected: {kind}, onTap: (k) => setState(() => kind = k)),
      const SizedBox(height: 12),
      TextField(controller: c, minLines: 4, maxLines: 8, maxLength: 2000, decoration: InputDecoration(labelText: a.tr('Kya hua, ya kya chahiye', 'What happened, or what would you like'))),
      EmailField(mail),
      const SizedBox(height: 10),
      Text(a.tr('Ye hum padhte hain, saath me app ka version aur phone ka model. Isme niji ya health ki baat mat likho.', 'We read this, together with the app version and phone model. Please don\'t include anything private or about your health.'), style: context.text.bodySmall),
      const SizedBox(height: 12),
      Doing(a.tr('Bhejo', 'Send'), () async {
        if (c.text.trim().isEmpty) return;
        final m = mail.text.trim();
        if (m.isNotEmpty && !AppState.goodEmail(m)) return context.say(badEmail(a));
        try {
          if (m.isNotEmpty && m != a.email) await a.setEmail(m);
          await a.sendFeedback(kind, c.text.trim(), named: m.isNotEmpty);
          c.clear();
          if (!context.mounted) return;
          Navigator.pop(context);
          context.say(a.tr('Mil gaya. Shukriya.', 'Got it. Thank you.'));
        } on ServerError catch (e) {
          if (context.mounted) context.say(serverError(context, e));
        }
      }),
    ]);
  }
}

String badEmail(AppState a) => a.tr('Ye email sahi nahi lag raha. Ek baar dekh lo.', 'That email does not look right. Please check it.');

class EmailField extends StatelessWidget {
  final TextEditingController c;
  const EmailField(this.c, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return TextField(controller: c, keyboardType: TextInputType.emailAddress, autocorrect: false, autofillHints: const [AutofillHints.email], decoration: InputDecoration(labelText: a.tr('Aapka email (zaroori nahi)', 'Your email (optional)'), helperText: a.tr('Sirf isliye ki dikkat aane par hum madad kar sakein.', 'Only so that we can help you if something goes wrong.'), helperMaxLines: 3));
  }
}

class EmailSheet extends StatefulWidget {
  const EmailSheet({super.key});
  @override
  State<EmailSheet> createState() => _EmailSheetState();
}

class _EmailSheetState extends State<EmailSheet> {
  late final c = TextEditingController(text: context.appNow.email);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> _set(String s, String done) async {
    final a = context.appNow;
    try {
      await a.setEmail(s);
      if (!mounted) return;
      Navigator.pop(context);
      context.say(done);
    } on ServerError catch (e) {
      if (mounted) context.say(serverError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      EmailField(c),
      const SizedBox(height: 12),
      Text(a.tr('Hume dikhega: ye email, app ka version, phone ka model aur app aakhri baar kab khuli. Chat, photo aur period ki jaankari kabhi nahi. Partner ko bhi ye email nahi dikhta.', 'We will see this email, the app version, your phone model and when the app was last opened. Never your chats, photos or period details. Your partner does not see this email either.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      Doing(a.tr('Save karo', 'Save'), () async {
        final m = c.text.trim();
        if (!AppState.goodEmail(m)) return context.say(badEmail(a));
        await _set(m, a.tr('Save ho gaya.', 'Saved.'));
      }),
      if (a.email.isNotEmpty) Center(child: TextButton(style: TextButton.styleFrom(foregroundColor: context.pal.bad), onPressed: () => _set('', a.tr('Email hata diya. Server se bhi.', 'Email removed, from the server too.')), child: Text(a.tr('Mera email hatao', 'Remove my email')))),
    ]);
  }
}

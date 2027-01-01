import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/dates.dart';
import '../services/files.dart';
import 'backup_page.dart';
import 'cycle_page.dart';
import 'day_page.dart';
import 'fest_page.dart';
import 'fun_page.dart';
import 'home.dart';
import 'info_page.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';
import 'pair_page.dart';
import 'photo_page.dart';
import 'reminders_page.dart';
import 'round_page.dart';
import 'settings_page.dart';
import 'us_page.dart';
import 'wish_page.dart';

/// What I tell about myself. The partner sees it only when I turn that on.
class AboutMePage extends StatefulWidget {
  const AboutMePage({super.key});
  @override
  State<AboutMePage> createState() => _AboutMePageState();
}

class _AboutMePageState extends State<AboutMePage> {
  late final f = {for (final k in aboutFields.keys) k: TextEditingController(text: context.appNow.formOf('about')[k] ?? '')};
  late final AppState app = context.appNow;
  J get _filled => {for (final e in f.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()};
  @override
  void initState() {
    super.initState();
    f;
    app;
  }

  @override
  void dispose() {
    app.leaveForm('about', {for (final e in f.entries) e.key: e.value.text.trim()});
    for (final c in f.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, l = say(a, aboutFields);
    return SubPage(a.tr('Mere baare me', 'About me'), [
      Text(a.tr('Jo yahan likhoge, ${a.partner} ko poochhna nahi padega. Jitna mann ho utna bharo.', 'What you write here, ${a.partner} won\'t have to guess. Fill in as much as you like.')),
      const SizedBox(height: 12),
      if (a.paired) Rows([SwitchListTile(title: Text(a.tr('${a.partner} ko dikhao', 'Show ${a.partner}')), value: a.shares('about'), onChanged: (v) => a.share('about', v))]),
      for (final k in aboutFields.keys)
        if (k != 'pain' || a.periodOn) TextField(controller: f[k], maxLength: 160, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: l[k], counterText: '')).spaced,
      Doing(a.tr('Save karo', 'Save'), () async {
        final v = _filled;
        await a.put({'about': v.isEmpty ? null : v});
        a.leaveForm('about', v);
        if (!context.mounted) return;
        if (a.paired && !a.shares('about') && v.isNotEmpty) {
          if (await context.sure(a.tr('${a.partner} ko dikhayein?', 'Show ${a.partner}?'), a.tr('Save ho gaya. Abhi ye sirf aapko dikhta hai. Kabhi bhi band kar sakte ho.', 'Saved. Only you can see it right now. You can turn it off any time.'), a.tr('Dikhao', 'Show'))) await a.share('about', true);
        }
        if (context.mounted) context.say(a.tr('Save ho gaya.', 'Saved.'));
      }),
    ]);
  }
}

extension on Widget {
  Widget get spaced => Padding(padding: const EdgeInsets.only(bottom: 14), child: this);
}

/// Everything the partner chose to show, in one place.
class PartnerPage extends StatelessWidget {
  const PartnerPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, peer = a.peer, who = a.partner, about = (peer['about'] as Map?)?.cast<String, dynamic>() ?? const {}, likes = a.list('likes');
    if (!a.paired) {
      return SubPage(a.tr('$who ke baare me', 'About $who'), [
        Panel(child: Text(a.tr('Jud jaoge to $who jo dikhana chahe wo sab yahan milega: period, pasand, kaam ka waqt, dawai.', 'Once you are connected, all that $who wants to show you is here: periods, likes, work hours, medicines.'))),
        Doing(a.tr('$who ko jodo', 'Connect $who'), () async => context.go(const PairPage()).ignore()),
      ]);
    }
    final w = (peer['work'] as Map?)?.cast<String, dynamic>(), info = (peer['info'] as Map?)?.cast<String, dynamic>() ?? const {}, dates = peer['dates'] as List? ?? const [];
    final body = a.peerWife && a.peerDue == null;
    final missing = [
      if (about.isEmpty) 'about', if (body && peer['range'] == null && peer['late'] != true) 'range', if (body && a.peerPeriods.isEmpty) 'history', if (body && a.peerPhase == null) 'phase', if (w == null) 'work', if (dates.isEmpty) 'dates', if (info.isEmpty) 'info',
    ];
    Widget line(IconData i, String t, String s) => ListTile(leading: Icon(i, color: a.wife ? context.pal.him : context.pal.her), title: Text(t), subtitle: Text(s));
    return SubPage(a.tr('$who ke baare me', 'About $who'), [
      Text(a.tr('Jo $who ne dikhana chuna hai. Naya update aate hi badal jata hai.', 'What $who chose to show you. It changes as soon as an update arrives.')),
      Heading(a.tr('Aaj', 'Today')),
      const PartnerToday(all: false),
      if (body && !(missing.contains('range') && missing.contains('history') && missing.contains('phase'))) ...[
        Heading('Period', sub: a.tr('Aage ki date andaaza hai, pakki nahi', 'The next date is an estimate, not a promise')),
        const PartnerPeriod(),
      ],
      if (about.isNotEmpty) ...[
        Heading(a.tr('Unhone khud bataya', 'In their own words')),
        Rows([for (final e in say(a, aboutFields).entries) if ('${about[e.key] ?? ''}'.isNotEmpty) ListTile(title: Text('${about[e.key]}'), subtitle: Text(e.value))]),
      ],
      if (w != null || dates.isNotEmpty || info.isNotEmpty) ...[
        Heading(a.tr('Kaam ki baatein', 'Good to know')),
        Rows([
          if (w != null) line(Icons.work_outline, '${[for (final d in w['days'] as List) weekdayName(d as int, a.en)].join(', ')}, ${clock(w['start'])} - ${clock(w['end'])}', a.tr('Kaam ka waqt, nikalna ${clock(w['leave'])}', 'Work hours, leaves at ${clock(w['leave'])}')),
          for (final d in dates) line(Icons.event_outlined, '${d['title']}', shortDate(d['day'])),
          if (info.isNotEmpty) ListTile(leading: const Icon(Icons.medical_information_outlined), title: Text(a.tr('Zaroori jaankari card', 'Important info card')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const InfoPage())),
        ]),
      ],
      Heading(a.tr('Mere apne notes', 'My own notes'), sub: a.tr('Sirf aapke phone par', 'On your phone only')),
      Rows([
        for (final x in likes.reversed.take(4)) ListTile(leading: Icon(x['like'] == true ? Icons.thumb_up_outlined : Icons.thumb_down_outlined, size: 20), title: Text(x['x'])),
        ListTile(leading: const Icon(Icons.edit_outlined), title: Text(a.tr('Kuch likh kar rakho', 'Write something down')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const LikesPage())),
      ]),
      if (missing.isNotEmpty) ...[
        Heading(a.tr('Abhi yahan nahi hai', 'Not here yet')),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(missing.map((k) => say(a, shareLabels)[k]).join(', ')),
          const SizedBox(height: 8),
          Text(a.tr('Ya to $who ne likha nahi, ya dikhana on nahi kiya. Dono unki marzi hai. On karne ki jagah unke phone par: Hum dono > Kya dikhana hai.', '$who has not filled it in, or has not turned it on. Both are up to them. On their phone it is under: Us > What to show.'), style: context.text.bodySmall),
        ])),
      ],
      OutlinedButton.icon(onPressed: () => context.go(const SharePage()), icon: const Icon(Icons.visibility_outlined), label: Text(a.tr('$who ko mera kya dikhta hai', 'What $who sees about me'))),
    ]);
  }
}

/// When it came, when it may come, and what helps now.
class PartnerPeriod extends StatelessWidget {
  const PartnerPeriod({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = a.peerPeriods, r = a.peer['range'] as List?, phase = a.peerPhase == null ? null : a.content.phases[a.peerPhase], her = context.pal.her;
    final from = r?[0] as int?, to = r?[1] as int?, on = l.isNotEmpty && l.first.end == null && a.today - l.first.start < 10;
    String gap(int i) => i + 1 < l.length ? a.tr(', ${l[i].start - l[i + 1].start} din baad', ', after ${l[i].start - l[i + 1].start} days') : '';
    return Rows([
      if (on) ListTile(leading: Icon(Icons.water_drop, color: her), title: Text(a.tr('Period chal raha hai, din ${a.today - l.first.start + 1}', 'On their period, day ${a.today - l.first.start + 1}'))),
      if (from != null && to != null && to >= a.today)
        ListTile(leading: Icon(Icons.event_outlined, color: her), title: Text(rangeText(from, to, a.en)), subtitle: Text(from > a.today ? a.tr('Agla period, lagbhag ${from - a.today} din baad', 'Next period, in about ${from - a.today} days') : a.tr('Inhi dino me aa sakta hai', 'It may start any day now')))
      else if (a.peer['late'] == true || to != null)
        ListTile(leading: Icon(Icons.event_outlined, color: her), title: Text(a.tr('Andaaze ki date nikal chuki hai', 'The estimated date has passed')), subtitle: Text(a.tr('Der kai wajah se ho sakti hai. Pyar se poochho.', 'There can be many reasons. Ask gently.'))),
      if (phase != null) ListTile(leading: Icon(Icons.spa_outlined, color: her), title: Text(phase.name.get(a.hindi)), subtitle: Text(phase.him.get(a.hindi))),
      for (final (i, p) in l.indexed)
        ListTile(dense: i > 0, leading: Icon(i == 0 ? Icons.history : null, color: her), title: Text(p.end == null ? shortDate(p.start) : rangeText(p.start, p.end!, a.en)), subtitle: Text('${i == 0 ? a.tr('Pichhla period', 'Last period') : a.tr('Usse pehle', 'Before that')}${gap(i)}')),
    ]);
  }
}

/// The first steps, gone once they are done or put away.
class StartCard extends StatelessWidget {
  const StartCard({super.key});
  static List<(bool, String, String, Widget?)> steps(AppState a) => [
        (a.paired, a.tr('${a.partner} ko jodo', 'Connect ${a.partner}'), a.tr('Ek link bhejo, bas', 'Just send one link'), const PairPage()),
        (a.sharesAnything, a.tr('Chuno ki unhe kya dikhe', 'Choose what they can see'), a.tr('Period, din, kaam ka waqt', 'Periods, your day, work hours'), const SharePage()),
        (a.map('about').isNotEmpty, a.tr('Apne baare me batao', 'Tell about yourself'), a.tr('Pasand, size, kya achha lagta hai', 'Likes, sizes, what makes you happy'), const AboutMePage()),
        if (a.server.on && a.premium) (a.loginEmail.isNotEmpty, a.tr('Login banao', 'Make a login'), a.tr('Phone kho jaye to bhi sab bacha rahe', 'Keep everything, even if you lose this phone'), const MakeLoginPage()),
        (a.sentLoveToday || a.allLove.any((x) => x['out'] == true), a.tr('Pehla message bhejo', 'Send the first message'), a.tr('Chat me', 'In the chat'), null),
      ];
  static bool showing(AppState a) => a.map('ui')['start'] != 'no' && steps(a).any((s) => !s.$1);
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = steps(a), next = l.indexWhere((s) => !s.$1);
    if (!showing(a)) return const SizedBox.shrink();
    return Panel(padding: const EdgeInsets.fromLTRB(4, 14, 4, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(a.tr('Shuruaat: ${l.where((s) => s.$1).length} / ${l.length} ho gaya', 'Getting started: ${l.where((s) => s.$1).length} of ${l.length} done'), style: context.text.titleMedium)),
      for (final (i, s) in l.indexed)
        ListTile(
          dense: true, leading: Icon(s.$1 ? Icons.check_circle : Icons.circle_outlined, color: s.$1 ? context.pal.him : context.pal.mut, semanticLabel: s.$1 ? a.tr('Ho gaya', 'Done') : null),
          title: Text(s.$2, style: context.text.bodyLarge!.copyWith(color: s.$1 ? context.pal.mut : null)), subtitle: i == next ? Text(s.$3) : null, trailing: s.$1 ? null : const Icon(Icons.chevron_right),
          onTap: s.$1 ? null : () => s.$4 == null ? a.showChat() : context.go(s.$4!),
        ),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => a.put({'ui': {...a.map('ui'), 'start': 'no'}}), child: Text(a.tr('Ye card hatao', 'Hide this card')))),
    ]));
  }
}

/// The website has a newer app than this phone.
class NewerCard extends StatelessWidget {
  const NewerCard({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, v = a.newer;
    if (v == null || a.map('ui')['later'] == v) return const SizedBox.shrink();
    return Panel(color: context.pal.soft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('App ka naya version $v aa gaya hai', 'A new version of the app is out: $v'), style: context.text.titleMedium),
      Text(a.tr('Download karke purane ke upar hi install karo. Kuch nahi mitega.', 'Download it and install it over this one. Nothing gets deleted.')),
      Wrap(spacing: 8, children: [
        TextButton(onPressed: () async {
          if (!await Files.open(a.server.base) && context.mounted) context.say(a.tr('Browser me kholo: ${a.server.base}', 'Open this in your browser: ${a.server.base}'));
        }, child: Text(a.tr('Download karo', 'Download'))),
        TextButton(onPressed: () => a.put({'ui': {...a.map('ui'), 'later': v}}), child: Text(a.tr('Baad me', 'Later'))),
      ]),
    ]));
  }
}

/// "Where do I find ...?" Every answer opens the page itself.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key});
  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final a = context.app, who = a.partner;
    // Tabs have no bar of their own, so they get one here.
    Widget tab(String t, Widget w) => Scaffold(appBar: AppBar(title: Text(t)), body: SafeArea(child: w));
    final all = <(IconData, String, String, Widget?)>[
      (Icons.link, a.tr('$who ko kaise jodein?', 'How do I connect $who?'), a.tr('Ek link bhejo. Wo dabayenge to jud jaoge.', 'Send one link. When they tap it, you are connected.'), a.paired ? const SharePage() : const PairPage()),
      (Icons.person_outline, a.tr('$who ne kya bataya hai?', 'What has $who told me?'), a.tr('Period, pasand, kaam ka waqt, sab ek jagah.', 'Periods, likes, work hours, all in one place.'), const PartnerPage()),
      (Icons.visibility_outlined, a.tr('$who ko mera kya dikhta hai?', 'What can $who see about me?'), a.tr('Har cheez ka apna switch hai. Shuru me sab band.', 'Each thing has its own switch. All are off at first.'), const SharePage()),
      (Icons.edit_note, a.tr('Apne baare me kahan likhun?', 'Where do I write about myself?'), a.tr('Pasand, size, gusse me kya karein.', 'Likes, sizes, what to do when you are angry.'), const AboutMePage()),
      if (a.periodOn) (Icons.water_drop_outlined, a.tr('Period kahan likhun?', 'Where do I log my period?'), a.tr('Neeche Cycle wala button. Date aage peeche bhi kar sakte ho.', 'The Cycle button at the bottom. You can change the dates later.'), tab(a.tr('Cycle', 'Cycle'), const CyclePage())),
      if (a.wife) (Icons.child_friendly_outlined, a.tr('Pregnancy mode', 'Pregnancy mode'), a.tr('Hafte ginta hai aur period ruk jaata hai.', 'Counts the weeks and pauses the period log.'), const SettingsPage()),
      (Icons.work_outline, a.tr('Kaam ka waqt kahan set karun?', 'Where do I set my work hours?'), a.tr('Nikalne se pehle yaad, aur chhutti ke din.', 'A reminder before you leave, and your days off.'), tab(a.tr('Mera din', 'My day'), const DayPage())),
      (Icons.emoji_emotions_outlined, a.tr('Message par emoji kaise lagayein?', 'How do I react with an emoji?'), a.tr('Chat me message ko dabaye rakho. Aap dono ek hi message par apna emoji laga sakte ho.', 'Press and hold the message in the chat. You can both put an emoji on the same message.'), null),
      (Icons.celebration_outlined, a.tr('Tyohaar ki wish kahan hai?', 'Where are the festival wishes?'), a.tr('Saal bhar ke tyohaar, wish aur idea.', 'Festivals of the whole year, with wishes and ideas.'), const FestPage()),
      (Icons.auto_stories_outlined, a.tr('Shayari kahan hai?', 'Where is the shayari?'), a.tr('Mood chuno aur bhejo.', 'Pick a mood and send.'), const ShayariPage()),
      (Icons.gif_box_outlined, a.tr('GIF kaise bhejun?', 'How do I send a GIF?'), a.tr('Chat me + dabao, ya yahan se.', 'Tap + in the chat, or start here.'), const StickerPage()),
      (Icons.restaurant_outlined, a.tr('Khane ki farmaish kaise karun?', 'How do I ask for a dish?'), a.tr('Photo dekh kar chuno.', 'Pick from the pictures.'), const WishPage('cook')),
      (Icons.shopping_bag_outlined, a.tr('Kuch mangana ho to?', 'How do I ask them to bring something?'), a.tr('List banao, wo tick karte jayenge.', 'Make a list. They tick things off.'), const WishPage('bring')),
      (Icons.sports_esports_outlined, a.tr('Saath khelne ke liye?', 'Is there something to play?'), a.tr('Ye ya wo: dono chuno, phir jawab milao.', 'This or that: you both pick, then compare.'), const GamePage()),
      (Icons.medication_outlined, a.tr('Dawai ya birthday ki yaad?', 'A reminder for medicine or a birthday?'), a.tr('Neeche Reminders wala button.', 'The Reminders button at the bottom.'), tab(a.tr('Yaad dilao', 'Reminders'), const RemindersPage())),
      (Icons.photo_library_outlined, a.tr('Bheji hui photo kahan hain?', 'Where are the photos we sent?'), a.tr('Chat ki sab photo ek saath.', 'Every photo of the chat in one place.'), const AlbumPage()),
      (Icons.timeline, a.tr('Hamari kahani', 'Our story'), a.tr('Khaas din ek ke baad ek.', 'The days that matter, in order.'), const StoryPage()),
      (Icons.shield_outlined, a.tr('Naya phone liya to?', 'What if I get a new phone?'), a.tr('Login banao. Naye phone par login karo, sab wapas.', 'Make a login. Log in on the new phone and everything comes back.'), const BackupPage()),
      (Icons.notifications_none, a.tr('Notification nahi aate?', 'Notifications not coming?'), a.tr('Settings me "Test notification" dabao.', 'Use "Send a test notification" in Settings.'), const SettingsPage()),
      (Icons.lock_outline, a.tr('App par PIN kaise lagayein?', 'How do I put a PIN on the app?'), a.tr('Settings me Suraksha ke neeche.', 'In Settings, under Security.'), const SettingsPage()),
      (Icons.translate, a.tr('Bhasha ya rang badalna hai?', 'Change the language or colours?'), a.tr('Settings me sabse upar.', 'At the top of Settings.'), const SettingsPage()),
    ];
    final l = [for (final x in all) if ('${x.$2} ${x.$3}'.toLowerCase().contains(q)) x];
    return SubPage(a.tr('Kya kahan milega', 'Where do I find it?'), [
      TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: a.tr('jaise: period, photo, PIN', 'e.g. period, photo, PIN')), onChanged: (v) => setState(() => q = v.trim().toLowerCase())),
      const SizedBox(height: 14),
      if (l.isEmpty) Panel(child: Text(a.tr('Iske liye kuch nahi mila. Settings > Feedback do me hume likho.', 'Nothing found for that. Write to us in Settings > Send feedback.')))
      else Rows([for (final x in l) ListTile(leading: Icon(x.$1), title: Text(x.$2), subtitle: Text(x.$3), trailing: const Icon(Icons.chevron_right), onTap: () {
        if (x.$4 != null) return context.go(x.$4!).ignore();
        Navigator.of(context).popUntil((r) => r.isFirst);
        a.showChat();
      })]),
    ]);
  }
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/alarms.dart';
import '../core/dates.dart';
import '../core/insights.dart';
import 'backup_page.dart';
import 'chat_page.dart';
import 'cycle_page.dart';
import 'day_page.dart';
import 'emoji.dart' show burst;
import 'fest_page.dart';
import 'kit.dart';
import 'know_page.dart';
import 'labels.dart';
import 'lists.dart';
import 'love_page.dart';
import 'trip.dart';
import 'wish_page.dart';
import 'pair_page.dart';
import 'pregnancy_page.dart';
import 'question.dart';
import 'reminders_page.dart';
import 'settings_page.dart';
import 'us_page.dart';

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int tab = 0;
  int? openedDay;
  bool showing = false;
  Timer? poll;
  late final AppState app = context.appNow;
  int unread = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    app.chatAsked.addListener(_chat);
    unread = app.newLove.length;
    app.addListener(_news);
    // The open line brings news at once. This is for when it is broken.
    poll = Timer.periodic(const Duration(seconds: 60), (_) {
      final a = context.appNow, s = WidgetsBinding.instance.lifecycleState;
      if ((s == null || s == AppLifecycleState.resumed) && a.auto) a.syncNow().ignore();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    poll?.cancel();
    app.chatAsked.removeListener(_chat);
    app.removeListener(_news);
    app.listen(false);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _open();
    if (s == AppLifecycleState.paused) app.listen(false);
    if (s == AppLifecycleState.paused || s == AppLifecycleState.inactive) app.saveDrafts().ignore();
  }

  void _chat() {
    if (mounted) setState(() => tab = 1);
  }

  /// Something came, or somebody joined, while the app is open.
  void _news() {
    if (app.justPaired) {
      app.justPaired = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).popUntil((r) => r.isFirst);
        context.go(const JoinedPage());
      });
    }
    final n = app.newLove.length, more = n > unread;
    unread = n;
    if (!more || openedDay == null || app.covered.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || tab == 1 && ModalRoute.of(context)?.isCurrent == true) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(persist: false, content: Text(app.tr('${app.partner} ka naya message', 'New message from ${app.partner}')), action: SnackBarAction(label: app.tr('Kholo', 'Open'), onPressed: () {
          if (!mounted) return;
          Navigator.of(context).popUntil((r) => r.isFirst);
          app.showChat();
        })));
    });
  }

  Future<void> _open() async {
    final a = context.appNow;
    if (openedDay != a.today) {
      openedDay = a.today;
      await a.opened();
      folderBackup(a).ignore();
    } else {
      if (a.auto) a.syncNow().ignore();
      if (a.inviting) a.checkInvite().ignore();
    }
    a.listen(true);
    // A partner's link that was tapped before the app was set up.
    final link = a.map('link')['x'] as String?;
    if (link != null && mounted) {
      await a.put({'link': null});
      if (mounted) await handleLink(context, link);
    }
    if (mounted) await _popup();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        // Only a message already opened today, and only if this phone's owner asked.
        final note = a.setting('widgetLove', false) ? a.list('love').where((x) => x['out'] == false && x['seen'] == a.today && const {'touch', 'note', 'poem', 'sticker'}.contains(x['k'])).lastOrNull : null;
        await HomeWidget.saveWidgetData('task', note == null ? a.task.title.get(a.hindi) : note['x'] as String);
        await HomeWidget.saveWidgetData('label', note == null ? a.tr('Aaj ka care kaam', 'One caring thing today') : a.partner);
        await HomeWidget.saveWidgetData('day', dateOf(a.today).toIso8601String().substring(0, 10));
        await HomeWidget.updateWidget(qualifiedAndroidName: 'app.humdono.care.CareWidget');
      } catch (_) {}
    }
  }

  Future<void> _popup() async {
    final a = context.appNow, n = a.popupNudge, kind = a.pendingPopup;
    if (n == null || showing) return;
    a.pendingPopup = a.popupNudge = null;
    showing = true;
    final body = a.fill(n.body), title = a.fill(n.title);
    await context.sheet(Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Mark(size: 44),
          const SizedBox(height: 16),
          Text(title, style: c.text.headlineMedium),
          const SizedBox(height: 6),
          Text(body, style: c.text.bodyLarge),
          const SizedBox(height: 20),
          if (kind == 'popup_missed' || kind == 'popup_welcome')
            Doing(a.tr('Aasaan wala dikhao', 'Show me an easy one'), () async {
              await a.easyTask();
              if (c.mounted) Navigator.pop(c);
            })
          else
            Doing(a.tr('Theek hai', 'Okay'), () async => Navigator.pop(c)),
          if (kind == 'popup_missed' || kind == 'popup_welcome') Center(child: TextButton(onPressed: () => Navigator.pop(c), child: Text(a.tr('Aaj nahi', 'Not today')))),
        ])));
    showing = false;
    if (mounted && tab != 1) setState(() => tab = 0);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    // Thanks that arrive while the app is open are shown right away.
    if (a.map('ui')['thanks'] == true && !showing && openedDay != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || showing) return;
        final got = a.list('thanks').where((t) => t['out'] == false);
        await a.put({'ui': {...a.map('ui'), 'thanks': false}});
        if (context.mounted && got.isNotEmpty) petals(context);
        if (context.mounted && got.isNotEmpty) context.say(a.tr('${a.partner}: Thank you. ${got.last['x']}', '${a.partner}: Thank you. ${got.last['x']}'));
      });
    }
    final preg = a.due != null, cycleTab = a.periodOn;
    final pages = [const TodayTab(), const ChatPage(), preg ? const PregnancyPage() : cycleTab ? const CyclePage() : const DayPage(), const RemindersPage(), const UsPage()];
    return Scaffold(
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() {
        tab = i;
        if (i == 1) ScaffoldMessenger.of(context).hideCurrentSnackBar();
      }), destinations: [
        NavigationDestination(icon: const Icon(Icons.wb_sunny_outlined), selectedIcon: const Icon(Icons.wb_sunny), label: a.tr('Aaj', 'Today')),
        NavigationDestination(icon: Badge(isLabelVisible: a.newLove.isNotEmpty, label: Text('${a.newLove.length}'), child: const Icon(Icons.chat_bubble_outline)), selectedIcon: const Icon(Icons.chat_bubble), label: a.tr('Chat', 'Chat')),
        preg
            ? NavigationDestination(icon: const Icon(Icons.child_friendly_outlined), selectedIcon: const Icon(Icons.child_friendly), label: a.tr('Hafte', 'Weeks'))
            : cycleTab
            ? NavigationDestination(icon: const Icon(Icons.water_drop_outlined), selectedIcon: const Icon(Icons.water_drop), label: a.tr('Cycle', 'Cycle'))
            : NavigationDestination(icon: const Icon(Icons.work_outline), selectedIcon: const Icon(Icons.work), label: a.tr('Mera din', 'My day')),
        NavigationDestination(icon: const Icon(Icons.notifications_none), selectedIcon: const Icon(Icons.notifications), label: a.tr('Yaad', 'Reminders')),
        NavigationDestination(icon: const Icon(Icons.join_full_outlined), selectedIcon: const Icon(Icons.join_full), label: a.tr('Hum dono', 'Us')),
      ]),
    );
  }
}

class TodayTab extends StatelessWidget {
  const TodayTab({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, t = a.task, done = a.doneToday, log = a.dayLog(a.today);
    final mine = a.wife ? p.her : p.him, theirs = a.wife ? p.him : p.her;
    final soon = _upcoming(a);
    return Body([
      Row(children: [
        Expanded(child: Text('${weekdayName(weekdayOf(a.today), a.en)}, ${shortDate(a.today)}', style: context.text.bodySmall)),
        IconButton(tooltip: a.tr('Kya kahan milega', 'Where do I find it?'), onPressed: () => context.go(const HelpPage()), icon: const Icon(Icons.help_outline)),
        IconButton(tooltip: a.tr('Settings', 'Settings'), onPressed: () => context.go(const SettingsPage()), icon: const Icon(Icons.settings_outlined)),
      ]),
      const LoveArrived(),
      const TripCards(),
      const ToBring(),
      const NewerCard(),
      const FestCard(),
      Text(a.tr('Aaj main ${a.partner} ke liye kya karun?', 'What can I do for ${a.partner} today?'), style: context.text.headlineMedium),
      const SizedBox(height: 14),
      Panel(
        color: p.neel, light: dayLight(p.neel, a.clockNow().hour), padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.title.get(a.hindi), style: context.text.headlineMedium!.copyWith(color: p.onNeel, fontSize: 26)),
          const SizedBox(height: 8),
          Text(done ? a.tr('Ho gaya. Kal ek naya kaam milega.', 'Done. A new one comes tomorrow.') : t.why.get(a.hindi), style: context.text.bodyLarge!.copyWith(color: p.onNeel.withValues(alpha: .85))),
          const SizedBox(height: 16),
          Row(children: [
            if (done)
              Icon(Icons.check_circle, color: Pal.dark.haldi, size: 40)
            else
              Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Pal.dark.haldi, foregroundColor: Pal.light.ink), onPressed: () {
                petals(context);
                a.finishTask();
              }, child: Text(a.tr('Ho gaya', 'Done')))),
            const SizedBox(width: 8),
            TextButton(style: TextButton.styleFrom(foregroundColor: p.onNeel), onPressed: done ? a.undoTask : a.otherTask, child: Text(done ? a.tr('Galti se dabaya', 'Tapped by mistake') : a.tr('Doosra dikhao', 'Show another'))),
          ]),
          if (!done) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.tr('Lagbhag ${t.minutes} minute', 'About ${t.minutes} min'), style: context.text.bodySmall!.copyWith(color: p.onNeel.withValues(alpha: .85)))),
        ]),
      ),
      if (a.content.announcement != null) Panel(color: p.soft, child: Text(a.content.announcement!.get(a.hindi))),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var d = a.monday; d < a.monday + 7; d++)
            Expanded(child: Semantics(
              label: '${weekdayName(weekdayOf(d), a.en)}: ${a.doneOn(d) ? a.tr('aapne kiya', 'you did something') : a.tr('khaali', 'empty')}${a.peerDoneOn(d) ? ', ${a.partner}' : ''}', excludeSemantics: true,
              child: Column(children: [
                HalfDot(left: a.doneOn(d), right: a.peerDoneOn(d), today: d == a.today, leftColor: mine, rightColor: theirs),
                Text(weekdayName(weekdayOf(d), a.en).characters.take(3).toString(), maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: context.text.bodySmall),
              ]),
            )),
        ]),
        const SizedBox(height: 8),
        Text(a.connected ? a.tr('Is hafte: baayen aap, daayen ${a.partner}', 'This week: you on the left, ${a.partner} on the right') : a.tr('Is hafte aapne ${a.weekCount} kaam kiye', 'Things you did this week: ${a.weekCount}'), style: context.text.bodySmall),
      ])),
      const StartCard(),
      if (!StartCard.showing(a) && a.server.on && a.premium && a.loginEmail.isEmpty && a.map('ui')['askLogin'] != 'no')
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.tr('Phone kho jaye to bhi sab bacha rahe', 'Keep everything, even if you lose this phone'), style: context.text.titleMedium),
          const SizedBox(height: 4),
          Text(a.tr('Email aur password se login bana lo. Naye phone par login karte hi chat aur photo wapas.', 'Make a login with email and password. On a new phone, log in and your chats and photos come back.')),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: () => context.go(const MakeLoginPage()), child: Text(a.tr('Login banao', 'Make a login'))),
            TextButton(onPressed: () => a.put({'ui': {...a.map('ui'), 'askLogin': 'no'}}), child: Text(a.tr('Abhi nahi', 'Not now'))),
          ]),
        ])),
      if (a.updateWaiting && !a.auto && a.sharesAnything) const SendUpdate(),
      const MedsToday(),
      const QuestionCard(),
      const HomeCard(),
      const LoveCard(),
      if (a.backupDue)
        Panel(child: Row(children: [
          Expanded(child: Text(a.tr('Ek mahine se backup nahi bana. Phone kho gaya to data chala jayega.', 'No backup for a month. If you lose this phone, you lose your data.'))),
          TextButton(onPressed: () => context.go(const BackupPage()), child: Text(a.tr('Backup banao', 'Back up now'))),
        ])),
      Heading(a.tr('${a.partner} ka aaj', '${a.partner}\'s day')),
      const PartnerToday(),
      Heading(a.wife ? a.tr('Aaj mujhe chahiye', 'Today I need') : a.tr('Aaj mera din kaisa tha', 'How my day was')),
      if (a.wife)
        Chips<String>(options: say(a, needs), selected: {?log['need'] as String?}, onTap: (k) {
          a.logDay(a.today, {'need': log['need'] == k ? null : k});
          if (log['need'] != k) _offerShare(context, 'need');
        })
      else
        DayMoodChips(onPicked: () => _offerShare(context, 'day')),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: () => context.sheet(const ThankSheet()), icon: Icon(Icons.favorite, color: p.haldi), label: Text(a.tr('${a.partner} ko Thank you bolo', 'Say thank you to ${a.partner}'))),
      Heading(a.tr('Aane wale din', 'Coming up')),
      Rows([
        for (final s in soon) ListTile(title: Text(s.$2), trailing: Text(s.$3, style: context.text.bodySmall)),
        ListTile(leading: const Icon(Icons.celebration_outlined), title: Text(a.tr('Saal bhar ke tyohaar', 'Festivals of the year')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const FestPage())),
      ]),
    ]);
  }

  static void _offerShare(BuildContext context, String key) {
    final a = context.appNow;
    if (!a.paired || a.shares(key)) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false,
          content: Text(a.tr('Ye abhi sirf aapko dikhta hai.', 'Only you can see this right now.')),
          action: SnackBarAction(label: a.tr('Partner ko dikhao', 'Show my partner'), onPressed: () => a.share(key, true))));
  }

  static List<(int, String, String)> _upcoming(AppState a) {
    final out = <(int, String, String)>[];
    String at(int d) => d == a.today ? a.tr('Aaj', 'Today') : d == a.today + 1 ? a.tr('Kal', 'Tomorrow') : shortDate(d);
    for (final r in a.list('reminders').where((r) => r['on'] == true)) {
      final d = r['day'] as int?;
      if (dateTypes.contains(r['type'])) {
        final o = dateOf(d!), n = nextYearly(a.today, o.month, o.day);
        if (n - a.today <= 30) out.add((n, r['title'], at(n)));
      } else if (r['rep'] == 'once' && d! >= a.today && d - a.today <= 14) {
        out.add((d, r['title'], '${at(d)}, ${clock(r['t'])}'));
      }
    }
    for (final x in a.peer['dates'] as List? ?? const []) {
      final o = dateOf(x['day']), n = dateTypes.contains(x['type']) ? nextYearly(a.today, o.month, o.day) : x['day'] as int;
      if (n >= a.today && n - a.today <= 30) out.add((n, '${a.partner}: ${x['title']}', at(n)));
    }
    if (a.setting('festivals', true)) {
      for (final e in a.content.events) {
        final n = a.eventDay(e);
        if (n != null && n - a.today <= 14 && a.follows(e)) out.add((n, '${e.emoji} ${e.title.get(a.hindi)}', at(n)));
      }
    }
    final c = a.periodOn ? a.cycle : null;
    if (c != null && !c.late && !c.bleeding && c.from - a.today <= 10) out.add((c.from, a.tr('Period aa sakta hai', 'Period may start'), rangeText(c.from, c.to, a.en)));
    final r = a.peer['range'] as List?;
    if (r != null && r[1] >= a.today && r[0] - a.today <= 10) out.add((r[0], a.tr('${a.partner} ka period aa sakta hai. Pad, dawai, ghar ke kaam dekh lo.', '${a.partner}\'s period may start. Check pads, medicine and chores.'), rangeText(r[0], r[1], a.en)));
    return out..sort((x, y) => x.$1 - y.$1);
  }
}

class PartnerToday extends StatelessWidget {
  /// With a way to everything else they show.
  final bool all;
  const PartnerToday({super.key, this.all = true});
  @override
  Widget build(BuildContext context) {
    final a = context.app, w = a.peerWork, peer = a.peer;
    final phase = a.peerPhase == null ? null : a.content.phases[a.peerPhase];
    final sym = peer['sym']?['d'] == a.today ? List<String>.from(peer['sym']['v']) : const <String>[];
    final meds = peer['meds']?['d'] == a.today ? peer['meds']['v'] as List : null;
    final way = a.peerWay;
    final lines = <(IconData, String)>[
      if (way != null && a.tripOf(false) == null && way['st'] != 'ask') (Icons.directions_walk, way['x'] as String),
      if (a.peerDue != null) (Icons.child_friendly_outlined, a.tr('Pregnancy ka hafta ${pregnancy(a.peerDue!, a.today).week}', 'Pregnancy week ${pregnancy(a.peerDue!, a.today).week}')),
      if (meds != null) (Icons.medication_outlined, a.tr('Dawai: ${meds[1]} me se ${meds[0]} li', 'Medicine: ${meds[0]} of ${meds[1]} taken')),
      if (a.peerNeed != null) (Icons.front_hand_outlined, a.tr('Unhe chahiye: ${say(a, needs)[a.peerNeed]}', 'They need: ${say(a, needs)[a.peerNeed]}')),
      if (a.peerDay.isNotEmpty) (Icons.sentiment_satisfied_alt, a.peerDay.map((k) => say(a, dayMoods)[k]).nonNulls.join(', ')),
      if (!all) ...[] else if (a.peerPeriods.firstOrNull case final p? when p.end == null && a.today - p.start < 10) (Icons.water_drop_outlined, a.tr('Period chal raha hai, din ${a.today - p.start + 1}', 'On their period, day ${a.today - p.start + 1}'))
      else if (peer['range'] case [final int from, final int to] when to >= a.today && a.peerDue == null) (Icons.event_outlined, a.tr('Agla period lagbhag ${rangeText(from, to, a.en)}', 'Next period around ${rangeText(from, to, a.en)}')),
      if (phase != null && all) (Icons.spa_outlined, '${phase.name.get(a.hindi)}. ${phase.him.get(a.hindi)}'),
      if (sym.isNotEmpty) (Icons.healing_outlined, sym.map((k) => say(a, symptoms)[k]).nonNulls.join(', ')),
      if (w != null) (Icons.work_outline, AppState.worksOn(w, a.today) ? a.tr('Kaam ${clock(w['start'])} se ${clock(w['end'])}, nikalna ${clock(w['leave'])}', 'Work ${clock(w['start'])} to ${clock(w['end'])}, leaves at ${clock(w['leave'])}') : a.tr('Aaj chhutti hai', 'Day off today')),
    ];
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, t) in lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(i, color: a.wife ? context.pal.him : context.pal.her, size: 22), const SizedBox(width: 10), Expanded(child: Text(t))])),
      if (!a.paired) ...[
        Text(a.tr('Jud jaoge to unka din yahan dikhega. Bina jude bhi app poora chalta hai.', 'Connect and their day will show here. The app works fully without that too.')),
        Align(alignment: Alignment.centerLeft, child: TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => context.go(const PairPage()), child: Text(a.tr('${a.partner} ko jodo', 'Connect ${a.partner}')))),
      ] else if (lines.isEmpty) Text(a.tr('Abhi unhone kuch share nahi kiya hai. Ye unki marzi hai.', 'They have not shared anything yet. That is their choice.')),
      if (a.paired && all) Align(alignment: Alignment.centerLeft, child: TextButton.icon(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => context.go(const PartnerPage()), icon: const Icon(Icons.person_outline), label: Text(a.tr('${a.partner} ke baare me sab', 'Everything about ${a.partner}')))),
    ]));
  }
}

class DayMoodChips extends StatelessWidget {
  final VoidCallback? onPicked;
  const DayMoodChips({super.key, this.onPicked});
  @override
  Widget build(BuildContext context) {
    final a = context.app, sel = {...List<String>.from(a.dayLog(a.today)['day'] ?? const [])};
    return Chips<String>(options: say(a, dayMoods), selected: sel, onTap: (k) {
      final add = !sel.contains(k);
      add ? sel.add(k) : sel.remove(k);
      a.logDay(a.today, {'day': sel.toList()});
      if (add) onPicked?.call();
    });
  }
}

class SendUpdate extends StatelessWidget {
  const SendUpdate({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Panel(color: context.pal.soft, child: Row(children: [
      Expanded(child: Text(a.tr('${a.partner} ko naya update bhejna baaki hai.', 'You have a new update to send to ${a.partner}.'))),
      const SizedBox(width: 8),
      FilledButton(onPressed: () => sendUpdate(a), child: Text(a.tr('Bhejo', 'Send'))),
    ]));
  }
}

Future<void> sendUpdate(AppState a) async {
  final r = await SharePlus.instance.share(ShareParams(text: '${a.tr('Mera Humdono update. Sirf tumhare app me khulega:', 'My Humdono update. It opens only in your app:')}\n${await a.updateLink()}'));
  if (r.status != ShareResultStatus.dismissed) await a.markSent();
}

class ThankSheet extends StatefulWidget {
  const ThankSheet({super.key});
  @override
  State<ThankSheet> createState() => _ThankSheetState();
}

/// Things that usually go unsaid. Each one reads on with "ke liye".
const _reasons = <String, (String, String, List<(String, String, String)>)>{
  'ghar': ('🏡 Ghar', '🏡 Home', [
    ('chai banane', 'चाय बनाने', 'the tea'), ('itna achha khana banane', 'इतना अच्छा खाना बनाने', 'the lovely food'), ('ghar sambhalne', 'घर सँभालने', 'looking after the home'), ('bartan karne', 'बर्तन करने', 'doing the dishes'),
    ('bazaar jaane', 'बाज़ार जाने', 'going to the market'), ('kapde sambhalne', 'कपड़े सँभालने', 'the laundry'), ('subah jaldi uthne', 'सुबह जल्दी उठने', 'getting up early'),
  ]),
  'dil': ('💞 Dil se', '💞 From the heart', [
    ('meri baat sunne', 'मेरी बात सुनने', 'listening to me'), ('mujhe samajhne', 'मुझे समझने', 'understanding me'), ('saath hone', 'साथ होने', 'being with me'), ('mujhe hansane', 'मुझे हँसाने', 'making me laugh'),
    ('mera khayal rakhne', 'मेरा ख़याल रखने', 'taking care of me'), ('gussa jaane dene', 'ग़ुस्सा जाने देने', 'letting the anger go'), ('jaise hain, waise apnane', 'जैसे हैं, वैसे अपनाने', 'accepting me as I am'),
  ]),
  'mehnat': ('💪 Mehnat', '💪 Hard work', [
    ('itni mehnat karne', 'इतनी मेहनत करने', 'working so hard'), ('kharche sambhalne', 'ख़र्चे सँभालने', 'handling the expenses'), ('bachchon ko sambhalne', 'बच्चों को सँभालने', 'looking after the children'), ('mere ghar walon ka maan rakhne', 'मेरे घर वालों का मान रखने', 'respecting my family'),
    ('thak kar bhi muskurane', 'थक कर भी मुस्कुराने', 'smiling even when tired'), ('sab yaad rakhne', 'सब याद रखने', 'remembering everything'),
  ]),
  'aaj': ('✨ Aaj', '✨ Today', [
    ('time par aane', 'टाइम पर आने', 'being on time'), ('mera kaam halka karne', 'मेरा काम हल्का करने', 'lightening my load'), ('call karne', 'कॉल करने', 'calling me'), ('saath ghoomne', 'साथ घूमने', 'going out with me'),
    ('surprise dene', 'सरप्राइज़ देने', 'the surprise'), ('dawai yaad dilane', 'दवाई याद दिलाने', 'reminding me of my medicine'), ('chup saath baithne', 'चुप साथ बैठने', 'sitting quietly with me'),
  ]),
};
const _thankEmoji = ['🌹', '❤️', '🙏', '🤗', '🥰', '👏', '🌟', '💐', '🍫', '👑', '☕', '💪'];

class _ThankSheetState extends State<ThankSheet> {
  final c = TextEditingController();
  final Set<(String, String, String)> why = {};
  String emoji = '🌹', group = 'all';
  @override
  void initState() {
    super.initState();
    c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  /// What the partner reads, so in the content script.
  String _text(bool h) {
    final l = [for (final w in why) h ? w.$2 : w.$1], own = c.text.trim();
    final s = l.isEmpty ? '' : '${l.length == 1 ? l.first : '${l.sublist(0, l.length - 1).join(', ')} ${h ? 'और' : 'aur'} ${l.last}'} ${h ? 'के लिए' : 'ke liye'}';
    return [emoji, if (s.isNotEmpty) s[0].toUpperCase() + s.substring(1), if (own.isNotEmpty) s.isEmpty ? own : '· $own'].join(' ');
  }

  Future<void> _send(String text) async {
    final a = context.appNow, auto = a.auto, nav = Navigator.of(context), m = ScaffoldMessenger.of(context), e = emoji;
    nav.pop();
    if (nav.mounted) burst(nav.context, e);
    await a.thank(text);
    if (auto) {
      m.showSnackBar(SnackBar(content: Text(a.tr('Bhej diya.', 'Sent.'))));
    } else if (a.paired) {
      await sendUpdate(a);
    } else {
      await SharePlus.instance.share(ShareParams(text: 'Thank you $text'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, ok = why.isNotEmpty || c.text.trim().isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Thank you…', 'Thank you…'), style: context.text.headlineMedium),
      const SizedBox(height: 10),
      SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final e in _thankEmoji)
          Semantics(button: true, selected: e == emoji, child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => setState(() => emoji = e), child: Container(width: 50, margin: const EdgeInsets.only(right: 4), alignment: Alignment.center, decoration: BoxDecoration(color: e == emoji ? context.pal.soft : null, borderRadius: BorderRadius.circular(16), border: Border.all(color: e == emoji ? context.pal.neel : Colors.transparent, width: 2)), child: Text(e, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 26))))),
      ])),
      const SizedBox(height: 12),
      Text(a.tr('Kis baat ke liye? Ek se zyada bhi chuno', 'What for? Pick more than one if you like'), style: context.text.bodySmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (k, t) in [('all', a.tr('Sab', 'All')), for (final e in _reasons.entries) (e.key, a.tr(e.value.$1, e.value.$2))]) ChoiceChip(showCheckmark: false, label: Text(t), selected: group == k, onSelected: (_) => setState(() => group = k))]),
      const Divider(height: 22),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final w in {if (group == 'all') for (final e in _reasons.values) ...e.$3 else ..._reasons[group]!.$3, ...why}) FilterChip(label: Text(a.en ? w.$3 : w.$1), selected: why.contains(w), checkmarkColor: context.pal.ink, onSelected: (on) => setState(() => on ? why.length < 4 ? why.add(w) : null : why.remove(w))),
      ]),
      const SizedBox(height: 14),
      TextField(controller: c, maxLength: 120, decoration: InputDecoration(labelText: a.tr('Apne shabdon me (marzi se)', 'In your own words (optional)'))),
      if (ok) Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(width: double.infinity, padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: context.pal.soft, borderRadius: BorderRadius.circular(16)), child: Text('Thank you ${_text(a.hindi)}', style: context.text.titleMedium))),
      if (ok) Doing(a.tr('Bhejo', 'Send'), () => _send(_text(a.hindi))),
      if (a.paired) ...[
        const SizedBox(height: 14),
        Text(a.tr('Ya ek GIF', 'Or a GIF'), style: context.text.titleSmall),
        const SizedBox(height: 8),
        SizedBox(height: 104, child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final s in thankStickers)
            Padding(padding: const EdgeInsets.only(right: 8), child: Semantics(button: true, child: InkWell(onTap: () => sendNow(context, 'sticker', stickerText(a, s), {'s': s}), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: StickerArt(s, text: stickerText(a, s), size: 104))))),
        ])),
      ],
    ]);
  }
}

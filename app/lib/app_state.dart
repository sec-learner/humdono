import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cryptography/dart.dart' show DartSha256;
import 'package:flutter/foundation.dart';
import 'core/alarms.dart';
import 'core/content.dart';
import 'core/crypto.dart';
import 'core/cycle.dart';
import 'core/dates.dart';
import 'core/insights.dart';
import 'core/nudges.dart';
import 'core/store.dart';
import 'core/tasks.dart';
import 'services/files.dart';
import 'services/notify.dart';
import 'services/server.dart';
import 'services/watch.dart';

typedef J = Map<String, dynamic>;

/// What a partner may be shown. Everything starts off.
const shareKeys = ['about', 'range', 'history', 'phase', 'symptoms', 'need', 'work', 'day', 'preg', 'chores', 'shop', 'dates', 'meds', 'info', 'care'];

/// Never leaves the phone in any backup or update.
const _localOnly = {'content', 'lock', 'plan', 'stats', 'invite', 'join', 'link', 'gl', 'play', 'newer', 'draft'};

class LinkProblem implements Exception {
  final String code; // bad | self | old | nopair | used | offline | premium
  LinkProblem(this.code);
}

class AppState extends ChangeNotifier {
  final Store store;
  final Notify notify;
  final Server server;
  final DateTime Function() clockNow;
  final int build;
  late Content content;
  final J _d = {};
  final _watch = Watch();
  AppState({required this.store, required this.notify, required this.server, DateTime Function()? now, this.build = 1}) : clockNow = now ?? DateTime.now;

  // ---------- what the screens tell each other ----------
  /// The PIN screen is in front.
  final covered = ValueNotifier(false);

  /// The message being answered in the chat.
  final replyTo = ValueNotifier<String?>(null);

  /// Rises by one each time something asks for the chat to be shown.
  final chatAsked = ValueNotifier(0);
  /// The message the chat should go to and show.
  final goTo = ValueNotifier<String?>(null);
  void showMessage(String id) {
    goTo.value = null;
    goTo.value = id;
    chatAsked.value++;
  }

  /// What was typed but not sent yet, by field. It outlives its page.
  final drafts = <String, String>{};
  /// A form left without "Save" waits as a draft. It is not saved, because
  /// what is saved here may be shown to the partner.
  J formOf(String k) => drafts[k] == null ? map(k) : jsonDecode(drafts[k]!);
  void leaveForm(String k, J now) {
    final was = map(k);
    now.values.every((v) => v == '') && was.isEmpty || now.entries.every((e) => e.value == (was[e.key] ?? '')) ? drafts.remove(k) : drafts[k] = jsonEncode(now);
    saveDrafts().ignore();
  }

  Future<void> saveDrafts() async {
    if (!onboarded || jsonEncode(drafts) == jsonEncode(map('draft'))) return;
    _d['draft'] = {...drafts};
    await store.write({'draft': jsonEncode(drafts)});
  }

  /// Set when a page that is not the chat asked to answer a message.
  bool writeNow = false;
  void showChat({String? reply}) {
    if (reply != null) {
      writeNow = true;
      replyTo.value = reply;
    }
    chatAsked.value++;
  }

  // ---------- storage ----------
  J map(String k) => (_d[k] as Map?)?.cast<String, dynamic>() ?? {};
  List<J> list(String k) => [for (final x in (_d[k] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
  Future<void> put(J docs) async {
    _allLove = _timeline = null;
    docs.forEach((k, v) => v == null ? _d.remove(k) : _d[k] = v);
    await store.write({for (final e in docs.entries) e.key: e.value == null ? null : jsonEncode(e.value)});
    notifyListeners();
    _after();
  }

  Timer? _t;
  void _after() {
    if (!onboarded) return;
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 800), () {
      reschedule();
      if (auto) syncNow().ignore();
      _relive().ignore();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    listen(false);
    super.dispose();
  }

  Future<void> load(String bundledContent) async {
    (await store.readAll()).forEach((k, v) => _d[k] = jsonDecode(v));
    map('draft').forEach((k, v) => drafts[k] = '$v');
    final seed = Content(jsonDecode(bundledContent));
    _games = seed.games;
    _pics = await store.pics();
    content = seed;
    if (_d['content'] != null) {
      try {
        content = _filled(Content(map('content')));
      } catch (_) {}
    }
    server.token = map('premium')['token'];
  }

  /// A server that has not been updated yet knows no games.
  List<Pair2> _games = const [];
  Content _filled(Content c) => c.games.isEmpty ? (c..games = _games) : c;

  Future<void> refreshContent() async {
    if (!server.on) return;
    try {
      final j = await server.content(content.version);
      if (j == null) return;
      content = _filled(Content(j));
      await put({'content': j});
    } catch (_) {/* keep the last good copy */}
  }

  // ---------- who ----------
  J get profile => map('profile');
  bool get onboarded => _d['profile'] != null;
  bool get wife => profile['mode'] == 'wife';
  String get mode => wife ? 'wife' : 'husband';
  bool get married => profile['married'] != false;
  String get name => profile['name'] ?? '';
  /// Buttons, menus and hints: English unless Hinglish is chosen.
  bool get en => setting('lang', 'en') != 'hg';
  String tr(String hg, String english) => !en ? hg : english.startsWith('your ') ? 'Y${english.substring(1)}' : english;

  /// Content (ideas, questions, shayari, lessons) is always Hindi, in
  /// Devanagari unless Roman letters are chosen.
  bool get hindi => setting('script', 'hi') != 'hg';
  String get partner {
    final n = (profile['partner'] as String? ?? '').trim();
    if (n.isNotEmpty) return n;
    if (en) return 'your ${wife ? (married ? 'husband' : 'boyfriend') : (married ? 'wife' : 'girlfriend')}';
    return wife ? (married ? 'pati' : 'boyfriend') : (married ? 'patni' : 'girlfriend');
  }

  /// The same word inside Hindi content.
  String get contentPartner => (profile['partner'] as String? ?? '').trim().isNotEmpty || !hindi
      ? ((profile['partner'] as String? ?? '').trim().isNotEmpty ? partner : wife ? (married ? 'pati' : 'boyfriend') : (married ? 'patni' : 'girlfriend'))
      : wife ? (married ? 'पति' : 'बॉयफ़्रेंड') : (married ? 'पत्नी' : 'गर्लफ़्रेंड');

  T setting<T>(String k, T def) => map('settings')[k] as T? ?? def;
  Future<void> set(String k, dynamic v) => put({'settings': {...map('settings'), k: v}});
  int get today => dayOf(clockNow());

  // ---------- cycle ----------
  bool get periodOn => wife && setting('periodOn', true) && due == null;

  /// Due date while pregnancy mode is on. The period log is only paused.
  int? get due => wife ? map('preg')['due'] : null;
  int? get peerDue => peer['preg'] as int?;
  Insights get pattern => insights(periods, {for (final e in dayLogs) e.key: List<String>.from(e.value['sym'] ?? const [])});
  List<Period> get periods => [for (final p in list('periods')) Period.fromJson(p)]..sort((a, b) => b.start - a.start);
  CycleInfo? get cycle => cycleInfo(periods, today, usualLength: setting('usualLen', 28));
  Future<String?> startPeriod(int day) async {
    final clash = periodClash(periods, day, today);
    if (clash == null) await _savePeriods([...periods, Period(day)]);
    return clash;
  }

  Period? periodOnDay(int day) {
    for (final p in periods) {
      if (day >= p.start && day <= (p.end ?? p.start + 4) && day <= today) return p;
    }
    return null;
  }

  Future<void> endPeriod(int day) async {
    final p = periods;
    if (p.isEmpty || day < p.first.start) return;
    await _savePeriods([Period(p.first.start, day), ...p.skip(1)]);
  }

  Future<void> removePeriod(Period x) => _savePeriods(periods.where((p) => p.start != x.start).toList());
  Future<void> _savePeriods(List<Period> p) => put({'periods': [for (final x in p) x.toJson()]});

  J dayLog(int day) => map('d:$day');
  Future<void> logDay(int day, J v) => put({'d:$day': {...dayLog(day), ...v}});
  Iterable<MapEntry<int, J>> get dayLogs => _d.keys.where((k) => k.startsWith('d:')).map((k) => MapEntry(int.parse(k.substring(2)), map(k)));

  // ---------- partner's day ----------
  J get peer => map('peer');
  bool get paired => _d['pair'] != null;
  bool get connected => _d['peer'] != null;
  J? get peerWork => (peer['work'] as Map?)?.cast<String, dynamic>() ?? (_d['pwork'] as Map?)?.cast<String, dynamic>();
  String? get peerPhase {
    String? p;
    for (final s in peer['phases'] as List? ?? const []) {
      if ((s[0] as int) <= today) p = s[1] as String?;
    }
    return p;
  }

  /// Theirs, when they chose to show it: the latest first.
  List<Period> get peerPeriods => [for (final p in peer['hist'] as List? ?? const []) if (p is List && p.length == 2 && p[0] is int && p[1] is int?) Period(p[0], p[1])]..sort((a, b) => b.start - a.start);
  bool get peerWife => peer['m'] == null ? !wife : peer['m'] == 'wife';

  String? get peerNeed => peer['need']?['d'] == today ? peer['need']['v'] : null;
  List<String> get peerDay => peer['day']?['d'] == today ? List<String>.from(peer['day']['v']) : const [];
  static bool worksOn(J w, int day) => (w['days'] as List).contains(weekdayOf(day)) && !(w['off'] as List? ?? const []).contains(day);
  Set<String> get partnerTags => {
        if (peerDue != null) 'preg',
        if (peerPhase != null) 'phase:$peerPhase',
        if (peerNeed != null) 'need:$peerNeed',
        for (final x in peerDay) 'day:$x',
        if (peerWork != null) worksOn(peerWork!, today) ? 'work' : 'dayoff',
      };

  // ---------- today's one task ----------
  J get care => map('care');
  Iterable<int> get _doneDays => care.entries.where((e) => e.value['done'] == true).map((e) => int.parse(e.key));
  int get careCount => _doneDays.length;
  int get monday => today - weekdayOf(today) + 1;
  int get weekCount => _doneDays.where((d) => d >= monday && d <= today).length;
  bool doneOn(int d) => care['$d']?['done'] == true;
  bool get doneToday => doneOn(today);
  bool peerDoneOn(int d) => (peer['care'] as List? ?? const []).contains(d);
  CareTask get task {
    final c = care['$today'] as Map?;
    if (c?['done'] == true) {
      final t = content.tasks.where((t) => t.id == c!['id']);
      if (t.isNotEmpty) return t.first;
    }
    final recent = {for (var i = 1; i <= 7; i++) if (doneOn(today - i)) care['${today - i}']['id'] as String};
    final r = rankTasks(content.tasks, mode, partnerTags, today, recent: recent, easy: c?['easy'] == true);
    return r[(c?['off'] as int? ?? 0) % r.length];
  }

  Future<void> _care(J v) => put({'care': {...care, '$today': {...?(care['$today'] as Map?)?.cast<String, dynamic>(), ...v}}});
  Future<void> finishTask() async {
    final id = task.id;
    await _care({'id': id, 'done': true});
    count('task_done', id);
  }

  Future<void> undoTask() => _care({'done': false});
  Future<void> otherTask() => _care({'off': (care['$today']?['off'] as int? ?? 0) + 1});
  Future<void> easyTask() => _care({'easy': true, 'off': 0});

  // ---------- medicine ----------
  List<J> medsOn(int day) => [for (final r in list('reminders')) if (r['type'] == 'medicine' && dueOn(r, day)) r]..sort((a, b) => (a['t'] as int) - (b['t'] as int));
  Set<String> takenOn(int day) => {...List<String>.from(map('taken')['$day'] ?? const [])};
  static bool lowStock(J r) => r['stock'] != null && (r['stock'] as int) <= 5;
  Future<void> tickMed(String id) {
    final t = takenOn(today), taking = !t.contains(id);
    taking ? t.add(id) : t.remove(id);
    return put({
      'taken': {for (final e in map('taken').entries) if (int.parse(e.key) > today - 90) e.key: e.value, '$today': t.toList()},
      'reminders': [
        for (final r in list('reminders'))
          r['id'] == id && r['stock'] != null ? {...r, 'stock': ((r['stock'] as int) + (taking ? -1 : 1)).clamp(0, 9999)} : r,
      ],
    });
  }

  // ---------- one question a day ----------
  Question? get question => content.questionFor(today);
  J? answerOn(int day) => (map('answers')['$day'] as Map?)?.cast<String, dynamic>();
  J? peerAnswerOn(int day) => (map('panswers')['$day'] as Map?)?.cast<String, dynamic>();
  Future<void> answer(String text) => put({'answers': {...map('answers'), '$today': {'q': question!.id, 'x': text, 't': question!.text.get(hindi), 'at': clockNow().millisecondsSinceEpoch}}});

  // ---------- looking back ----------
  ({int tasks, int thanksOut, int thanksIn, int answers, int loveOut, int loveIn, String? top}) monthOf(DateTime m) {
    bool inM(int d) => dateOf(d).year == m.year && dateOf(d).month == m.month;
    final ids = <String, int>{};
    for (final d in _doneDays.where(inM)) {
      final id = care['$d']['id'] as String;
      ids[id] = (ids[id] ?? 0) + 1;
    }
    final best = ids.entries.toList()..sort((a, b) => b.value - a.value);
    final t = best.isEmpty ? null : content.tasks.where((t) => t.id == best.first.key).firstOrNull;
    return (
      tasks: ids.values.fold(0, (a, b) => a + b),
      thanksOut: list('thanks').where((t) => t['out'] == true && inM(t['d'])).length,
      thanksIn: list('thanks').where((t) => t['out'] == false && inM(t['d'])).length,
      answers: map('answers').keys.where((k) => inM(int.parse(k))).length,
      loveOut: allLove.where((x) => x['out'] == true && inM(x['d'])).length,
      loveIn: allLove.where((x) => x['out'] == false && inM(x['d'])).length,
      top: t?.title.get(hindi),
    );
  }

  DateTime get lastMonth => DateTime.utc(dateOf(today).year, dateOf(today).month - 1);

  // ---------- opening the app ----------
  String? pendingPopup;
  Nudge? popupNudge;
  Future<void> opened() async {
    if (!onboarded) return;
    final ui = map('ui'), last = ui['open'] as int?;
    count('open', 'all');
    final first = ui['first'] as int? ?? today, mondayFirst = first - weekdayOf(first) + 1;
    final wk = (monday - mondayFirst) ~/ 7;
    if (ui['wk'] != wk) count('active_week', '${isoWeek(first)}|$wk');
    final month = dateOf(today).year * 12 + dateOf(today).month;
    final trig = popupTrigger(
      newMonth: dateOf(today).day <= 5 && ui['month'] != month && monthOf(lastMonth).tasks > 0,
      today: today, lastOpen: last, lastPopup: ui['popup'], newThanks: ui['thanks'] == true, count: careCount, shownMilestone: ui['mile'] ?? 0,
      doneYesterday: doneOn(today - 1), hadTaskYesterday: care.containsKey('${today - 1}'), week: weekCount,
    );
    if (trig != null) {
      popupNudge = pickNudge(content.nudges, trig, mode, today, count: careCount);
      pendingPopup = popupNudge == null ? null : trig;
    }
    await put({
      'ui': {...ui, 'open': today, 'first': first, 'wk': wk, 'thanks': false, if (pendingPopup != null) 'popup': today, if (trig == 'popup_milestone') 'mile': careCount, if (trig == 'popup_month') 'month': month},
      if (!care.containsKey('$today')) 'care': {...care, '$today': {}},
    });
    await reschedule();
    refreshContent().then((_) => sendStats()).ignore();
    greet().ignore();
    lookForNewer().ignore();
    if (auto) syncNow().ignore();
    if (inviting) checkInvite().ignore();
    backupIfDue();
  }

  String fill(Tx t) => fillText(t.get(hindi), partner: contentPartner, name: name, count: careCount, week: weekCount);

  // ---------- notifications ----------
  List<Alarm> alarms() {
    final now = clockNow(), hide = setting('hidePrivate', true);
    final out = <Alarm>[
      for (final r in list('reminders')) ...reminderAlarms(r, now, hidePrivate: hide, en: en),
    ];
    final w = map('work'), pw = peerWork;
    if (w['remind'] == true) out.addAll(leaveAlarms(w, now, key: 'leave', title: tr('Nikalne ka waqt', 'Time to leave'), body: tr('Phone, chaabi, paani?', 'Phone, keys, water?')));
    if (pw != null && setting('remindPartnerLeave', false)) {
      out.addAll(leaveAlarms(pw, now, key: 'pleave', title: tr('$partner ke nikalne ka waqt', '$partner is about to leave'), body: tr('Ek chhota sa “sambhal kar jaana”?', 'A quick “travel safe”?')));
    }
    if (w['tellHome'] == true) {
      out.addAll(leaveAlarms({...w, 'leave': w['end'], 'before': 0}, now, key: 'home', title: tr('Ghar chalein?', 'Heading home?'), body: tr('$partner ko bata do. Kuch laana ho to poochh lo.', 'Let $partner know, and ask if anything is needed.')));
    }
    // A dated letter opens in the morning. The text says nothing about it.
    for (final x in list('love')) {
      if (x['out'] == false && sealed(x) && atTime(x['op'], 9 * 60).isAfter(now)) {
        out.add(Alarm('love|${x['id']}', atTime(x['op'], 9 * 60), tr('Aaj ek chitthi khulegi', 'A letter opens today'), tr('App me tumhara intezaar kar rahi hai.', 'It is waiting for you in the app.'), payload: 'reminder'));
      }
    }
    for (final e in content.events) {
      final day = eventDay(e);
      if (day == null || !follows(e)) continue;
      if (e.wishes.isNotEmpty && atTime(day, 8 * 60 + 30).isAfter(now)) out.add(Alarm('eventday|${e.id}', atTime(day, 8 * 60 + 30), tr('Aaj ${e.title.get(hindi)} hai ${e.emoji}', 'Today is ${e.title.get(hindi)} ${e.emoji}'), tr('$partner ko wish karo. Lines taiyar hain.', 'Send $partner a wish. The lines are ready.'), payload: 'fest'));
      if (atTime(day - 3, 10 * 60).isAfter(now)) out.add(Alarm('event|${e.id}', atTime(day - 3, 10 * 60), tr('3 din baad: ${e.title.get(hindi)}', 'In 3 days: ${e.title.get(hindi)}'), e.body.get(hindi), payload: 'reminder'));
    }
    if (list('reminders').any((r) => r['type'] == 'medicine' && r['on'] == true && lowStock(r))) {
      out.add(Alarm('stock', atTime(today + 1, 10 * 60), tr('Ek care reminder hai', 'You have a care reminder'), tr('Kuch cheez khatam hone wali hai. App me dekho.', 'Something is running low. Check the app.'), payload: 'reminder'));
    }
    // Two days before the range starts. The words stay neutral on purpose.
    final from = wife ? (periodOn ? cycle?.from : null) : (peer['range'] as List?)?.first as int?;
    if (from != null && atTime(from - 2, 9 * 60).isAfter(now)) {
      out.add(Alarm('soon', atTime(from - 2, 9 * 60), tr('Ek care reminder hai', 'You have a care reminder'), tr('App khol kar dekho.', 'Open the app to see it.'), payload: 'soon'));
    }
    final every = setting('nudgeEvery', 1);
    if (every > 0) {
      final at = setting('nudgeAt', 19 * 60);
      for (final n in planNudges(
        nudges: content.nudges, mode: mode, today: today, timeLeftToday: atTime(today, at).isAfter(now), doneToday: doneToday, everyDays: every,
        partner: contentPartner, name: name, count: careCount, week: weekCount, hindi: hindi, recent: List<String>.from(map('ui')['seen'] ?? const []),
      )) {
        out.add(Alarm('nudge|${n.day}', atTime(n.day, at), n.title, n.body, payload: 'nudge:${n.id}'));
      }
    }
    return out;
  }

  /// The next time a festival comes, or null when its one date has passed.
  int? eventDay(Festival e) {
    if (e.yearly) return nextYearly(today, e.date.month, e.date.day);
    return ([for (final d in [e.date, ...e.more]) if (dayOf(d) >= today) dayOf(d)]..sort()).firstOrNull;
  }

  /// All that are still to come, the nearest first.
  List<(int, Festival)> get festivals => [for (final e in content.events) if (eventDay(e) case final d?) (d, e)]..sort((a, b) => a.$1 == b.$1 ? (a.$2.big ? 0 : 1) - (b.$2.big ? 0 : 1) : a.$1 - b.$1);
  /// Whether this one reminds: the big ones do until switched off.
  bool follows(Festival e) => setting('festivals', true) && (map('fests')[e.id] ?? e.big) == true;
  Future<void> follow(Festival e, bool v) async {
    await put({'fests': {...map('fests'), e.id: v}, if (v && !setting('festivals', true)) 'settings': {...map('settings'), 'festivals': true}});
    await reschedule();
  }
  Festival? festival(String? id) => content.events.where((e) => e.id == id).firstOrNull;

  Future<void> reschedule() async {
    if (!onboarded) return;
    if (await _mailbox() case final box?) {
      final joining = !(paired && auto);
      _watch.set(
        url: '${server.base}/api/v1/relay/$box', instant: setting('instant', true),
        title: joining ? tr('Aapka partner jud gaya', 'Your partner has joined') : tr('Naya message', 'New message'), body: tr('Humdono khol kar dekho.', 'Open Humdono to see it.'),
        quiet: tr('Message turant aane ke liye juda hua', 'Connected, so messages arrive at once'),
      ).ignore();
    } else {
      _watch.set().ignore();
    }
    // The old plan is replaced below, so this is the moment to count what it sent.
    for (final p in map('plan')['n'] as List? ?? const []) {
      if ((p[0] as int) < clockNow().millisecondsSinceEpoch) count('nudge_sent', p[1]);
    }
    _d.remove('plan');
    final a = alarms();
    await notify.replaceAll(a);
    final n = [for (final x in a) if (x.payload.startsWith('nudge:')) [x.at.millisecondsSinceEpoch, x.payload.substring(6)]];
    _d['plan'] = {'n': n};
    await store.write({'plan': jsonEncode(_d['plan'])});
  }

  void tapped(String payload) {
    if (!payload.startsWith('nudge:')) return;
    final id = payload.substring(6), ui = map('ui');
    count('nudge_open', id);
    final seen = [...List<String>.from(ui['seen'] ?? const []), id];
    put({'ui': {...ui, 'seen': seen.length > 6 ? seen.sublist(seen.length - 6) : seen}}).ignore();
  }

  // ---------- the person's own email, only if they want help from us ----------
  // The key is made here and used for nothing else, so the server cannot tie
  // the email to a mailbox, a photo or a backup.
  String get email => map('person')['email'] ?? '';
  static final _mail = RegExp(r'''^[^\s@<>"',;:()\\]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$''');
  static bool goodEmail(String s) => s.length <= 254 && _mail.hasMatch(s);
  /// The same short code stands in our admin panel.
  String get userCode => email.isEmpty ? '' : hex(const DartSha256().hashSync(utf8.encode(map('person')['key'])).bytes).substring(0, 8).toUpperCase().replaceFirstMapped(RegExp('.{4}'), (m) => '${m[0]}-');
  Future<Map<String, String>> _about() async => {'build': '$build', 'phone': await Files.phone(), 'lang': en ? 'en' : 'hg'};

  /// An empty text removes the email from the server too. Throws when offline.
  Future<void> setEmail(String s, {bool later = false}) async {
    final p = map('person');
    if (s.isEmpty) {
      if (p.isNotEmpty) await server.dropPerson(p['key']);
      return put({'person': null});
    }
    final next = {'key': p['key'] ?? hex(randomBytes(32)), 'email': s};
    // Kept first when there is no hurry: it goes out when there is internet.
    if (later) return put({'person': next});
    await server.putPerson(next['key'], s, await _about());
    await put({'person': {...next, 'day': today, 'build': build}});
  }

  Future<void> greet() async {
    final p = map('person');
    if (p.isEmpty || !server.on || (p['day'] == today && p['build'] == build)) return;
    try {
      p['day'] == null ? await server.putPerson(p['key'], p['email'], await _about()) : await server.seenPerson(p['key'], await _about());
      if (map('person')['email'] == p['email']) await put({'person': {...p, 'day': today, 'build': build}});
    } on ServerError catch (e) {
      // Deleted by us, or refused: the app must not go on showing it.
      if ((e.status == 404 || e.status == 400) && map('person')['email'] == p['email']) await put({'person': null});
    }
  }

  /// The version on our website, when it is newer than this one.
  String? get newer => (map('newer')['code'] as int? ?? 0) > build ? '${map('newer')['version']}' : null;
  Future<void> lookForNewer() async {
    if (!server.on || map('newer')['day'] == today) return;
    try {
      // Then the Play Store tells about it, and our own file must not.
      if (await Files.fromPlay()) return await _quiet({'newer': {'day': today}});
      final j = await server.latest();
      await _quiet({'newer': {...j, 'day': today}});
    } catch (_) {/* tomorrow */}
  }

  Future<void> sendFeedback(String kind, String text, {required bool named}) async => server.feedback(kind, text, await _about(), person: named && email.isNotEmpty ? map('person')['key'] : null);

  // ---------- anonymous totals, only with permission ----------
  void count(String e, String k) {
    if (!setting('stats', false) || !server.on) return;
    final s = map('stats'), key = '$e $k';
    _d['stats'] = {...s, key: (s[key] as int? ?? 0) + 1};
    store.write({'stats': jsonEncode(_d['stats'])}).ignore();
  }

  Future<void> sendStats() async {
    final s = map('stats');
    if (s.isEmpty || !server.on || !setting('stats', false)) return;
    _d.remove('stats');
    try {
      await server.stats([for (final e in s.entries.take(100)) {'e': e.key.split(' ').first, 'k': e.key.split(' ').last, 'n': (e.value as int).clamp(1, 100)}]);
      await store.write({'stats': _d['stats'] == null ? null : jsonEncode(_d['stats'])});
    } catch (_) {
      _d['stats'] = {...s, ...map('stats')};
    }
  }

  // ---------- premium ----------
  int get premiumUntil => map('premium')['until'] ?? 0;
  bool get premium => content.premiumOpen || premiumUntil > clockNow().millisecondsSinceEpoch;
  Future<void> redeem(String code) async {
    final (t, u) = await server.redeem(code);
    server.token = t;
    await put({'premium': {'token': t, 'until': u}});
  }

  // ---------- pairing and updates ----------
  bool shares(String k) => map('share')[k] == true;
  Future<void> share(String k, bool v) => put({'share': {...map('share'), k: v}});

  Future<String> pairingLink() async {
    var p = map('pair');
    if (p.isEmpty || p['side'] != 'A') {
      p = {'s': b64u(randomBytes(32)), 'side': 'A', 'seen': 0, 'since': today};
      await put({'pair': p, 'peer': null});
    }
    return 'humdono://p?d=${b64u(utf8.encode(jsonEncode({'v': 1, 's': p['s'], 'n': name, 'm': mode})))}';
  }

  Future<void> unpair() async {
    if (auto) {
      try {
        final k = await _keys();
        await server.push(k.sendBox, await k.lock({'t': await _stamp(), 'bye': true}));
      } catch (_) {}
    }
    await put(_cut);
  }

  /// Everything that came from the partner goes with the pairing.
  static const J _cut = {'pair': null, 'peer': null, 'share': null, 'panswers': null};

  Future<PairKeys> _keys() {
    final p = map('pair');
    if (p.isEmpty) throw LinkProblem('nopair');
    return PairKeys.derive(unb64u(p['s']), p['side']);
  }

  /// Exactly what the partner will receive. Notes are not here, and there is
  /// no switch that could add them.
  J snapshot() {
    final log = dayLog(today), c = periodOn ? cycle : null, w = map('work'), meds = medsOn(today), info = map('info');
    // Words meant for an earlier partner must never reach a new one.
    final since = map('pair')['since'] as int? ?? 0;
    return {
      'n': name, 'm': mode,
      if (shares('preg') && due != null) 'preg': due,
      if (shares('shop')) 'shop': list('shop'),
      if (shares('meds') && meds.isNotEmpty) 'meds': {'d': today, 'v': [meds.where((r) => takenOn(today).contains(r['id'])).length, meds.length]},
      if (shares('info') && info.isNotEmpty) 'info': info,
      if (shares('dates')) 'dates': [for (final r in list('reminders')) if (r['on'] == true && (dateTypes.contains(r['type']) || r['type'] == 'checkup' && r['rep'] == 'once' && r['day'] >= today)) {for (final k in ['id', 'type', 'title', 't', 'day']) k: r[k]}],
      // Answers are written to be sent; the box says so.
      if (map('answers').keys.any((k) => int.parse(k) > today - 7 && int.parse(k) >= since)) 'answers': {for (final e in map('answers').entries) if (int.parse(e.key) > today - 7 && int.parse(e.key) >= since) e.key: e.value},
      if (shares('phase') && c != null) 'phases': _segments(),
      if (shares('range') && c != null && !c.late) 'range': [c.from, c.to],
      if (shares('range') && c != null && c.late) 'late': true,
      if (shares('history') && periodOn && periods.isNotEmpty) 'hist': [for (final p in periods.take(6)) [p.start, p.end]],
      if (shares('about') && map('about').isNotEmpty) 'about': map('about'),
      if (shares('symptoms') && periodOn && (log['sym'] as List? ?? const []).isNotEmpty) 'sym': {'d': today, 'v': log['sym']},
      if (shares('need') && log['need'] != null) 'need': {'d': today, 'v': log['need']},
      if (shares('day') && (log['day'] as List? ?? const []).isNotEmpty) 'day': {'d': today, 'v': log['day']},
      if (shares('work') && w.isNotEmpty) 'work': {for (final k in ['days', 'start', 'end', 'leave', 'before', 'off']) k: w[k]},
      if (shares('chores')) 'chores': list('chores'),
      if (shares('care')) 'care': _doneDays.where((d) => d > today - 14).toList()..sort(),
      if (list('thanks').any((t) => t['out'] == true && t['d'] > today - 14 && t['d'] >= since)) 'thanks': [for (final t in list('thanks').where((t) => t['out'] == true && t['d'] > today - 14 && t['d'] >= since)) {for (final k in ['id', 'd', 'x', 'at']) if (t[k] != null) k: t[k]}],
      if (_loveOut(since).isNotEmpty) 'love': [for (final x in _loveOut(since)) {for (final k in ['id', 'd', 'at', 'k', 'x', 'by', 'op', 'w', 's', 'i', 'eta', 're', 'p', 'g', 'dt', 'q', 'gr', 'v', 'o', 'st', 'e']) if (x[k] != null) k: x[k]}],
      // "Got it" for each, so the sender's phone stops repeating it. The
      // sender is never told: only a reaction, which is a choice, is shown.
      if (_loveIn(since).isNotEmpty) 'lb': [for (final x in _loveIn(since)) [x['id'], x['r'], x['u']]],
      if (_marks(since).isNotEmpty) 'em': [for (final x in _marks(since)) [x['id'], x['e1']]],
      if (premiumUntil > 0) 'premium': map('premium'),
    };
  }

  List<List<dynamic>> _segments() {
    final out = <List<dynamic>>[];
    for (var d = today; d <= today + 60; d++) {
      final c = cycleInfo(periods, d, usualLength: setting('usualLen', 28));
      if (out.isEmpty || out.last[1] != c?.phase) out.add([d, c?.phase]);
      if (c == null || c.phase == null) break;
    }
    return out;
  }

  static const _loveBytes = 28000;
  static List<J> _last(List<J> l, int n) => l.length > n ? l.sublist(l.length - n) : l;
  /// Mine, and not yet known to have reached the partner's phone.
  List<J> _unconfirmed(int since) {
    final at = map('pair')['sat'] as int? ?? 0;
    return [for (final x in list('love')) if (x['out'] == true && x['ok'] != true && x['hold'] != true && (at > 0 ? x['at'] >= at : x['d'] >= since) && x['d'] > today - 30 && !_stale(x)) x];
  }

  /// What fits in one update. New ones go first, in the order they were
  /// written; the room that is left repeats the latest unconfirmed ones.
  List<J> _loveOut(int since) {
    final all = _unconfirmed(since);
    if (!auto) return _last(all, 8);
    var room = _loveBytes;
    final pick = <String>{};
    for (final x in [...all.where((x) => x['up'] != true), ...all.reversed.where((x) => x['up'] == true)]) {
      room -= utf8.encode(x['x'] as String).length + 200 + [for (final k in const ['p', 'q', 'o']) if (x[k] != null) utf8.encode(jsonEncode(x[k])).length].fold(0, (a, b) => a + b);
      if (room < 0 && pick.isNotEmpty) break;
      pick.add(x['id']);
    }
    return [for (final x in all) if (pick.contains(x['id'])) x];
  }

  List<J> _loveIn(int since) => _last([for (final x in list('love')) if (x['out'] == false && (map('pair')['sat'] != null && x['got'] != null ? x['got'] >= map('pair')['sat'] : x['d'] >= since) && x['d'] > today - 30) x], 150);

  /// Messages this side put an emoji on, or took it back from.
  List<J> _marks(int since) => _last([for (final x in list('love')) if (x['e1at'] != null && (x['out'] == true ? x['at'] >= (map('pair')['sat'] ?? 0) : map('pair')['sat'] == null || (x['got'] ?? x['at']) >= map('pair')['sat']) && x['d'] >= since && x['d'] > today - 30) x], 100);

  /// Changes only when the partner has something to look at.
  String get _loud {
    // These move on their own from day to day; nobody did anything.
    final s = snapshot()..removeWhere((k, _) => const {'lb', 'love', 'phases', 'range', 'late', 'hist', 'about', 'em', 'care', 'premium'}.contains(k));
    final last = list('love').fold(0, (int n, x) => [n, if (x['out'] == true) x['at'] as int, x['rat'] as int? ?? 0, x['e1at'] as int? ?? 0].reduce((a, b) => a > b ? a : b));
    return '${mix(jsonEncode(s))}.$last';
  }

  /// Which messages are still on their way counts, not how they were packed.
  String get _print => '${mix(jsonEncode({...snapshot(), 'love': [for (final x in _unconfirmed(map('pair')['since'] as int? ?? 0)) x['id']]}))}';
  bool get _unsent => auto && _unconfirmed(map('pair')['since'] as int? ?? 0).any((x) => x['up'] != true);
  /// Something beyond my name would reach the partner.
  bool get sharesAnything => snapshot().length > 2 || map('pair')['sent'] != null;
  bool get updateWaiting => paired && (_unsent || map('pair')['sent'] != _print);

  /// Always later than the last one, even if this phone's clock was set back:
  /// the partner's phone ignores anything that looks older than what it has.
  Future<int> _stamp() async {
    final now = clockNow().millisecondsSinceEpoch, last = map('pair')['pt'] as int? ?? 0, t = now > last ? now : last + 1;
    await _quiet({'pair': {...map('pair'), 'pt': t}});
    return t;
  }

  Future<Uint8List> _locked([J? s]) async => (await _keys()).lock({'t': await _stamp(), ...s ?? snapshot()});
  Future<String> updateLink() async {
    final d = b64u(await _locked());
    return server.on ? '${server.base}/u#$d' : 'humdono://u?d=$d';
  }

  Future<void> markSent() => _quiet({'pair': {...map('pair'), 'sent': _print}});
  Future<void> _quiet(J docs) async {
    _allLove = _timeline = null;
    docs.forEach((k, v) => _d[k] = v);
    await store.write({for (final e in docs.entries) e.key: jsonEncode(e.value)});
    notifyListeners();
  }

  /// Messages travel by themselves.
  bool get auto => server.on && paired && setting('autoSync', false);
  Future<void>? _sync;
  bool _again = false;
  String? syncError;

  /// Finishes only when everything written before the call has been handled. A
  /// call that comes while another is busy makes that one go round again.
  Future<void> syncNow() {
    if (!server.on || !paired) return Future.value();
    if (_sync != null) {
      _again = true;
      return _sync!;
    }
    return _sync = () async {
      try {
        do {
          _again = false;
          await _syncOnce();
        } while (_again && syncError == null);
      } finally {
        _sync = null;
      }
    }();
  }

  Future<void> _syncOnce() async {
    try {
      final k = await _keys();
      final got = await server.pull(k.readBox);
      for (final (_, m) in got) {
        try {
          await _receive(m);
        } catch (_) {/* unreadable or old: drop it */}
      }
      if (got.isNotEmpty) await server.ack(k.readBox, got.last.$1);
      if (auto) await _uploadPics();
      for (var i = 0; paired && updateWaiting && i < 40; i++) {
        final p = _print, l = _loud, s = snapshot(), ids = {for (final x in s['love'] as List? ?? const []) x['id']};
        await server.push(k.sendBox, await _locked(s), quiet: map('pair')['loud'] == l || s.keys.every(const {'n', 'm', 'lb'}.contains) && !list('love').any((x) => x['rat'] != null && !'${x['r']}'.startsWith('got:')));
        await _quiet({
          'pair': {...map('pair'), 'sent': p, 'loud': l},
          if (ids.isNotEmpty) 'love': [for (final x in list('love')) ids.contains(x['id']) ? {...x, 'up': true} : x],
        });
      }
      fetchPics().ignore();
      if (syncError != null) {
        syncError = null;
        notifyListeners();
      }
    } on ServerError catch (e) {
      syncError = e.status == 402 ? 'premium' : 'offline';
      notifyListeners();
    }
  }

  // ---------- photos ----------
  Set<String> _pics = {};
  /// The name of a photo on this phone. The server's name for it is longer.
  static String picId(J x) {
    final i = '${x['p']['i']}';
    return i.length < 32 ? 'none' : i.substring(0, 32);
  }

  bool hasPic(J x) => _pics.contains(picId(x));
  final _seen = <String, Future<Uint8List?>>{}; // the last few that were opened
  Future<Uint8List?> pic(J x) {
    final id = picId(x);
    if (!_pics.contains(id)) return Future.value();
    if (_seen.length > 24) _seen.remove(_seen.keys.first);
    return _seen[id] ??= store.getPic(id);
  }

  List<J> get album => [for (final x in allLove) if (x['k'] == 'pic' && hasPic(x)) x];

  /// Kept here first and sent when there is internet. It has a key of its own,
  /// which travels only inside the locked message.
  Future<void> sendPhoto(Uint8List data, {required String type, required int w, required int h, String thumb = '', String caption = '', String? re}) async {
    final id = hex(randomBytes(32));
    await store.putPic(id.substring(0, 32), data);
    _pics.add(id.substring(0, 32));
    // A partner whose app is older sees the camera instead of an empty line.
    await sendLove('pic', caption.isEmpty ? '📷' : caption, extra: {'p': {'i': id, 'k': b64u(randomBytes(32)), 'm': type, 'w': w, 'h': h, 't': thumb}, 'hold': true, 're': ?re});
  }

  /// The photo goes up before the message that opens it. One that cannot go
  /// now does not stop the words around it.
  Future<void> _uploadPics() async {
    final since = map('pair')['since'] as int? ?? 0, at = map('pair')['sat'] as int? ?? 0;
    for (final x in list('love')) {
      if (x['hold'] != true || (at > 0 ? x['at'] < at : x['d'] < since)) continue;
      final data = await pic(x);
      if (data == null) {
        await _love(x['id'], {'hold': null, 'lost': true, 'ok': true});
        continue;
      }
      try {
        await server.putBlob(x['p']['i'], await sealFar(unb64u(x['p']['k']), data, 'photo'));
      } on ServerError catch (e) {
        if (e.offline || e.status == 402) rethrow;
        return; // the server is full or too old: tried again with the next message
      }
      await _love(x['id'], {'hold': null});
    }
  }

  /// Changes one message without waking everything that follows a [put].
  Future<void> _love(String id, J change) async {
    final doc = _docOf(id);
    await _quiet({doc: [for (final x in list(doc)) x['id'] == id ? ({...x, ...change}..removeWhere((_, v) => v == null)) : x]});
    notifyListeners();
  }

  Future<void>? _fetching;
  /// Brings the photos that are talked about but not on this phone yet: from
  /// the partner, or after a restore from my own cloud backup.
  Future<void> fetchPics() => _fetching ??= _fetchPics().whenComplete(() => _fetching = null);
  Future<void> _fetchPics() async {
    if (!server.on) return;
      for (final x in allLove.reversed.toList()) {
        if (x['k'] != 'pic' || x['p'] == null || x['lost'] == true || hasPic(x)) continue;
        Uint8List? data;
        try {
          if (x['out'] == false) data = await unsealFar(unb64u(x['p']['k']), await server.getBlob(x['p']['i']), 'photo');
        } on ServerError catch (e) {
          if (e.status != 404) return; // later
        } catch (_) {/* damaged */}
        final fromPartner = data != null;
        if (data == null && hasVault && map('cloud').isNotEmpty) {
          try {
            final key = Vault.fromJson(map('vault')).key;
            data = await unsealFar(key, await server.getPart(map('cloud')['id'], await Vault.partName(key, picId(x))), 'part');
          } on ServerError catch (e) {
            if (e.status != 404) return;
          } catch (_) {}
        }
        if (data == null) {
          await _love(x['id'], {'lost': true});
          continue;
        }
        await store.putPic(picId(x), data);
        _pics.add(picId(x));
        notifyListeners();
        if (fromPartner) server.dropBlob(x['p']['i']).ignore();
      }
  }

  /// A picture that is only for this phone, such as the chat background.
  Future<void> setOwnPic(String name, Uint8List? data) => store.putPic(name, data);

  // ---------- the open line while the app is on screen ----------
  bool _listening = false, online = false;
  int _line = 0;
  String? _lineBox;
  void Function()? _hangUp;

  /// The mailbox where the next thing for this phone will land.
  Future<String?> _mailbox() async => !server.on ? null
      : auto ? (await _keys()).readBox
      : _d['invite'] != null ? (await Invite.of(unb64u(map('invite')['s']))).boxB
      : null;

  void listen(bool on) {
    if (_listening == on) return;
    _listening = on;
    _lineBox = null;
    _line++;
    _hangUp?.call();
    online = false;
    if (on) _relive().ignore();
  }

  Future<void> _relive() async {
    if (!_listening) return;
    final box = await _mailbox();
    if (box == _lineBox) return;
    _lineBox = box;
    final me = ++_line;
    _hangUp?.call();
    _hangUp = null;
    var wait = 2;
    while (box != null && _listening && me == _line) {
      try {
        final over = Completer<void>();
        final sub = server.live(box).listen((l) {
          if (me != _line) return;
          wait = 2;
          if (!online) {
            online = true;
            notifyListeners();
          }
          if (l.isNotEmpty) (auto ? syncNow() : checkInvite()).ignore();
        }, onError: (_) => over.isCompleted ? null : over.complete(), onDone: () => over.isCompleted ? null : over.complete(), cancelOnError: true);
        // Hanging up must really close the connection, not leave it to time out.
        _hangUp = () {
          sub.cancel().ignore();
          if (!over.isCompleted) over.complete();
        };
        await over.future;
      } catch (_) {/* try again below */}
      if (me != _line) return;
      if (online) {
        online = false;
        notifyListeners();
      }
      await Future<void>.delayed(Duration(seconds: wait));
      wait = wait >= 30 ? 60 : wait * 2;
    }
  }

  // ---------- connecting by link ----------
  J _hello(List<int> pub) => {'v': 1, 'n': name, 'm': mode, 'p': b64u(pub)};
  bool get inviting => _d['invite'] != null && !paired;

  /// A link the partner can tap, wherever they are. The same one is given
  /// until it is used, replaced, or too old.
  Future<String> inviteLink({bool fresh = false}) async {
    var v = map('invite');
    final now = clockNow().millisecondsSinceEpoch;
    if (v.isEmpty || fresh || now - (v['at'] as int) > 6 * 86400000) {
      if (v.isNotEmpty) await cancelInvite();
      v = {'s': b64u(randomBytes(16)), 'k': b64u(randomBytes(32)), 'at': now};
    }
    if (v['up'] != true) {
      final i = await Invite.of(unb64u(v['s']));
      await _net(() async => server.push(i.boxA, await i.lock(_hello(await Invite.publicOf(unb64u(v['k']))), 'A'), quiet: true));
      await put({'invite': {...v, 'up': true}});
    }
    return '${server.base}/j#${v['s']}';
  }

  Future<void> cancelInvite() async {
    final v = map('invite');
    await put({'invite': null});
    if (v.isEmpty) return;
    try {
      final box = (await Invite.of(unb64u(v['s']))).boxA;
      for (final (id, _) in await server.pull(box)) {
        await server.ack(box, id);
      }
    } catch (_) {/* it disappears by itself after 7 days */}
  }

  Future<T> _net<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on ServerError catch (e) {
      throw LinkProblem(e.status == 402 ? 'premium' : 'offline');
    }
  }

  static String? inviteIn(String text) => RegExp(r'(?:humdono://j/?\?d=|/j/?#)([\w-]{22})(?![\w-])').firstMatch(text)?[1];

  /// Who sent this invitation. Nothing changes yet.
  Future<J> readInvite(String secret) async {
    if (!server.on) throw LinkProblem('bad');
    if (map('invite')['s'] == secret) throw LinkProblem('self');
    final Invite i;
    try {
      i = await Invite.of(unb64u(secret));
    } catch (_) {
      throw LinkProblem('bad');
    }
    if (map('join') case {'s': final s, 'them': final Map them} when s == secret) return them.cast<String, dynamic>();
    final got = await _net(() => server.pull(i.boxA));
    if (got.isEmpty) throw LinkProblem('used');
    try {
      return await i.open(got.last.$2, 'A');
    } catch (_) {
      throw LinkProblem('bad');
    }
  }

  Future<void> acceptInvite(String secret) async {
    final them = await readInvite(secret), i = await Invite.of(unb64u(secret));
    // Our answer may arrive although we never hear that it did. Trying again
    // must then give the same answer, or the two phones end up with two keys.
    if (map('join')['s'] != secret) await _quiet({'join': {'s': secret, 'k': b64u(randomBytes(32)), 'them': them}});
    final k = unb64u(map('join')['k']);
    final root = await i.root(private: k, theirs: unb64u(them['p']), side: 'B');
    await _net(() async => server.push(i.boxB, await i.lock(_hello(await Invite.publicOf(k)), 'B')));
    // Used up: from now on nobody else can answer this link.
    final got = await server.pull(i.boxA).catchError((_) => <(int, Uint8List)>[]);
    if (got.isNotEmpty) await server.ack(i.boxA, got.last.$1).catchError((_) {});
    if (inviting) cancelInvite().ignore();
    await _paired(root, 'B', them, await safetyCode(root));
  }

  /// Has the partner opened the link? True once they have.
  Future<bool> checkInvite() async {
    final v = map('invite');
    if (v.isEmpty || !server.on) return false;
    final i = await Invite.of(unb64u(v['s']));
    try {
      for (final (_, m) in await server.pull(i.boxB)) {
        final J them;
        final List<int> root;
        try {
          them = await i.open(m, 'B');
          root = await i.root(private: unb64u(v['k']), theirs: unb64u(them['p']), side: 'A');
        } catch (_) {
          continue;
        }
        final code = await safetyCode(root);
        if (map('invite')['s'] != v['s']) return false; // answered twice, or withdrawn meanwhile
        await _paired(root, 'A', them, code);
        for (final box in [i.boxA, i.boxB]) {
          server.pull(box).then((l) => l.isEmpty ? null : server.ack(box, l.last.$1)).ignore();
        }
        return true;
      }
    } on ServerError catch (_) {}
    return false;
  }

  /// Set when a connection was just made, for the screen that says so.
  bool justPaired = false;
  Future<void> _paired(List<int> root, String side, J them, String code) async {
    justPaired = true;
    await put({
      ..._cut, 'invite': null, 'join': null, 'link': null,
      'pair': {'s': b64u(root), 'side': side, 'v': 2, 'seen': 0, 'since': today, 'sat': clockNow().millisecondsSinceEpoch, 'code': code},
      'peer': {'n': them['n'], 'm': them['m']},
      if (premium) 'settings': {...map('settings'), 'autoSync': true},
      if ((profile['partner'] as String? ?? '').isEmpty) 'profile': {...profile, 'partner': them['n']},
    });
    if (auto) syncNow().ignore();
  }

  /// Any text that has one of our links in it. Returns 'pair' or 'update'.
  Future<String> openLink(String text) async {
    final p = RegExp(r'humdono://p\?d=([\w-]+)').firstMatch(text);
    if (p != null) {
      final J j;
      try {
        j = jsonDecode(utf8.decode(unb64u(p[1]!)));
        if (j['v'] != 1 || unb64u(j['s']).length != 32) throw const FormatException();
      } catch (_) {
        throw LinkProblem('bad');
      }
      if (map('pair')['s'] == j['s']) throw LinkProblem('self');
      await put({
        'panswers': null,
        'pair': {'s': j['s'], 'side': 'B', 'seen': 0, 'since': today}, 'peer': {'n': j['n'], 'm': j['m']},
        if ((profile['partner'] as String? ?? '').isEmpty) 'profile': {...profile, 'partner': j['n']},
      });
      return 'pair';
    }
    final u = RegExp(r'(?:humdono://u\?d=|/u#)([\w-]{40,})').firstMatch(text);
    if (u == null) throw LinkProblem('bad');
    if (!paired) throw LinkProblem('nopair');
    final Uint8List bytes;
    try {
      bytes = unb64u(u[1]!);
    } catch (_) {
      throw LinkProblem('bad');
    }
    await _receive(bytes);
    return 'update';
  }

  Future<void> _receive(Uint8List box) async {
    final J s;
    try {
      s = await (await _keys()).open(box);
    } on LinkProblem {
      rethrow;
    } catch (_) {
      throw LinkProblem('bad');
    }
    final pair = map('pair'), t = s['t'] as int;
    if (t <= (pair['seen'] as int? ?? 0)) throw LinkProblem('old');
    if (s['bye'] == true) return put(_cut);
    final known = {for (final x in list('thanks')) x['id']};
    final fresh = [for (final x in s['thanks'] as List? ?? const []) if (!known.contains(x['id'])) {...(x as Map).cast<String, dynamic>(), 'out': false}];
    final back = {for (final b in s['lb'] as List? ?? const []) (b as List)[0]: b};
    final marks = {for (final m in s['em'] as List? ?? const []) if (m is List && m.length == 2 && (m[1] == null || m[1] is String && (m[1] as String).length <= 40)) m[0]: m[1]};
    J marked(J x) => marks.containsKey(x['id']) ? {...x, 'e2': marks[x['id']]} : x;
    final have = {for (final x in allLove) x['id']}, now = clockNow().millisecondsSinceEpoch;
    final gone = {...List<String>.from(map('lovegone')['v'] ?? const [])};
    final love = [
      for (final x in list('love')) marked(x['out'] == true && back.containsKey(x['id']) ? {...x, 'ok': true, 'r': back[x['id']]![1], 'u': ?back[x['id']]![2]} : x),
      for (final x in s['love'] as List? ?? const []) if (!have.contains(x['id']) && !gone.contains(x['id'])) marked({..._known((x as Map).cast<String, dynamic>()), 'at': (x['at'] as int? ?? now).clamp(0, now), 'got': now, 'out': false}),
    ];
    final theirs = (s['premium'] as Map?)?.cast<String, dynamic>();
    final takePremium = theirs != null && (theirs['until'] as int) > premiumUntil;
    if (takePremium) server.token = theirs['token'];
    await put({
      'pair': {...pair, 'seen': t}, 'peer': {...s, 'at': t}..remove('premium')..remove('chores')..remove('shop')..remove('answers')..remove('thanks')..remove('love')..remove('lb')..remove('em'),
      if (s['love'] != null || back.isNotEmpty || marks.isNotEmpty) 'love': love,
      if (s['answers'] != null) 'panswers': {...map('panswers'), ...(s['answers'] as Map).cast<String, dynamic>()},
      if ((profile['partner'] as String? ?? '').isEmpty) 'profile': {...profile, 'partner': s['n']},
      if (fresh.isNotEmpty) 'thanks': [...list('thanks'), ...fresh],
      if (fresh.isNotEmpty) 'ui': {...map('ui'), 'thanks': true},
      if (s['chores'] != null) 'chores': mergeChores(list('chores'), [for (final c in s['chores']) (c as Map).cast<String, dynamic>()]),
      if (s['shop'] != null) 'shop': mergeChores(list('shop'), [for (final c in s['shop']) (c as Map).cast<String, dynamic>()]),
      if (takePremium) 'premium': theirs,
    });
  }

  /// A photo without a proper name and key is shown as its words only.
  static J _known(J x) {
    bool words(dynamic l, int min) => l is List && l.length >= min && l.length <= 40 && l.every((s) => s is String);
    final q = x['q'];
    if (q != null && !(x['k'] == 'round' && q is List && q.isNotEmpty && q.length <= 40 && q.every((e) => words(e, 3))) || x['k'] == 'round' && q == null) x = {...x, 'k': 'note'}..remove('q');
    if (x['o'] != null && !words(x['o'], 1) || x['k'] == 'choose' && x['o'] == null) x = {...x, if (x['k'] == 'choose') 'k': 'note'}..remove('o');
    if (x['eta'] != null && x['eta'] is! int) x = {...x}..remove('eta');
    final p = x['p'];
    final ok = p is Map && p['i'] is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(p['i']) && p['k'] is String && p['w'] is int && p['h'] is int && p['w'] > 0 && p['h'] > 0;
    return ok ? x : ({...x}..remove('p'));
  }

  /// Latest edit of each chore wins. "Mine" on their phone is "partner's" here.
  static List<J> mergeChores(List<J> mine, List<J> theirs) {
    final m = {for (final c in mine) c['id'] as String: c};
    for (final c in theirs) {
      final old = m[c['id']];
      if (old == null || (c['at'] as int) > (old['at'] as int)) m[c['id']] = {...c, if (c['mine'] != null) 'mine': !(c['mine'] as bool)};
    }
    return m.values.toList();
  }

  /// Saves one shared list item. Removed items stay as a marker for 90 days
  /// so that the partner's phone hears about it.
  Future<void> saveShared(String doc, J c) {
    final t = clockNow().millisecondsSinceEpoch;
    return put({doc: [...list(doc).where((x) => x['id'] != c['id'] && !(x['gone'] == true && t - (x['at'] as int) > 90 * 86400000)), {...c, 'at': t}]});
  }

  Future<void> saveChore(J c) => saveShared('chores', c);
  bool choreDue(J c) => List<int>.from(c['wds'] ?? const []).contains(weekdayOf(today)) || (c['wds'] as List? ?? const []).isEmpty;
  bool choreDone(J c) => c['done'] == today;
  List<J> get shopping => list('shop').where((c) => c['gone'] != true).toList()..sort((a, b) => (a['got'] == true ? 1 : 0) != (b['got'] == true ? 1 : 0) ? (a['got'] == true ? 1 : -1) : (a['title'] as String).compareTo(b['title']));
  List<J> get chores => list('chores').where((c) => c['gone'] != true).toList()..sort((a, b) => (a['title'] as String).compareTo(b['title']));
  Future<void> thank(String text) => put({'thanks': [...list('thanks'), {'id': hex(randomBytes(8)), 'd': today, 'at': clockNow().millisecondsSinceEpoch, 'x': text, 'out': true}]});

  // ---------- love ----------
  /// Sends one small thing. Kinds: touch, note, poem, coupon, letter.
  /// [open] seals a letter until a day, [when] labels it "open when…".
  /// [extra] holds a sticker id `s`, wish ids `i`, or an arrival time `eta`.
  Future<void> sendLove(String kind, String text, {String? by, int? open, String? when, J extra = const {}}) => put({
        ..._archive(), 'love': [..._recent(), {'id': hex(randomBytes(6)), 'd': today, 'at': _nextAt(), 'k': kind, 'x': text, 'by': ?by, 'op': ?open, 'w': ?when, ...extra, 'out': true}],
      });
  /// Now, but never before the message above it or the connection itself, so a
  /// clock that was set back can neither shuffle the chat nor hold a message.
  int _nextAt() => [clockNow().millisecondsSinceEpoch, map('pair')['sat'] as int? ?? 0, (list('love').lastOrNull?['at'] as int? ?? 0) + 1].reduce((a, b) => a > b ? a : b);
  Future<void> editLove(String id, J change) {
    final doc = _docOf(id);
    return put({doc: [for (final x in list(doc)) x['id'] == id ? {...x, ...change} : x]});
  }

  // Everything is kept, but a list that is written again with every message
  // must stay short. Old ones move into "love:0", "love:1" and so on.
  static const _keep = 300, _chunk = 200;
  List<String> get _oldDocs => _d.keys.where((k) => k.startsWith('love:')).toList()..sort((a, b) => int.parse(a.substring(5)) - int.parse(b.substring(5)));
  String _docOf(String id) => list('love').any((x) => x['id'] == id) ? 'love' : _oldDocs.firstWhere((k) => list(k).any((x) => x['id'] == id), orElse: () => 'love');
  Set<String> get _toArchive {
    final l = list('love');
    if (l.length < _keep + _chunk) return const {};
    bool settled(J x) => !const {'letter', 'coupon'}.contains(x['k']) && (x['out'] == true ? x['ok'] == true || x['d'] <= today - 30 : x['seen'] != null);
    final ids = [for (final x in l.take(l.length - _keep)) if (settled(x)) x['id'] as String];
    return ids.length < _chunk ~/ 2 ? const {} : ids.toSet();
  }

  J _archive() {
    final ids = _toArchive;
    return ids.isEmpty ? {} : {'love:${_oldDocs.isEmpty ? 0 : int.parse(_oldDocs.last.substring(5)) + 1}': [for (final x in list('love')) if (ids.contains(x['id'])) x]};
  }

  List<J> _recent() {
    final ids = _toArchive;
    return [for (final x in list('love')) if (!ids.contains(x['id'])) x];
  }

  List<J>? _allLove, _timeline;
  List<J> get allLove => _allLove ??= [for (final k in _oldDocs) ...list(k), ...list('love')];
  J? loveOf(String? id) => id == null ? null : allLove.where((x) => x['id'] == id).firstOrNull;

  /// Everything the two have said to each other, oldest first: messages,
  /// GIFs, requests, thanks, and the answers to the daily question.
  List<J> get timeline => _timeline ??= () {
        int noon(int d) => atTime(d, 720).millisecondsSinceEpoch;
        // Answers belong to the card of their round. Theirs bring that card
        // down again, or nobody would see that they came.
        final rounds = {for (final x in allLove) if (x['k'] == 'round') x['id']}, came = {for (final x in allLove) if (x['k'] == 'picks' && x['out'] == false) x['re']: x};
        final all = [
          for (final x in allLove)
            if (x['k'] == 'round' && x['out'] == true && came[x['id']] != null) {...x, 'at': came[x['id']]!['at'], 'd': came[x['id']]!['d'], 'got': ?came[x['id']]!['got']}
            else if (x['k'] == 'picks' ? !rounds.contains(x['re']) : x['k'] != 'way' || x['x'] != null) x,
          for (final t in list('thanks')) {...t, 'k': 'thanks', 'at': t['at'] ?? noon(t['d']), 'ok': true},
          for (final (doc, out) in const [('answers', true), ('panswers', false)])
            for (final e in map(doc).entries)
              {...(e.value as Map).cast<String, dynamic>(), 'k': 'answer', 'id': '$doc${e.key}', 'd': int.parse(e.key), 'at': e.value['at'] ?? noon(int.parse(e.key)), 'out': out, 'ok': true, if (!out && answerOn(int.parse(e.key)) == null) 'hide': true},
        ];
        // Two with the same time stay in the order they came.
        final at = [for (var i = 0; i < all.length; i++) i]..sort((a, b) => all[a]['at'] == all[b]['at'] ? a - b : (all[a]['at'] as int) - (all[b]['at'] as int));
        return [for (final i in at) all[i]];
      }();

  /// Everything on the chat screen counts as read once it is looked at.
  Future<void> markSeen() async {
    final ids = {for (final x in newLove) if (x['k'] != 'letter') x['id']}; // a letter is opened by hand
    if (ids.isNotEmpty) await put({'love': [for (final x in list('love')) ids.contains(x['id']) ? {...x, 'seen': today} : x]});
  }
  /// Removed ids are remembered, or a repeated link would bring them back.
  Future<void> dropLove(String id) async {
    final x = loveOf(id);
    if (x?['k'] == 'round') {
      for (final y in [for (final y in allLove) if (y['k'] == 'picks' && y['re'] == id) y['id'] as String]) {
        await _dropLove(y);
      }
    }
    await _dropLove(id);
    if (x?['k'] == 'pic' && x?['p'] != null) {
      await store.putPic(picId(x!), null);
      _pics.remove(picId(x));
    }
  }

  Future<void> _dropLove(String id) => put({
        _docOf(id): list(_docOf(id)).where((x) => x['id'] != id).toList(),
        'lovegone': {'v': [...(map('lovegone')['v'] as List? ?? const []), id].reversed.take(400).toList().reversed.toList()},
      });
  // ---------- emoji ----------
  /// The row that opens on a long press. Up to eight, chosen by the person.
  List<String> get quick => List<String>.from(map('emoji')['quick'] ?? const ['❤️', '🤗', '😄', '😍', '😘', '😢', '🔥']);
  List<String> get recentEmoji => List<String>.from(map('emoji')['recent'] ?? const []);
  Future<void> setQuick(List<String>? l) => put({'emoji': {...map('emoji'), 'quick': l}});
  Future<void> usedEmoji(String e) => _quiet({'emoji': {...map('emoji'), 'recent': [e, ...recentEmoji.where((x) => x != e)].take(32).toList()}});

  Future<void> reactLove(String id, String? r) => editLove(id, {'r': r, 'rat': clockNow().millisecondsSinceEpoch});
  /// An emoji of my own on any message, mine too. It lies beside `r`, which is
  /// the receiver's answer, so both people can have one on the same message.
  Future<void> markLove(String id, String? e) => editLove(id, {'e1': e, 'e1at': clockNow().millisecondsSinceEpoch});
  Future<void> useCoupon(String id) => editLove(id, {'u': today, 'rat': clockNow().millisecondsSinceEpoch});
  bool sealed(J x) => x['op'] != null && (x['op'] as int) > today;

  /// Arrived, not opened yet, and not waiting for a day or a mood.
  List<J> get newLove => [for (final x in list('love')) if (x['out'] == false && x['seen'] == null && !sealed(x) && x['w'] == null && !_stale(x)) x];
  /// "On my way" means nothing the next day.
  bool _stale(J x) => x['k'] == 'way' && x['d'] < today;

  /// A way home that is still going on: the last word on it from one side.
  J? tripOf(bool out) {
    final now = clockNow().millisecondsSinceEpoch, x = list('love').where((x) => x['out'] == out && x['k'] == 'way' && x['x'] != null && !const {'ask', 'busy'}.contains(x['st']) && now - (x['at'] as int) < 4 * 3600000).lastOrNull;
    return x == null || !(const {'left', 'delay', 'near'}.contains(x['st']) || x['st'] == null && x['eta'] != null) ? null : x;
  }

  /// How much of the way is done by the clock, and the minutes that are left.
  ({double part, int? left}) tripTime(J x) {
    if (x['eta'] is! int) return (part: .4, left: null);
    final now = clockNow(), at = x['at'] as int, sent = DateTime.fromMillisecondsSinceEpoch(at);
    var start = at;
    for (final y in list('love').reversed) {
      if (y['k'] != 'way' || y['out'] != x['out'] || (y['at'] as int) > at || at - (y['at'] as int) > 4 * 3600000) continue;
      if (y['st'] == 'left') start = y['at'];
      if (y['id'] != x['id'] && !const {'delay', 'near'}.contains(y['st'])) break;
    }
    final end = at + ((x['eta'] as int) - sent.hour * 60 - sent.minute + 1440) % 1440 * 60000, left = end - now.millisecondsSinceEpoch;
    return (part: end <= start ? .9 : ((now.millisecondsSinceEpoch - start) / (end - start)).clamp(0.0, .93), left: left <= 0 ? 0 : (left / 60000).ceil());
  }

  /// One side's answers to a round, or null while there are none.
  List<int>? picksOf(String round, bool out) {
    final x = allLove.where((x) => x['k'] == 'picks' && x['re'] == round && x['out'] == out).lastOrNull, n = (loveOf(round)?['q'] as List?)?.length, v = '${x?['v'] ?? ''}';
    return x == null || v.length != n || v.contains(RegExp('[^01]')) ? null : [for (final c in v.split('')) int.parse(c)];
  }

  /// A round that is half played, so that it goes on where it was left.
  List<int> playOf(String round) => [for (final c in '${map('play')[round] ?? ''}'.split('')) ?int.tryParse(c)];
  Future<void> setPlay(String round, List<int>? v) => _quiet({'play': {...map('play'), round: v?.join()}..removeWhere((_, v) => v == null)});

  /// What was asked for most often, by the ids of the wish list.
  List<String> oftenAsked(String type) {
    final n = <String, int>{};
    for (final x in allLove) {
      if (x['out'] == true && (x['k'] == type || type == 'cook' && x['k'] == 'choose')) {
        for (final i in x['i'] as List? ?? const []) {
          n['$i'] = (n['$i'] ?? 0) + 1;
        }
      }
    }
    return ([for (final e in n.entries) if (e.value > 1) e.key]..sort((a, b) => n[b]! - n[a]!)).take(6).toList();
  }

  /// The partner's latest word on coming home, today only.
  J? get peerWay => list('love').where((x) => x['out'] == false && x['k'] == 'way' && !_stale(x)).lastOrNull;

  /// Things the partner asked for that are still to be brought.
  List<J> get toBring => [for (final x in list('love')) if (x['out'] == false && x['k'] == 'bring' && x['d'] >= today - 1 && !const {'got', 'no'}.contains(x['r'])) x];
  bool get sentLoveToday => allLove.any((x) => x['out'] == true && x['d'] == today);

  // ---------- backup ----------
  bool get hasVault => _d['vault'] != null;
  J _backupDocs() => {for (final e in _d.entries) if (!_localOnly.contains(e.key)) e.key: e.value};

  /// Returns the recovery code, which is shown once and never stored.
  Future<String> makeVault(String password) async {
    final (v, code) = await Vault.create(password);
    await put({'vault': v.toJson()});
    return code;
  }

  Future<Uint8List> backupFile() async {
    final f = await Vault.fromJson(map('vault')).pack(_backupDocs());
    await _quiet({'ui': {...map('ui'), 'backup': today}});
    return f;
  }

  bool get backupDue => careCount + periods.length >= 3 && today - (map('ui')['backup'] as int? ?? map('ui')['first'] as int? ?? today) >= 30;

  /// Everything in one file on this phone, photos included.
  Future<void> writeBackup(String path) async {
    final f = await File(path).open(mode: FileMode.write), key = Vault.fromJson(map('vault')).key;
    Future<void> block(List<int> b) async {
      await f.writeFrom((ByteData(4)..setUint32(0, b.length)).buffer.asUint8List());
      await f.writeFrom(b);
    }

    try {
      await f.writeFrom(utf8.encode(_magic));
      await block(await Vault.fromJson(map('vault')).pack(_backupDocs()));
      for (final id in {for (final x in album) picId(x)}) {
        final p = await store.getPic(id);
        if (p == null) continue;
        await f.writeFrom(utf8.encode(id));
        await block(await sealFar(key, p, 'pic $id'));
      }
    } finally {
      await f.close();
    }
    await _quiet({'ui': {...map('ui'), 'backup': today}});
    notifyListeners();
  }

  static const _magic = 'HUMDONO2';

  /// Opens a file of [writeBackup], or an older one without photos.
  Future<void> readBackup(String path, String secret) async {
    final f = await File(path).open();
    try {
      final size = await f.length();
      Future<Uint8List> take(int n) async {
        final b = n < 0 || n > size ? Uint8List(0) : await f.read(n);
        return b.length == n ? b : throw const FormatException('cut short');
      }

      Future<Uint8List> block() async => take(ByteData.sublistView(await take(4)).getUint32(0));
      if (size < 8 || utf8.decode(await take(8), allowMalformed: true) != _magic) {
        await f.setPosition(0);
        await restore(await take(size), secret);
        return fetchPics().ignore(); // a copy from the server has its photos there
      }
      await restore(await block(), secret);
      final key = Vault.fromJson(map('vault')).key;
      while (await f.position() < size) {
        final String id;
        final Uint8List data;
        try {
          id = utf8.decode(await take(32));
          data = await unsealFar(key, await block(), 'pic $id');
        } catch (_) {
          break; // the words are safe; the rest of a damaged file is not worth losing them
        }
        await store.putPic(id, data);
        _pics.add(id);
      }
      notifyListeners();
    } finally {
      await f.close();
    }
  }

  /// Several times a day at most, and only while the owner wants it.
  void backupIfDue() {
    final at = map('cloud')['at'] as int? ?? 0, now = clockNow().millisecondsSinceEpoch;
    if (setting('autoBackup', false) && hasVault && premium && (now - at).abs() > 6 * 3600000) cloudBackup().catchError((_) {}).ignore();
  }

  /// Where this phone's backup lives on the server.
  Future<J> _place() async {
    if (map('cloud').isEmpty) await _quiet({'cloud': {'id': randomCode(16), 'w': hex(randomBytes(32))}});
    return map('cloud');
  }

  // ---------- login: an email and a password instead of a backup ID ----------
  String get loginEmail => map('account')['email'] ?? '';
  static Future<String> _loginWrite(String w) async => hex(await hkdf(utf8.encode(w), 'account'));

  /// Makes the login, or changes its email or password. Returns the new
  /// recovery code. The key stays the same, so nothing has to go up again.
  Future<String> makeLogin(String email, String password) async {
    final c = await _place();
    final (v, code) = await Vault.create(password, key: hasVault ? Vault.fromJson(map('vault')).key : null);
    await server.putLogin(await _loginWrite(c['w']), {
      'email': email.trim().toLowerCase(), 'h': v.header,
      'pass': await Vault.passProof(password, v.header['salt']), 'code': await Vault.codeProof(code),
      'box': b64u(await seal(v.key, utf8.encode(jsonEncode({'id': c['id'], 'w': c['w']})), 'account')),
    });
    await put({'vault': v.toJson(), 'account': {'email': email.trim().toLowerCase()}, 'settings': {...map('settings'), 'autoBackup': true}});
    await cloudBackup().catchError((_) {}); // tried again by itself
    return code;
  }

  /// [secret] is the password, or the recovery code, which needs no email.
  Future<void> login(String email, String secret) async {
    email = email.trim().toLowerCase();
    J? r;
    if (cleanCode(secret).length == 20) {
      try {
        r = await server.login({'code': await Vault.codeProof(secret)});
      } on ServerError catch (e) {
        if (e.status != 401) rethrow;
      }
    }
    if (r == null) {
      if (email.isEmpty) throw WrongPassword();
      try {
        r = await server.login({'email': email, 'pass': await Vault.passProof(secret, await server.loginSalt(email))});
      } on ServerError catch (e) {
        throw e.status == 401 ? WrongPassword() : e;
      }
    }
    final key = await Vault.open(r['h'], secret);
    final J place = jsonDecode(utf8.decode(await unseal(key, unb64u(r['box']), 'account')));
    final docs = await _whole(await Vault.unpack(await server.getBackup(place['id']), '', key: key));
    // The password may be newer than the backup itself.
    await _restored({...docs, 'vault': Vault(key, r['h']).toJson(), 'account': {'email': r['email']}, 'cloud': {...?(docs['cloud'] as Map?), ...place}});
    fetchPics().ignore();
  }

  /// A copy from the server names its older messages; they lie beside it.
  Future<J> _whole(J docs) async {
    final parts = docs['parts'] as Map? ?? const {};
    if (parts.isEmpty) return docs;
    final key = Vault.fromJson((docs['vault'] as Map).cast<String, dynamic>()).key, id = (docs['cloud'] as Map)['id'] as String;
    final older = <String, dynamic>{};
    for (final e in parts.entries) {
      older[e.key] = jsonDecode(utf8.decode(await unsealFar(key, await server.getPart(id, e.value), 'part')));
    }
    return {...docs, ...older}..remove('parts');
  }

  Future<void>? _backing;
  Future<void> cloudBackup() => _backing ??= _cloudBackup().whenComplete(() => _backing = null);

  /// The words go up whole. Photos and older messages go up once each.
  Future<void> _cloudBackup() async {
    final c = await _place();
    final String id = c['id'], w = c['w'];
    final vault = Vault.fromJson(map('vault'));
    String? problem;
    try {
      if (loginEmail.isNotEmpty) {
        try {
          await server.seenLogin(await _loginWrite(w));
        } on ServerError catch (e) {
          if (e.status == 404) await put({'account': null, 'ui': {...map('ui')}..['askLogin'] = null}); // Today asks for a new one
        }
      }
      if (c['at'] == null) await server.putBackup(id, w, await vault.pack({..._backupDocs()}..removeWhere((k, _) => k.startsWith('love:'))));
      Set<String>? there;
      try {
        there = await server.parts(id, w);
      } on ServerError catch (e) {
        if (e.status != 404) rethrow; // an older server takes one file only
      }
      final docs = _backupDocs(), keep = <String>{}, names = <String, String>{};
      if (there != null) {
        for (final k in _oldDocs) {
          final text = jsonEncode(docs.remove(k)), name = names[k] = await Vault.partName(vault.key, '$k ${hex(await hkdf(utf8.encode(text), 'text'))}');
          keep.add(name);
          if (!there.contains(name)) await server.putPart(id, w, name, await sealFar(vault.key, utf8.encode(text), 'part'));
        }
      }
      await server.putBackup(id, w, await vault.pack({...docs, if (names.isNotEmpty) 'parts': names}));
      if (there != null) {
        for (final x in album.reversed) {
          final name = await Vault.partName(vault.key, picId(x));
          keep.add(name);
          if (there.contains(name) || problem != null) continue;
          final data = await pic(x);
          if (data == null) continue;
          try {
            await server.putPart(id, w, name, await sealFar(vault.key, data, 'part'));
          } on ServerError catch (e) {
            if (e.status != 507) rethrow;
            problem = 'full'; // the words and the newest photos are safe
          }
        }
        // A photo that is not on this phone may live only there: after a
        // restore nothing is thrown away until all of them are back.
        final waiting = allLove.any((x) => x['k'] == 'pic' && x['p'] != null && !hasPic(x) && x['lost'] != true);
        for (final name in waiting ? const <String>{} : there.difference(keep)) {
          await server.dropPart(id, w, name);
        }
      }
      await _quiet({'cloud': {...map('cloud'), 'at': clockNow().millisecondsSinceEpoch, 'err': ?problem}..removeWhere((k, _) => k == 'err' && problem == null), 'ui': {...map('ui'), 'backup': today}});
      notifyListeners();
    } on ServerError catch (e) {
      if (!e.offline) await _quiet({'cloud': {...map('cloud'), 'err': '${e.status}'}});
      notifyListeners();
      rethrow;
    }
  }

  Future<void> restoreCloud(String id, String secret) async {
    await _restored(await _whole(await Vault.unpack(await server.getBackup(id), secret)));
    fetchPics().ignore();
  }

  Future<void> cloudDelete() async {
    final c = map('cloud');
    await server.deleteBackup(c['id'], c['w']);
    try {
      await server.dropLogin(await _loginWrite(c['w']));
    } on ServerError catch (e) {
      if (e.status != 404) rethrow; // an older server has no logins
    }
    await put({'cloud': null, 'account': null, 'settings': {...map('settings'), 'autoBackup': false}});
  }

  Future<void> restore(List<int> file, String secret) async {
    await _restored(await _whole(await Vault.unpack(file, secret)));
  }

  Future<void> _restored(J docs) async {
    if (docs['profile'] is! Map) throw const FormatException('not a backup');
    docs.removeWhere((k, _) => _localOnly.contains(k));
    // A folder chosen on another phone means nothing here.
    docs['settings'] = {...?(docs['settings'] as Map?)?.cast<String, dynamic>()}..removeWhere((k, _) => k.startsWith('folder'));
    final keep = {for (final k in _localOnly) if (_d[k] != null) k: _d[k]};
    // Photos stay until the new words are in: the same ones may be needed again.
    for (final k in (await store.readAll()).keys.toSet().difference({...keep.keys, ...docs.keys})) {
      await store.write({k: null});
    }
    _d.clear();
    server.token = (docs['premium'] as Map?)?['token'];
    await put({...keep, ...docs});
    final wanted = {for (final x in allLove) if (x['k'] == 'pic' && x['p'] != null) picId(x)};
    for (final id in _pics.difference(wanted).where((x) => x.length == 32)) {
      await store.putPic(id, null);
    }
    _pics = _pics.intersection(wanted);
    await reschedule();
  }

  Future<void> eraseAll() async {
    _t?.cancel();
    _allLove = _timeline = null;
    drafts.clear();
    replyTo.value = null;
    _d.clear();
    _pics = {};
    _seen.clear();
    server.token = null;
    await store.wipe();
    await notify.replaceAll(const []);
    await _watch.set();
    _relive().ignore();
    notifyListeners();
  }
}

String isoWeek(int day) {
  final thu = day - weekdayOf(day) + 4, y = dateOf(thu).year;
  final n = (thu - dayOf(DateTime(y))) ~/ 7 + 1;
  return '$y-W${n.toString().padLeft(2, '0')}';
}

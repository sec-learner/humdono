import 'dart:async';
import 'dart:convert';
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
import 'services/notify.dart';
import 'services/server.dart';
import 'services/watch.dart';

typedef J = Map<String, dynamic>;

/// What a partner may be shown. Everything starts off.
const shareKeys = ['phase', 'range', 'symptoms', 'need', 'work', 'day', 'preg', 'chores', 'shop', 'dates', 'meds', 'info', 'care'];

/// Never leaves the phone in any backup or update.
const _localOnly = {'content', 'lock', 'plan', 'stats'};

class LinkProblem implements Exception {
  final String code; // bad | self | old | nopair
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

  // ---------- storage ----------
  J map(String k) => (_d[k] as Map?)?.cast<String, dynamic>() ?? {};
  List<J> list(String k) => [for (final x in (_d[k] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
  Future<void> put(J docs) async {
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
      if (setting('autoSync', false)) syncNow().ignore();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> load(String bundledContent) async {
    (await store.readAll()).forEach((k, v) => _d[k] = jsonDecode(v));
    final seed = Content(jsonDecode(bundledContent));
    content = seed;
    if (_d['content'] != null) {
      try {
        content = Content(map('content'));
      } catch (_) {}
    }
    server.token = map('premium')['token'];
  }

  Future<void> refreshContent() async {
    if (!server.on) return;
    try {
      final j = await server.content(content.version);
      if (j == null) return;
      content = Content(j);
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
  Future<void> answer(String text) => put({'answers': {...map('answers'), '$today': {'q': question!.id, 'x': text, 't': question!.text.get(hindi)}}});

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
      loveOut: list('love').where((x) => x['out'] == true && inM(x['d'])).length,
      loveIn: list('love').where((x) => x['out'] == false && inM(x['d'])).length,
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
    if (setting('autoSync', false)) syncNow().ignore();
    if (setting('autoBackup', false) && ui['backup'] != today) cloudBackup().ignore();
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
      if (!setting('festivals', true)) break;
      final day = eventDay(e);
      if (day == null || !atTime(day - 3, 10 * 60).isAfter(now)) continue;
      out.add(Alarm('event|${e.id}', atTime(day - 3, 10 * 60), tr('3 din baad: ${e.title.get(hindi)}', 'In 3 days: ${e.title.get(hindi)}'), e.body.get(hindi), payload: 'reminder'));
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
    final d = dayOf(e.date);
    return d >= today ? d : null;
  }

  Future<void> reschedule() async {
    if (!onboarded) return;
    if (server.on && paired && setting('autoSync', false)) {
      _watch.set(url: '${server.base}/api/v1/relay/${(await _keys()).readBox}?peek=1', title: tr('Partner ka naya update', 'New update from your partner'), body: tr('App khol kar dekho.', 'Open the app to see it.')).ignore();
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
    if (server.on && setting('autoSync', false)) {
      try {
        final k = await _keys();
        await server.push(k.sendBox, await k.lock({'t': clockNow().millisecondsSinceEpoch, 'bye': true}));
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
      if (shares('symptoms') && periodOn && (log['sym'] as List? ?? const []).isNotEmpty) 'sym': {'d': today, 'v': log['sym']},
      if (shares('need') && log['need'] != null) 'need': {'d': today, 'v': log['need']},
      if (shares('day') && (log['day'] as List? ?? const []).isNotEmpty) 'day': {'d': today, 'v': log['day']},
      if (shares('work') && w.isNotEmpty) 'work': {for (final k in ['days', 'start', 'end', 'leave', 'before', 'off']) k: w[k]},
      if (shares('chores')) 'chores': list('chores'),
      if (shares('care')) 'care': _doneDays.where((d) => d > today - 14).toList()..sort(),
      if (list('thanks').any((t) => t['out'] == true && t['d'] > today - 14 && t['d'] >= since)) 'thanks': [for (final t in list('thanks').where((t) => t['out'] == true && t['d'] > today - 14 && t['d'] >= since)) {'id': t['id'], 'd': t['d'], 'x': t['x']}],
      if (_loveOut(since).isNotEmpty) 'love': [for (final x in _loveOut(since)) {for (final k in ['id', 'd', 'at', 'k', 'x', 'by', 'op', 'w', 's', 'i', 'eta']) if (x[k] != null) k: x[k]}],
      // "Got it" for each, so the sender's phone stops repeating it. The
      // sender is never told: only a reaction, which is a choice, is shown.
      if (_loveIn(since).isNotEmpty) 'lb': [for (final x in _loveIn(since)) [x['id'], x['r'], x['u']]],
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

  static List<J> _last(List<J> l, int n) => l.length > n ? l.sublist(l.length - n) : l;
  List<J> _loveOut(int since) => _last([for (final x in list('love')) if (x['out'] == true && x['ok'] != true && x['d'] >= since && x['d'] > today - 30 && !_stale(x)) x], 8);
  List<J> _loveIn(int since) => _last([for (final x in list('love')) if (x['out'] == false && x['d'] >= since && x['d'] > today - 30) x], 20);

  /// Changes only when the partner has something to look at.
  String get _loud {
    // These move on their own from day to day; nobody did anything.
    final s = snapshot()..removeWhere((k, _) => const {'lb', 'love', 'phases', 'range', 'care', 'premium'}.contains(k));
    final last = list('love').fold(0, (int n, x) => [n, if (x['out'] == true) x['at'] as int, x['rat'] as int? ?? 0].reduce((a, b) => a > b ? a : b));
    return '${mix(jsonEncode(s))}.$last';
  }

  String get _print => '${mix(jsonEncode(snapshot()))}';
  /// Something beyond my name would reach the partner.
  bool get sharesAnything => snapshot().length > 2 || map('pair')['sent'] != null;
  bool get updateWaiting => paired && map('pair')['sent'] != _print;

  Future<Uint8List> _locked() async => (await _keys()).lock({'t': clockNow().millisecondsSinceEpoch, ...snapshot()});
  Future<String> updateLink() async {
    final d = b64u(await _locked());
    return server.on ? '${server.base}/u#$d' : 'humdono://u?d=$d';
  }

  Future<void> markSent() => _quiet({'pair': {...map('pair'), 'sent': _print}});
  Future<void> _quiet(J docs) async {
    docs.forEach((k, v) => _d[k] = v);
    await store.write({for (final e in docs.entries) e.key: jsonEncode(e.value)});
    notifyListeners();
  }

  bool _syncing = false;
  String? syncError;
  Future<void> syncNow() async {
    if (!server.on || !paired || _syncing) return;
    _syncing = true;
    try {
      final k = await _keys();
      final got = await server.pull(k.readBox);
      for (final (_, m) in got) {
        try {
          await _receive(m);
        } catch (_) {/* unreadable or old: drop it */}
      }
      if (got.isNotEmpty) await server.ack(k.readBox, got.last.$1);
      if (paired && updateWaiting) {
        final p = _print, l = _loud;
        await server.push(k.sendBox, await _locked(), quiet: map('pair')['loud'] == l || snapshot().keys.every(const {'n', 'm', 'lb'}.contains) && !list('love').any((x) => x['rat'] != null));
        await _quiet({'pair': {...map('pair'), 'sent': p, 'loud': l}});
      }
      syncError = null;
    } on ServerError catch (e) {
      syncError = e.status == 402 ? 'premium' : 'offline';
      notifyListeners();
    } finally {
      _syncing = false;
    }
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
    final have = {for (final x in list('love')) x['id']};
    final gone = {...List<String>.from(map('lovegone')['v'] ?? const [])};
    final love = [
      for (final x in list('love')) x['out'] == true && back.containsKey(x['id']) ? {...x, 'ok': true, 'r': ?back[x['id']]![1], 'u': ?back[x['id']]![2]} : x,
      for (final x in s['love'] as List? ?? const []) if (!have.contains(x['id']) && !gone.contains(x['id'])) {...(x as Map).cast<String, dynamic>(), 'out': false},
    ];
    final theirs = (s['premium'] as Map?)?.cast<String, dynamic>();
    final takePremium = theirs != null && (theirs['until'] as int) > premiumUntil;
    if (takePremium) server.token = theirs['token'];
    await put({
      'pair': {...pair, 'seen': t}, 'peer': {...s, 'at': t}..remove('premium')..remove('chores')..remove('shop')..remove('answers')..remove('thanks')..remove('love')..remove('lb'),
      if (s['love'] != null || back.isNotEmpty) 'love': love,
      if (s['answers'] != null) 'panswers': {...map('panswers'), ...(s['answers'] as Map).cast<String, dynamic>()},
      if ((profile['partner'] as String? ?? '').isEmpty) 'profile': {...profile, 'partner': s['n']},
      if (fresh.isNotEmpty) 'thanks': [...list('thanks'), ...fresh],
      if (fresh.isNotEmpty) 'ui': {...map('ui'), 'thanks': true},
      if (s['chores'] != null) 'chores': mergeChores(list('chores'), [for (final c in s['chores']) (c as Map).cast<String, dynamic>()]),
      if (s['shop'] != null) 'shop': mergeChores(list('shop'), [for (final c in s['shop']) (c as Map).cast<String, dynamic>()]),
      if (takePremium) 'premium': theirs,
    });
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
  Future<void> thank(String text) => put({'thanks': [...list('thanks'), {'id': hex(randomBytes(8)), 'd': today, 'x': text, 'out': true}]});

  // ---------- love ----------
  /// Sends one small thing. Kinds: touch, note, poem, coupon, letter.
  /// [open] seals a letter until a day, [when] labels it "open when…".
  /// [extra] holds a sticker id `s`, wish ids `i`, or an arrival time `eta`.
  Future<void> sendLove(String kind, String text, {String? by, int? open, String? when, J extra = const {}}) => put({
        'love': [...list('love'), {'id': hex(randomBytes(6)), 'd': today, 'at': clockNow().millisecondsSinceEpoch, 'k': kind, 'x': text, 'by': ?by, 'op': ?open, 'w': ?when, ...extra, 'out': true}],
      });
  Future<void> editLove(String id, J change) => put({'love': [for (final x in list('love')) x['id'] == id ? {...x, ...change} : x]});
  /// Removed ids are remembered, or a repeated link would bring them back.
  Future<void> dropLove(String id) => put({
        'love': list('love').where((x) => x['id'] != id).toList(),
        'lovegone': {'v': [...(map('lovegone')['v'] as List? ?? const []), id].reversed.take(60).toList().reversed.toList()},
      });
  Future<void> reactLove(String id, String r) => editLove(id, {'r': r, 'rat': clockNow().millisecondsSinceEpoch});
  Future<void> useCoupon(String id) => editLove(id, {'u': today, 'rat': clockNow().millisecondsSinceEpoch});
  bool sealed(J x) => x['op'] != null && (x['op'] as int) > today;

  /// Arrived, not opened yet, and not waiting for a day or a mood.
  List<J> get newLove => [for (final x in list('love')) if (x['out'] == false && x['seen'] == null && !sealed(x) && x['w'] == null && !_stale(x)) x];
  /// "On my way" means nothing the next day.
  bool _stale(J x) => x['k'] == 'way' && x['d'] < today;

  /// The partner's latest word on coming home, today only.
  J? get peerWay => list('love').where((x) => x['out'] == false && x['k'] == 'way' && !_stale(x)).lastOrNull;

  /// Things the partner asked for that are still to be brought.
  List<J> get toBring => [for (final x in list('love')) if (x['out'] == false && x['k'] == 'bring' && x['d'] >= today - 1 && !const {'got', 'no'}.contains(x['r'])) x];
  bool get sentLoveToday => list('love').any((x) => x['out'] == true && x['d'] == today);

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

  Future<void> cloudBackup() async {
    var c = map('cloud');
    if (c.isEmpty) {
      c = {'id': randomCode(16), 'w': hex(randomBytes(32))};
      await _quiet({'cloud': c});
    }
    await server.putBackup(c['id'], c['w'], await backupFile());
    await _quiet({'cloud': {...c, 'at': clockNow().millisecondsSinceEpoch}});
  }

  Future<void> cloudDelete() async {
    final c = map('cloud');
    await server.deleteBackup(c['id'], c['w']);
    await put({'cloud': null, 'settings': {...map('settings'), 'autoBackup': false}});
  }

  Future<void> restore(List<int> file, String secret) async {
    final docs = await Vault.unpack(file, secret);
    if (docs['profile'] is! Map) throw const FormatException('not a backup');
    docs.removeWhere((k, _) => _localOnly.contains(k));
    final keep = {for (final k in _localOnly) if (_d[k] != null) k: _d[k]};
    await store.wipe();
    _d.clear();
    server.token = (docs['premium'] as Map?)?['token'];
    await put({...keep, ...docs});
    await reschedule();
  }

  Future<void> eraseAll() async {
    _t?.cancel();
    _d.clear();
    server.token = null;
    await store.wipe();
    await notify.replaceAll(const []);
    await _watch.set();
    notifyListeners();
  }
}

String isoWeek(int day) {
  final thu = day - weekdayOf(day) + 4, y = dateOf(thu).year;
  final n = (thu - dayOf(DateTime(y))) ~/ 7 + 1;
  return '$y-W${n.toString().padLeft(2, '0')}';
}

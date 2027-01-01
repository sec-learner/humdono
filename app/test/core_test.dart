import 'dart:typed_data';
import 'package:flutter/foundation.dart' show listEquals;
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:ui' show Color, Offset;
import 'package:humdono/core/marks.dart';
import 'package:humdono/core/movie.dart';
import 'package:humdono/core/photo.dart';
import 'package:image/image.dart' as img;
import 'package:humdono/app_state.dart';
import 'package:humdono/ui/labels.dart';
import 'package:humdono/core/alarms.dart';
import 'package:humdono/core/content.dart';
import 'package:humdono/core/crypto.dart';
import 'package:humdono/core/cycle.dart';
import 'package:humdono/core/insights.dart';
import 'package:humdono/core/dates.dart';
import 'package:humdono/core/nudges.dart';
import 'package:humdono/core/store.dart';
import 'package:humdono/core/tasks.dart';
import 'package:humdono/services/notify.dart';
import 'package:humdono/services/server.dart';
import 'package:humdono/services/store_native.dart';

final seed = File('assets/content.json').readAsStringSync();
final content = Content(jsonDecode(seed));
int d(int m, int day, [int y = 2026]) => dayOf(DateTime(y, m, day));

/// A relay that behaves like the real one, in memory.
class FakeRelay {
  final boxes = <String, List<(int, List<int>)>>{};
  int n = 0;
  final quiet = <bool>[];
  Future<void> Function()? onPush;
  bool down = false, full = false;
  final logins = <String, Map>{};
  final files = <String, List<int>>{};
  int puts = 0;
  late final client = MockClient((r) async {
    final s = r.url.pathSegments;
    if (down) throw http.ClientException('no internet');
    if (s[2] == 'account') {
      final w = r.headers['x-write-token'], b = r.body.isEmpty ? const {} : jsonDecode(r.body) as Map;
      http.Response say(int c, [Object x = const {}]) => http.Response(jsonEncode(x), c);
      if (s.length > 3) {
        final a = logins.values.where((x) => s.last == 'salt' || b['code'] == null ? x['email'] == b['email'] && (s.last == 'salt' || x['pass'] == b['pass']) : x['code'] == b['code']).firstOrNull;
        return s.last == 'salt' ? say(200, {'salt': a?['h']['salt'] ?? 'AAAAAAAAAAAAAAAAAAAAAA'}) : a == null ? say(401) : say(200, {'email': a['email'], 'h': a['h'], 'box': a['box']});
      }
      if (r.method == 'PUT') {
        if (logins.entries.any((e) => e.key != w && e.value['email'] == b['email'])) return say(409);
        logins[w!] = b;
      }
      if (r.method == 'GET' && !logins.containsKey(w)) return say(404);
      if (r.method == 'DELETE') logins.remove(w);
      return say(200);
    }
    if (s[2] == 'blob' || s[2] == 'backup') {
      final k = s.skip(2).join('/');
      if (r.method == 'PUT') {
        if (full && s.contains('parts')) return http.Response('{}', 507);
        files[k] = r.bodyBytes;
        puts++;
      }
      if (r.method == 'DELETE') files.remove(k);
      if (s.length == 5 && r.method == 'GET') return http.Response(jsonEncode({'parts': [for (final x in files.keys) if (x.startsWith('$k/')) x.split('/').last]}), 200);
      return r.method == 'GET' && files[k] == null ? http.Response('{}', 404) : http.Response.bytes(r.method == 'GET' ? files[k]! : utf8.encode('{}'), 200);
    }
    if (s[2] != 'relay') return http.Response('{}', 304);
    final b = boxes.putIfAbsent(s[3], () => []);
    if (r.method == 'POST') {
      b.add((++n, r.bodyBytes));
      quiet.add(r.url.queryParameters.containsKey('quiet'));
      await onPush?.call();
    }
    if (r.method == 'DELETE') b.removeWhere((m) => m.$1 <= int.parse(s[4]));
    return http.Response(jsonEncode({'messages': [for (final m in b) {'id': m.$1, 'body': base64.encode(m.$2)}]}), 200);
  });
}

Future<AppState> person(String mode, String name, {DateTime Function()? now, FakeRelay? relay, Store? store}) async {
  final a = AppState(store: store ?? MemoryStore(), notify: Notify(), server: Server(relay == null ? '' : 'http://x', client: relay?.client), now: now ?? () => DateTime(2026, 6, 10, 10));
  await a.load(seed);
  await a.put({'profile': {'name': name, 'mode': mode, 'partner': '', 'married': true, 'gender': mode == 'wife' ? 'f' : 'm'}});
  addTearDown(a.dispose);
  return a;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled content equals the server seed', () => expect(seed, File('../server/seed/content.json').readAsStringSync()));

  group('cycle', () {
    test('is a 5 day range at first and 3 days once regular', () {
      final one = cycleInfo([Period(d(6, 1))], d(6, 10))!;
      expect(one.to - one.from + 1, 5);
      expect(one.sure, false);
      final reg = cycleInfo([for (var i = 0; i < 5; i++) Period(d(1, 1) + i * 30)], d(5, 10))!;
      expect(reg.length, 30);
      expect(reg.to - reg.from + 1, 3);
      expect(reg.sure, true);
    });
    test('a missed log does not stretch the average', () => expect(cycleInfo([Period(d(1, 1)), Period(d(1, 29)), Period(d(4, 25))], d(4, 26))!.length, 28));
    test('phases run in order, then stop when overdue', () {
      final seen = <String?>[];
      for (var t = d(6, 1); t < d(7, 10); t++) {
        final p = cycleInfo([Period(d(6, 1), d(6, 5))], t)!.phase;
        if (seen.isEmpty || seen.last != p) seen.add(p);
      }
      expect(seen, ['period', 'light', 'open', 'slow', null]);
    });
    test('refuses future and overlapping starts', () {
      expect(periodClash([], d(6, 11), d(6, 10)), 'future');
      expect(periodClash([Period(d(6, 1))], d(6, 5), d(6, 10)), 'near');
      expect(periodClash([Period(d(5, 1))], d(6, 1), d(6, 10)), null);
    });
  });

  group('tasks', () {
    test('what the partner asked for comes first', () {
      for (var day = 0; day < 60; day++) {
        expect(rankTasks(content.tasks, 'husband', {'need:alone', 'phase:slow'}, day).first.id, 'h-space');
      }
    });
    test('always has something for a person alone, and it varies', () {
      for (final m in ['wife', 'husband']) {
        final ids = {for (var day = 0; day < 30; day++) rankTasks(content.tasks, m, {}, day).first.id};
        expect(ids.length, greaterThan(4));
      }
    });
    test('easy puts two minute tasks first', () => expect(rankTasks(content.tasks, 'husband', {}, 5, easy: true).first.minutes, lessThanOrEqualTo(2)));
  });

  group('nudges', () {
    List<PlannedNudge> plan({int every = 1, bool done = false, int count = 0, int today = 20600}) => planNudges(
        nudges: content.nudges, mode: 'husband', today: today, timeLeftToday: true, doneToday: done, everyDays: every, partner: 'Priya', name: 'Rahul', count: count, week: 1, hindi: false);
    test('fade out instead of piling up, then go silent', () {
      final p = plan();
      expect([for (final n in p) n.day - 20600], [0, 1, 2, 3, 5, 8, 14, 30]);
      expect([for (final n in plan(every: 2)) n.day - 20600], [0, 2, 4, 8, 14, 30]);
    });
    test('nothing today once the task is done', () => expect(plan(done: true).first.day, 20601));
    test('no repeats back to back, no unfilled words, no zero count', () {
      for (var t = 20600; t < 20660; t++) {
        final p = plan(today: t);
        for (var i = 1; i < p.length; i++) {
          expect(p[i].id == p[i - 1].id, false);
        }
        expect(p.any((n) => '${n.title}${n.body}'.contains('{') || n.id == 'm-3'), false);
      }
    });
    test('popup: thanks first, once a day, kind welcome back', () {
      String? pop({int? last, int? lastPopup, bool thanks = false, int count = 1, int mile = 0}) =>
          popupTrigger(today: 20600, lastOpen: last, lastPopup: lastPopup, newThanks: thanks, count: count, shownMilestone: mile, doneYesterday: false, hadTaskYesterday: true, week: 1);
      expect(pop(last: 20590), 'popup_welcome');
      expect(pop(last: 20599), 'popup_missed');
      expect(pop(last: 20599, lastPopup: 20600), null);
      expect(pop(thanks: true, lastPopup: 20600), 'popup_thanks');
      expect(pop(count: 7, mile: 3), 'popup_milestone');
      expect(pop(last: 20599, count: 8, mile: 7), 'popup_missed');
    });
  });

  group('alarms', () {
    final now = DateTime(2026, 6, 10, 10); // Wednesday
    test('medicine is hidden on the lock screen by default', () {
      final r = {'id': 'a', 'type': 'medicine', 'title': 'BP ki dawai', 't': 540, 'rep': 'daily', 'on': true};
      final a = reminderAlarms(r, now, hidePrivate: true, en: false).single;
      expect(a.title.contains('BP'), false);
      expect(a.at, DateTime(2026, 6, 11, 9));
      expect(reminderAlarms(r, now, hidePrivate: false, en: false).single.title, 'BP ki dawai');
    });
    test('birthday: 7 days, 1 day and on the day, all in the future', () {
      final a = reminderAlarms({'id': 'b', 'type': 'birthday', 'title': 'x', 't': 540, 'day': d(6, 12, 1995), 'on': true}, now, hidePrivate: true, en: false);
      expect([for (final x in a) x.at], [DateTime(2027, 6, 5, 9), DateTime(2026, 6, 11, 9), DateTime(2026, 6, 12, 9)]);
    });
    test('29 Feb and month end', () {
      expect(nextYearly(d(1, 1), 2, 29), d(2, 28));
      expect(nextYearly(d(1, 1, 2028), 2, 29), d(2, 29, 2028));
      expect(nextMonthly(d(12, 30), 31), d(1, 28, 2027));
    });
    test('leaving time skips a day off', () {
      final a = leaveAlarms({'days': [3, 4], 'leave': 600, 'before': 15, 'off': [d(6, 11)]}, now, key: 'k', title: 't', body: 'b');
      expect([for (final x in a) x.at], [DateTime(2026, 6, 17, 9, 45), DateTime(2026, 6, 18, 9, 45)]);
    });
  });

  group('partner', () {
    Future<(AppState, AppState)> couple({FakeRelay? relay}) async {
      var t = DateTime(2026, 6, 10, 10);
      DateTime now() => t = t.add(const Duration(milliseconds: 5));
      final w = await person('wife', 'Priya', now: now, relay: relay), h = await person('husband', 'Rahul', now: now, relay: relay);
      expect(await h.openLink('dekho ${await w.pairingLink()} '), 'pair');
      return (w, h);
    }

    test('nothing is shared until switched on, and notes never are', () async {
      final (w, h) = await couple();
      await w.startPeriod(d(5, 20));
      await w.logDay(w.today, {'sym': ['cramps'], 'note': 'RAAZ KI BAAT', 'need': 'chai'});
      expect(w.snapshot().keys, ['n', 'm']);
      for (final k in shareKeys) {
        await w.share(k, true);
      }
      expect(jsonEncode(w.snapshot()).contains('RAAZ'), false);
      expect(await h.openLink(await w.updateLink()), 'update');
      expect(h.partner, 'Priya');
      expect(h.peerPhase, 'slow');
      expect(h.peerNeed, 'chai');
      expect(h.task.when, contains('need:chai'));
      await w.share('phase', false);
      await w.share('need', false);
      await h.openLink(await w.updateLink());
      expect(h.peerPhase, null);
      expect(h.peerNeed, null);
    });
    test('old, foreign and broken links are refused', () async {
      final (w, h) = await couple();
      final first = await w.updateLink(), second = await w.updateLink();
      await h.openLink(second);
      Matcher bad(String c) => throwsA(isA<LinkProblem>().having((e) => e.code, 'code', c));
      await expectLater(h.openLink(first), bad('old'));
      await expectLater(w.openLink(second), bad('bad')); // own message cannot be reflected
      await expectLater(h.openLink('${second.substring(0, second.length - 4)}AAAA'), bad('bad'));
      await expectLater(h.openLink('hello'), bad('bad'));
      await expectLater((await person('wife', 'X')).openLink(second), bad('nopair'));
      await expectLater(w.openLink(await w.pairingLink()), bad('self'));
    });
    test('chores: one owner, seen from each side, latest edit wins', () async {
      final (w, h) = await couple();
      await w.share('chores', true);
      await h.share('chores', true);
      await w.saveChore({'id': 'c1', 'title': 'Doodh', 'mine': true});
      await h.openLink(await w.updateLink());
      expect(h.chores.single['mine'], false);
      await h.saveChore({...h.chores.single, 'mine': true});
      await w.openLink(await h.updateLink());
      expect(w.chores.single['mine'], false);
    });
    test('answers go only to the partner they were written for', () async {
      final (w, h) = await couple();
      await w.answer('Chhat wali chai');
      expect(w.question!.id, h.question!.id);
      await h.openLink(await w.updateLink());
      expect(h.peerAnswerOn(h.today)!['x'], 'Chhat wali chai');
      await h.unpair();
      expect(h.map('panswers'), isEmpty);
      await w.put({'pair': {...w.map('pair'), 'since': w.today + 1}}); // a later partner
      expect(jsonEncode(w.snapshot()).contains('Chhat'), false);
    });
    test('the way home runs by the clock, takes delays, and ends', () async {
      var now = DateTime(2026, 6, 10, 18);
      final a = AppState(store: MemoryStore(), notify: Notify(), server: Server(''), now: () => now);
      await a.load(seed);
      await a.sendLove('way', 'x', extra: {'st': 'left', 'eta': 18 * 60 + 40, 'v': '🚌'});
      now = now.add(const Duration(minutes: 20));
      var t = a.tripTime(a.tripOf(true)!);
      expect((t.part, t.left), (.5, 20));
      await a.sendLove('way', 'x', extra: {'st': 'delay', 'eta': 19 * 60 + 20});
      t = a.tripTime(a.tripOf(true)!);
      expect((t.part, t.left), (.25, 60));
      await a.sendLove('way', 'x', extra: {'st': 'ask'});
      expect(a.tripOf(true), isNotNull, reason: 'a question does not end it');
      now = now.add(const Duration(hours: 2));
      expect(a.tripTime(a.tripOf(true)!).left, 0);
      await a.sendLove('way', 'x', extra: {'st': 'safe'});
      expect(a.tripOf(true), null);
      now = DateTime(2026, 6, 10, 23, 50);
      await a.sendLove('way', 'x', extra: {'st': 'left', 'eta': 20});
      expect(a.tripTime(a.tripOf(true)!).left, 30, reason: 'over midnight');
    });

    test('shopping list merges, and a removed item stays removed', () async {
      final (w, h) = await couple();
      await w.share('shop', true);
      await h.share('shop', true);
      await w.saveShared('shop', {'id': 's1', 'title': 'Atta', 'got': false});
      await h.openLink(await w.updateLink());
      await h.saveShared('shop', {...h.shopping.single, 'got': true});
      await w.openLink(await h.updateLink());
      expect(w.shopping.single['got'], true);
      await w.saveShared('shop', {...w.shopping.single, 'gone': true});
      await h.openLink(await w.updateLink());
      expect(h.shopping, isEmpty);
    });
    test('pregnancy: shared only if allowed, stops cleanly, period log survives', () async {
      final (w, h) = await couple();
      await w.startPeriod(d(5, 20));
      await w.share('phase', true);
      await w.put({'preg': {'due': w.today + 140, 'ask': [{'id': 'q', 'x': 'NIJI SAWAAL', 'ok': false}]}});
      expect(w.periodOn, false);
      expect(w.snapshot().containsKey('preg'), false);
      expect(w.snapshot().containsKey('phases'), false);
      await w.share('preg', true);
      expect(jsonEncode(w.snapshot()).contains('NIJI'), false);
      await h.openLink(await w.updateLink());
      expect(pregnancy(h.peerDue!, h.today).week, 20);
      expect(h.task.when, contains('preg'));
      await w.put({'preg': null});
      await h.openLink(await w.updateLink());
      expect(h.peerDue, null);
      expect(w.periods.length, 1);
    });
    test('gifts, medicine names and the card stay private by default', () async {
      final (w, _) = await couple();
      await w.put({'gifts': [{'id': 'g', 'x': 'GHADI', 'got': false}], 'info': {'blood': 'B+'}, 'reminders': [{'id': 'm', 'type': 'medicine', 'title': 'THYROID', 't': 480, 'rep': 'daily', 'day': w.today, 'wds': [], 'on': true, 'stock': 6}]});
      expect(w.snapshot().keys, ['n', 'm']);
      for (final k in shareKeys) {
        await w.share(k, true);
      }
      await w.tickMed('m');
      final s = jsonEncode(w.snapshot());
      expect(s.contains('GHADI') || s.contains('THYROID'), false);
      expect(w.snapshot()['meds']['v'], [1, 1]);
      expect(w.list('reminders').single['stock'], 5);
      expect(AppState.lowStock(w.list('reminders').single), true);
      await w.tickMed('m');
      expect(w.list('reminders').single['stock'], 6);
    });
    test('a round, its answers, a choice and a ticked list all travel', () async {
      final relay = FakeRelay();
      final (w, h) = await couple(relay: relay);
      final q = [['Chai ya coffee?', 'Chai', 'Coffee'], ['Roti ya chawal?', 'Roti', 'Chawal']];
      await w.sendLove('round', 'Khana: 2 sawaal', extra: {'q': q, 'gr': 'khana'});
      await w.sendLove('choose', 'Kya khayein?', extra: {'o': ['Poha', 'Upma'], 'i': ['w-poha']});
      await w.sendLove('bring', 'Ye le aana: Doodh, Bread', extra: {'o': ['Doodh', 'Bread']});
      await w.syncNow();
      await h.syncNow();
      final [r, c, b] = h.newLove;
      expect([r['k'], r['q'], c['o'], b['o']], ['round', q, ['Poha', 'Upma'], ['Doodh', 'Bread']]);
      await w.syncNow();
      await h.sendLove('picks', 'jawab', extra: {'re': r['id'], 'v': '01'});
      await h.syncNow();
      await w.syncNow();
      expect([w.picksOf(r['id'], false), w.picksOf(r['id'], true)], [[0, 1], null]);
      await h.syncNow();
      final n = relay.quiet.length;
      await h.reactLove(b['id'], 'got:0');
      await h.syncNow();
      expect(relay.quiet.sublist(n), everyElement(isTrue), reason: 'no ringing for every single thing in the basket');
      await h.reactLove(c['id'], '1');
      await h.syncNow();
      expect(relay.quiet.last, false);
      await w.syncNow();
      expect((w.loveOf(b['id'])!['r'], w.loveOf(c['id'])!['r']), ('got:0', '1'));
      // Broken ones are shown as plain words instead of stopping the chat.
      await w.sendLove('round', 'toota', extra: {'q': [['x']]});
      await w.sendLove('choose', 'toota', extra: {'o': 5});
      await w.syncNow();
      await h.syncNow();
      expect(h.list('love').reversed.take(2).map((x) => x['k']), ['note', 'note']);
    });
    test('love: arrives once, reaction and coupon come back, then nothing is repeated', () async {
      final relay = FakeRelay();
      final (w, h) = await couple(relay: relay);
      await w.sendLove('note', 'Tum ho to ghar hai');
      await w.sendLove('coupon', 'Sar ki maalish');
      await w.syncNow();
      expect(relay.quiet.last, false);
      await h.syncNow();
      expect(h.newLove.map((x) => x['x']), ['Tum ho to ghar hai', 'Sar ki maalish']);
      expect(relay.quiet.sublist(1), everyElement(isTrue), reason: 'a plain receipt must not notify');
      final sent = relay.quiet.length;
      await w.syncNow();
      expect(w.snapshot().containsKey('love'), false); // confirmed, so no longer sent
      expect(relay.quiet.sublist(sent), everyElement(isTrue));
      final [note, coupon] = h.newLove;
      await h.editLove(note['id'], {'seen': h.today});
      await h.reactLove(note['id'], 'hug');
      await h.useCoupon(coupon['id']);
      await h.syncNow();
      expect(relay.quiet.last, false);
      await w.syncNow();
      expect(w.list('love')[0]['r'], 'hug');
      expect(w.list('love')[1]['u'], w.today);
      expect(h.list('love').length, 2);
      for (var i = 0; i < 4; i++) {
        await h.syncNow();
        await w.syncNow();
      }
      final n = relay.quiet.length;
      await h.syncNow();
      await w.syncNow();
      expect(relay.quiet.length, n, reason: 'the two phones must fall silent');
    });
    test('both put their own emoji on the same message, and take it back', () async {
      final (w, h) = await couple(relay: FakeRelay());
      Future<void> both() async {
        for (var i = 0; i < 3; i++) {
          await w.syncNow();
          await h.syncNow();
        }
      }

      await w.sendLove('note', 'Tum ho to ghar hai');
      await w.sendLove('bring', 'Doodh', extra: {'o': ['Doodh']});
      await both();
      final [n, b] = [for (final x in h.list('love')) x['id'] as String];
      await setMark(h, h.loveOf(n)!, '❤️');
      await setMark(w, w.loveOf(n)!, '😂');
      await setMark(h, h.loveOf(b)!, '👍');
      await setMark(w, w.loveOf(b)!, '🙏');
      await h.reactLove(b, 'ok');
      await both();
      for (final id in [n, b]) {
        expect([myMark(w.loveOf(id)!), theirMark(w.loveOf(id)!)], [theirMark(h.loveOf(id)!), myMark(h.loveOf(id)!)]);
      }
      expect([myMark(w.loveOf(n)!), theirMark(w.loveOf(n)!), myMark(w.loveOf(b)!), theirMark(w.loveOf(b)!), w.loveOf(b)!['r']], ['😂', '❤️', '🙏', '👍', 'ok']);
      await setMark(w, w.loveOf(n)!, null);
      await both();
      expect([theirMark(h.loveOf(n)!), myMark(h.loveOf(n)!)], [null, '❤️']);
      expect(w.updateWaiting || h.updateWaiting, false);
    });
    test('period dates and "about me" are seen only when turned on', () async {
      final (w, h) = await couple(relay: FakeRelay());
      final d = w.today;
      await w.put({'periods': [for (final s in [84, 56, 28]) {'s': d - s, 'e': d - s + 4}], 'about': {'food': 'Rajma'}});
      Future<void> both() async {
        await w.syncNow();
        await h.syncNow();
      }

      await w.share('need', true);
      await both();
      expect([h.peer['about'], h.peerPeriods.length], [null, 0]);
      await w.share('about', true);
      await w.share('history', true);
      await both();
      expect(h.peer['about'], {'food': 'Rajma'});
      expect([for (final p in h.peerPeriods) (p.start, p.end)], [(d - 28, d - 24), (d - 56, d - 52), (d - 84, d - 80)]);
      await w.share('history', false);
      await both();
      expect(h.peerPeriods, isEmpty);
    });
    test('festivals: the right day in every year, and reminders only for chosen ones', () async {
      var now = DateTime(2027, 10, 20, 9);
      final a = AppState(store: MemoryStore(), notify: Notify(), server: Server(''), now: () => now);
      await a.load(File('assets/content.json').readAsStringSync());
      await a.put({'profile': {'name': 'A', 'partner': 'B', 'mode': 'husband', 'married': true}});
      final e = a.festival('e-diwali')!, small = a.festival('e-govardhan')!;
      expect(a.eventDay(e), dayOf(DateTime(2027, 10, 29)));
      expect([a.follows(e), a.follows(small)], [true, false]);
      expect(a.alarms().where((x) => x.title.contains('Diwali') || x.title.contains('दिवाली')).length, 2);
      expect(a.alarms().where((x) => x.title.contains('गोवर्धन') || x.title.contains('Govardhan')), isEmpty);
      await a.follow(small, true);
      await a.follow(e, false);
      expect([a.alarms().where((x) => x.title.contains('Diwali') || x.title.contains('दिवाली')).length, a.alarms().where((x) => x.title.contains('गोवर्धन') || x.title.contains('Govardhan')).length], [0, 2]);
      now = DateTime(2028, 1, 2, 9);
      expect(a.eventDay(e), dayOf(DateTime(2028, 10, 17)));
      for (final f in a.content.events) {
        expect([f.wishes.isNotEmpty, f.tips.isNotEmpty, f.yearly || f.more.isNotEmpty], [true, true, true], reason: f.id);
      }
      for (var i = 1; i < a.festivals.length; i++) {
        expect(a.festivals[i].$1 >= a.festivals[i - 1].$1, true);
      }
    });
    test('food and errands: a request, an answer, and coming home', () async {
      final relay = FakeRelay();
      final (w, h) = await couple(relay: relay);
      final ids = [for (final x in w.content.wishes.where((x) => x.type == 'bring').take(2)) x.id];
      await w.sendLove('bring', 'Chocolate', extra: {'i': ids});
      await h.sendLove('way', 'Raaste me hoon', extra: {'eta': 1150});
      await w.syncNow();
      await h.syncNow();
      await w.syncNow();
      expect(h.toBring.single['i'], ids);
      expect(w.peerWay!['eta'], 1150);
      await h.reactLove(h.toBring.single['id'], 'ok');
      expect(h.toBring.length, 1, reason: 'a promise is not yet a chocolate');
      await h.reactLove(h.toBring.single['id'], 'got');
      expect(h.toBring, isEmpty);
      await h.syncNow();
      await w.syncNow();
      expect(w.list('love').firstWhere((x) => x['k'] == 'bring')['r'], 'got');
      // Yesterday's "on my way" is neither shown nor sent.
      await w.put({'love': [for (final x in w.list('love')) x['k'] == 'way' ? {...x, 'd': w.today - 1} : x]});
      expect(w.peerWay, null);
      expect(w.newLove, isEmpty);
      await h.put({'love': [for (final x in h.list('love')) x['k'] == 'way' ? {...x, 'd': h.today - 1, 'ok': false} : x]});
      expect(jsonEncode(h.snapshot()).contains('Raaste'), false);
    });
    test('every dish photo exists and names its photographer and licence', () {
      final credits = {for (final c in jsonDecode(File('assets/dish/credits.json').readAsStringSync())) c['id']: c};
      final all = [for (final w in jsonDecode(File('assets/content.json').readAsStringSync())['wish']) if (w['photo'] != 'none') w['photo']];
      expect(all.length, greaterThan(30));
      for (final p in all) {
        expect(File('assets/dish/$p.webp').existsSync(), true, reason: p);
        expect(credits[p]?['by'], isNotEmpty, reason: p);
        expect(credits[p]['licence'], matches(RegExp(r'^(CC0|Public domain|CC BY(-SA)? \d)')), reason: p);
      }
    });
    test('the end-of-shift reminder is off until asked for', () async {
      final (_, h) = await couple();
      final work = {'days': [1, 2, 3, 4, 5, 6, 7], 'start': 600, 'end': 1140, 'leave': 540, 'before': 15, 'off': [], 'remind': false};
      await h.put({'work': work});
      expect(h.alarms().where((a) => a.title == 'Heading home?' || a.title == 'Ghar chalein?'), isEmpty);
      await h.put({'work': {...work, 'tellHome': true}});
      final l = h.alarms().where((a) => a.title == 'Heading home?' || a.title == 'Ghar chalein?').toList();
      expect(l.length, 7);
      expect(l.every((a) => a.at.hour == 19 && a.at.minute == 0), true);
    });
    test('love by link: repeats are ignored, a removed one stays removed, words never reach a later partner', () async {
      final (w, h) = await couple();
      await w.sendLove('note', 'Pehla');
      await h.openLink(await w.updateLink());
      await h.openLink(await w.updateLink());
      expect(h.list('love').length, 1);
      await h.dropLove(h.list('love').single['id']);
      await h.openLink(await w.updateLink());
      expect(h.list('love'), isEmpty);
      await w.put({'pair': {...w.map('pair'), 'since': w.today + 1}});
      expect(jsonEncode(w.snapshot()).contains('Pehla'), false);
    });
    test('a dated letter stays sealed and rings on its day', () async {
      final (w, h) = await couple();
      await w.sendLove('letter', 'RAAZ', open: w.today + 3);
      await w.sendLove('letter', 'Udaas mat ho', when: 'sad');
      await h.openLink(await w.updateLink());
      expect(h.newLove, isEmpty);
      expect(h.sealed(h.list('love').first), true);
      final alarm = h.alarms().singleWhere((a) => a.title.contains('letter'));
      expect(dayOf(alarm.at), h.today + 3);
      expect('${alarm.title}${alarm.body}'.contains('RAAZ'), false);
    });
    test('auto-sync through the relay: thanks arrive once and nothing stays', () async {
      final relay = FakeRelay();
      final (w, h) = await couple(relay: relay);
      await w.thank('Chai ke liye');
      await w.syncNow();
      expect(utf8.decode(relay.boxes.values.expand((b) => b).first.$2, allowMalformed: true).contains('Chai'), false);
      await h.syncNow();
      await w.syncNow();
      await h.syncNow();
      expect(h.list('thanks').where((t) => t['out'] == false).length, 1);
      await w.syncNow();
      expect(relay.boxes.values.every((b) => b.isEmpty), true);
      await h.unpair();
      expect(h.paired, false);
    });
    test('one payment covers both', () async {
      final (w, h) = await couple();
      final until = DateTime(2027).millisecondsSinceEpoch;
      await w.put({'premium': {'token': 'tok', 'until': until}});
      await h.openLink(await w.updateLink());
      expect(h.premiumUntil, until);
      expect(h.server.token, 'tok');
    });
  });

  group('backup', () {
    test('opens with password or recovery code, not without', () async {
      final a = await person('wife', 'Priya');
      await a.startPeriod(d(6, 1));
      await a.put({'lock': {'pin': 'x'}});
      final code = await a.makeVault('meri chai 123'), file = await a.backupFile();
      expect(utf8.decode(file).contains('Priya'), false);
      for (final secret in ['meri chai 123', groupCode(code).toLowerCase()]) {
        final b = await person('husband', 'Y');
        await b.restore(file, secret);
        expect(b.name, 'Priya');
        expect(b.periods.length, 1);
        expect(b.map('lock'), isEmpty);
      }
      final c = await person('husband', 'Y');
      await expectLater(c.restore(file, 'galat'), throwsA(isA<WrongPassword>()));
      await expectLater(c.restore(utf8.encode('{}'), 'x'), throwsFormatException);
      expect(c.name, 'Y');
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  group('connecting by link', () {
    late FakeRelay relay;
    Future<AppState> p(String mode, String name, {DateTime Function()? now}) => person(mode, name, relay: relay, now: now);
    String secret(String link) => AppState.inviteIn('Priya is inviting you. Tap this link:\n$link')!;
    Matcher bad(String c) => throwsA(isA<LinkProblem>().having((e) => e.code, 'code', c));
    setUp(() => relay = FakeRelay());

    test('one tap connects two far apart phones, and messages flow at once', () async {
      final w = await p('wife', 'Priya'), h = await p('husband', 'Rahul');
      final link = await w.inviteLink();
      expect(link, startsWith('http://x/j#'));
      expect(await w.inviteLink(), link);
      expect(await w.checkInvite(), false);
      expect((await h.readInvite(secret(link)))['n'], 'Priya');
      expect(h.paired, false, reason: 'looking changes nothing');
      await h.acceptInvite(secret(link));
      expect(await w.checkInvite(), true);
      expect([w.auto, h.auto, w.inviting], [true, true, false]);
      expect(w.map('pair')['s'], h.map('pair')['s']);
      expect(w.map('pair')['code'], matches(r'^\d{4} \d{4}$'));
      expect(w.map('pair')['code'], h.map('pair')['code']);
      expect([w.peer['n'], h.peer['n']], ['Rahul', 'Priya']);
      await h.sendLove('note', 'pahunch gaya');
      await h.syncNow();
      await w.syncNow();
      expect(w.newLove.single['x'], 'pahunch gaya');
      expect(relay.boxes.values.expand((b) => b).any((m) => utf8.decode(m.$2, allowMalformed: true).contains('pahunch')), false);
    });

    test('the link works once, and finding it later opens nothing', () async {
      final w = await p('wife', 'Priya'), h = await p('husband', 'Rahul'), x = await p('husband', 'Ajnabi');
      final link = await w.inviteLink();
      await expectLater(w.readInvite(secret(link)), bad('self'));
      await h.acceptInvite(secret(link));
      await expectLater(x.acceptInvite(secret(link)), bad('used'));
      await w.checkInvite();
      // The secret in the link is not the key, nor does it lead to it.
      expect(w.map('pair')['s'], isNot(contains(secret(link))));
      final k = await PairKeys.derive(unb64u(secret(link)), 'A');
      expect(k.sendBox, isNot((await PairKeys.derive(unb64u(w.map('pair')['s']), 'A')).sendBox));
      await expectLater(x.readInvite('A' * 22), bad('used'));
      expect(AppState.inviteIn('http://x/j#kam'), null);
    });

    test('both send a link: whichever is opened first wins', () async {
      final w = await p('wife', 'Priya'), h = await p('husband', 'Rahul');
      final a = await w.inviteLink(), b = await h.inviteLink();
      await h.acceptInvite(secret(a));
      await w.checkInvite();
      await expectLater(w.acceptInvite(secret(b)), bad('used'));
      expect(w.map('pair')['s'], h.map('pair')['s']);
    });

    test('the answer arrived but the phone never heard: trying again gives the same key', () async {
      final w = await p('wife', 'Priya'), h = await p('husband', 'Rahul');
      final link = await w.inviteLink();
      relay.onPush = () async {
        relay.onPush = null;
        throw http.ClientException('cut off');
      };
      await expectLater(h.acceptInvite(secret(link)), bad('offline'));
      expect(h.paired, false);
      expect((await Future.wait([w.checkInvite(), w.checkInvite()])).where((x) => x).length, 1);
      await h.acceptInvite(secret(link));
      expect(w.map('pair')['s'], h.map('pair')['s']);
      await h.sendLove('note', 'ek');
      await h.syncNow();
      await w.syncNow();
      expect(w.newLove.length, 1);
    });

    test('no internet: says so, and works on the next try', () async {
      final w = await p('wife', 'Priya');
      relay.down = true;
      await expectLater(w.inviteLink(), bad('offline'));
      relay.down = false;
      expect(await w.inviteLink(), contains('/j#'));
    });
  });

  group('the chat', () {
    late FakeRelay relay;
    var t = DateTime(2026, 6, 10, 10);
    Future<(AppState, AppState)> two() async {
      relay = FakeRelay();
      t = DateTime(2026, 6, 10, 10);
      final w = await person('wife', 'Priya', relay: relay, now: () => t), h = await person('husband', 'Rahul', relay: relay, now: () => t);
      await h.acceptInvite(AppState.inviteIn(await w.inviteLink())!);
      await w.checkInvite();
      await w.syncNow();
      await h.syncNow();
      return (w, h);
    }

    test('a message written while another is being sent is not left behind', () async {
      final (w, h) = await two();
      await w.sendLove('note', 'ek');
      relay.onPush = () async {
        relay.onPush = null;
        await w.sendLove('note', 'do');
        w.syncNow().ignore();
      };
      await w.syncNow();
      expect(w.list('love').every((x) => x['up'] == true), true);
      await h.syncNow();
      expect([for (final x in h.list('love')) x['x']], ['ek', 'do']);
    });

    test('sent, then delivered', () async {
      final (w, h) = await two();
      relay.down = true;
      await w.sendLove('note', 'ek');
      await w.syncNow();
      expect(w.syncError, 'offline');
      expect(w.list('love').single['up'], null);
      relay.down = false;
      await w.syncNow();
      expect([w.syncError, w.list('love').single['up'], w.list('love').single['ok']], [null, true, null]);
      await h.syncNow();
      await w.syncNow();
      expect(w.list('love').single['ok'], true);
    });

    test('150 long messages written offline all arrive, in order', () async {
      final (w, h) = await two();
      for (var i = 0; i < 150; i++) {
        t = t.add(const Duration(seconds: 1));
        await w.sendLove('note', '$i ${'क' * 500}');
      }
      for (var i = 0; i < 6; i++) {
        await w.syncNow();
        await h.syncNow();
      }
      expect([for (final x in h.list('love')) int.parse((x['x'] as String).split(' ').first)], [for (var i = 0; i < 150; i++) i]);
      expect(w.list('love').every((x) => x['ok'] == true), true);
      final n = relay.quiet.length;
      await w.syncNow();
      await h.syncNow();
      expect(relay.quiet.length, n, reason: 'silent again');
    });

    test('a clock set back by a day does not silence the partner', () async {
      final (w, h) = await two();
      await w.sendLove('note', 'ek');
      await w.syncNow();
      await h.syncNow();
      t = t.subtract(const Duration(hours: 5));
      await w.sendLove('note', 'do');
      await w.syncNow();
      await h.syncNow();
      expect(h.list('love').length, 2);
    });

    test('nothing is lost as it grows: old messages move aside but stay in the chat', () async {
      final (w, h) = await two();
      await w.put({'love': [for (var i = 0; i < 520; i++) {'id': 'm$i', 'd': w.today, 'at': 1000 + i, 'k': 'note', 'x': '$i', 'out': i.isEven, 'ok': true, 'seen': w.today}]});
      await w.sendLove('note', 'naya');
      expect(w.list('love').length, 301);
      expect(w.timeline.length, 521);
      expect(w.timeline.first['x'], '0');
      await w.reactLove('m1', 'heart');
      expect(w.loveOf('m1')!['r'], 'heart');
      await w.dropLove('m3');
      expect(w.timeline.length, 520);
      expect(w.monthOf(DateTime(2026, 6)).loveOut, 261);
      final b = await w.store.readAll(), again = AppState(store: MemoryStore(b), notify: Notify(), server: Server(''), now: () => t);
      await again.load(seed);
      expect(again.timeline.length, 520);
      expect(h.timeline, isEmpty);
    });

    test('replies point at their message, thanks and answers are in the same place', () async {
      final (w, h) = await two();
      await w.sendLove('cook', 'Biryani?');
      await w.syncNow();
      await h.syncNow();
      await h.reactLove(h.newLove.single['id'], 'yes');
      await h.sendLove('note', 'aur raita', extra: {'re': h.list('love').single['id']});
      await h.thank('chai ke liye');
      await h.answer('hansi');
      await h.syncNow();
      await w.syncNow();
      expect(w.loveOf(w.newLove.single['re'])!['r'], 'yes');
      expect({for (final x in w.timeline) x['k']}, {'cook', 'note', 'thanks', 'answer'});
      expect(w.timeline.firstWhere((x) => x['k'] == 'answer')['hide'], true);
      await w.answer('chai');
      expect(w.timeline.where((x) => x['k'] == 'answer' && x['out'] == false).single['hide'], null);
      await w.markSeen();
      expect(w.newLove, isEmpty);
    });
  });

  group('photos', () {
    late FakeRelay relay;
    late AppState w, h;
    final jpg = Uint8List.fromList(List.generate(40000, (i) => i * 7 % 256));
    Future<void> rest() async {
      for (var i = 0; i < 3; i++) {
        await w.syncNow();
        await h.syncNow();
        await w.fetchPics();
        await h.fetchPics();
      }
    }

    setUp(() async {
      relay = FakeRelay();
      w = await person('wife', 'Priya', relay: relay);
      h = await person('husband', 'Rahul', relay: relay);
      final s = b64u(randomBytes(32));
      await w.put({'pair': {'s': s, 'side': 'A', 'seen': 0, 'since': 0}, 'settings': {'autoSync': true}});
      await h.put({'pair': {'s': s, 'side': 'B', 'seen': 0, 'since': 0}, 'settings': {'autoSync': true}});
    });

    test('arrives whole, the server sees only locked bytes and then nothing', () async {
      await w.sendPhoto(jpg, type: 'jpg', w: 30, h: 40, caption: 'Chhat');
      await w.syncNow();
      expect(relay.files.length, 1);
      expect(relay.files.values.first.length, jpg.length + 28);
      expect(listEquals(relay.files.values.first.sublist(12, 60), jpg.sublist(0, 48)), false);
      await rest();
      final got = h.allLove.single;
      expect(got['x'], 'Chhat');
      expect(await h.pic(got), jpg);
      expect(relay.files, isEmpty);
      expect(w.allLove.single['ok'], true);
      await h.dropLove(got['id']);
      expect(await h.store.pics(), isEmpty);
    });

    test('without internet it waits, and words written after it do not get lost', () async {
      relay.down = true;
      await w.sendPhoto(jpg, type: 'gif', w: 30, h: 40);
      await w.sendLove('note', 'dekho');
      await w.syncNow();
      expect(h.allLove, isEmpty);
      relay.down = false;
      await rest();
      expect([for (final x in h.timeline) x['x']], ['📷', 'dekho']);
      expect(await h.pic(h.allLove.first), jpg);
    });

    test('gone from the server: says so once, does not ask forever', () async {
      await w.sendPhoto(jpg, type: 'jpg', w: 30, h: 40);
      await w.syncNow();
      relay.files.clear();
      await rest();
      expect(h.allLove.single['lost'], true);
    });

    test('a photo with a made up name is only its words', () async {
      await w.put({'love': [{'id': 'z', 'd': w.today, 'at': 5, 'k': 'pic', 'x': 'hm', 'p': {'i': '../../x', 'k': 'k', 'w': 1, 'h': 1}, 'out': true}]});
      await rest();
      expect(h.allLove.single['p'], null);
    });

    test('taking a reaction back reaches the other phone', () async {
      await w.sendLove('note', 'hi');
      await rest();
      await h.reactLove(h.allLove.single['id'], '🦋');
      await rest();
      expect(w.allLove.single['r'], '🦋');
      await h.reactLove(h.allLove.single['id'], null);
      await rest();
      expect(w.allLove.single['r'], null);
    });

    Future<void> fill() async {
      await w.sendPhoto(jpg, type: 'jpg', w: 30, h: 40, caption: 'ek');
      await w.sendPhoto(Uint8List.fromList(jpg.reversed.toList()), type: 'jpg', w: 30, h: 40, caption: 'do');
      await rest();
      await w.put({'love:0': [for (var i = 0; i < 200; i++) {'id': 'o$i', 'd': 1, 'at': i, 'k': 'note', 'x': 'purani baat $i', 'out': true, 'ok': true}]});
      await w.makeVault('meri chai 123');
    }

    test('a file on the phone brings every word and photo back', () async {
      await fill();
      final dir = await Directory.systemTemp.createTemp('hd'), path = '${dir.path}/x.backup';
      await w.writeBackup(path);
      expect(utf8.decode(await File(path).readAsBytes(), allowMalformed: true), isNot(contains('purani')));
      final n = await person('wife', 'Naya');
      await expectLater(n.readBackup(path, 'galat'), throwsA(isA<WrongPassword>()));
      expect(n.name, 'Naya');
      await n.readBackup(path, 'meri chai 123');
      expect([n.name, n.allLove.length], ['Priya', 202]);
      for (final x in n.album) {
        expect(await n.pic(x), await w.pic(w.loveOf(x['id'])!));
      }
      expect(n.album.length, 2);
      // Cut off in the last photo: everything before it is still there.
      final all = await File(path).readAsBytes();
      await File(path).writeAsBytes(all.sublist(0, all.length - 100));
      final m = await person('wife', 'Aur');
      await m.readBackup(path, 'meri chai 123');
      expect([m.allLove.length, m.album.length], [202, 1]);
      await dir.delete(recursive: true);
    });

    test('login: email and password, or the recovery code alone, bring all back', () async {
      await fill();
      await w.cloudBackup(); // as before there were logins: only a backup ID
      final sent = relay.puts;
      final code = await w.makeLogin(' Priya@Example.in ', 'nayi chai 456');
      expect(relay.puts - sent, 1, reason: 'the photos are there already');
      final kept = '${relay.logins}';
      for (final s in ['nayi chai', code, groupCode(code), w.map('cloud')['id'], w.map('cloud')['w']]) {
        expect(kept, isNot(contains(s)), reason: 'the server never gets it');
      }
      for (final (mail, secret) in [('PRIYA@example.in', 'nayi chai 456'), ('', groupCode(code)), ('priya@example.in', code)]) {
        final n = await person('wife', 'Naya', relay: relay);
        await n.login(mail, secret);
        await n.fetchPics();
        expect([n.name, n.allLove.length, n.album.length, n.loginEmail], ['Priya', 202, 2, 'priya@example.in']);
        expect(await n.pic(n.album.first), isNotNull);
        await n.cloudBackup();
      }
      final n = await person('wife', 'Naya', relay: relay);
      for (final (mail, secret) in [('priya@example.in', 'meri chai 123'), ('x@example.in', 'nayi chai 456'), ('', 'nayi chai 456')]) {
        await expectLater(n.login(mail, secret), throwsA(isA<WrongPassword>()));
      }
      await expectLater(n.makeLogin('priya@example.in', 'kuch aur 789'), throwsA(isA<ServerError>().having((e) => e.status, 'status', 409)));
      expect([n.name, n.loginEmail, n.hasVault], ['Naya', '', false], reason: 'a refused login changes nothing');

      // A new password while the backup itself does not get through.
      relay.full = true;
      final code2 = await w.makeLogin('priya@example.in', 'teesri chai 7');
      relay.full = false;
      await expectLater(n.login('priya@example.in', 'nayi chai 456'), throwsA(isA<WrongPassword>()));
      await expectLater(n.login('', code), throwsA(isA<WrongPassword>()));
      relay.down = true;
      await expectLater(n.login('', code2), throwsA(isA<ServerError>()));
      expect(n.name, 'Naya');
      relay.down = false;
      await n.login('priya@example.in', 'teesri chai 7');
      expect(n.allLove.length, 202);

      // Removed in the admin panel: the app says so instead of pretending.
      relay.logins.clear();
      await w.cloudBackup();
      expect([w.loginEmail, w.hasVault], ['', true]);
      await w.makeLogin('priya@example.in', 'chauthi chai 8');
      await w.cloudDelete();
      expect([relay.logins, w.loginEmail, w.map('cloud')], [{}, '', {}]);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('a copy taken off the server opens whole, or changes nothing', () async {
      await fill();
      await w.cloudBackup();
      final dir = await Directory.systemTemp.createTemp('hd'), path = '${dir.path}/user1.backup';
      await File(path).writeAsBytes(relay.files['backup/${w.map('cloud')['id']}']!);
      final n = await person('wife', 'Naya', relay: relay);
      relay.down = true;
      await expectLater(n.readBackup(path, 'meri chai 123'), throwsA(isA<ServerError>()));
      expect(n.name, 'Naya');
      relay.down = false;
      await n.readBackup(path, 'meri chai 123');
      await n.fetchPics();
      expect([n.name, n.allLove.length, n.album.length], ['Priya', 202, 2]);
      await dir.delete(recursive: true);
    });

    test('the server backup sends each photo once and brings all back', () async {
      await fill();
      await w.cloudBackup();
      final first = relay.puts;
      for (final v in relay.files.values) {
        expect(utf8.decode(v, allowMalformed: true), isNot(contains('purani')));
      }
      await w.cloudBackup();
      expect(relay.puts - first, 1, reason: 'nothing new: only the words go again');
      await w.dropLove(w.album.first['id']);
      await w.cloudBackup();
      expect(relay.files.keys.where((k) => k.contains('/parts/')).length, 2, reason: 'one photo and one bundle of old messages');
      final n = await person('wife', 'Naya', relay: relay);
      await n.restoreCloud(w.map('cloud')['id'], 'meri chai 123');
      await n.fetchPics();
      while (n.album.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect([n.allLove.length, n.album.length], [201, 1]);
      expect(await n.pic(n.album.single), await w.pic(w.album.single));
    });

    test('a full server keeps the words safe and says that photos did not fit', () async {
      await fill();
      await w.put({'love:0': null});
      relay.full = true;
      await w.cloudBackup();
      expect(w.map('cloud')['err'], 'full');
      expect(w.map('cloud')['at'], isNotNull);
      relay.full = false;
      await w.cloudBackup();
      expect(w.map('cloud')['err'], null);
    });

    test('marks lie over the look, stay under the frame, and move with the photo', () async {
      final r = Raster(Uint8List.fromList([for (var i = 0; i < 200 * 160 * 4; i++) i % 4 == 3 ? 255 : 128]), 200, 160);
      final m = Stroke(Pen.pencil, const Color(0xFFFF0000), .1, const Offset(.2, .5))..at.addAll([const Offset(.5, .5), const Offset(.8, .5)]);
      final ink = await inkOf([m], 200, 160);
      expect(await inkOf([], 200, 160), null);
      bool red(img.Image i, num x, num y) => i.getPixel(x.toInt(), y.toInt()).r > 180 && i.getPixel(x.toInt(), y.toInt()).g < 90;
      final bw = img.decodeJpg((await makePhoto(r, look: 'bw', ink: ink)).data)!;
      expect([red(bw, 100, 80), red(bw, 100, 20), red(bw, 10, 80)], [true, false, false]);
      final mov = Movie.read((await makePhoto(r, motion: 'hearts', side: 120, ink: ink)).data)!, f = img.decodeJpg(mov.frames.first)!;
      expect(red(f, f.width / 2, f.height / 2), true);
      final framed = await makePhoto(r, frame: 'polaroid', ink: ink);
      expect(framed.w > 200, true);
    });
    test('every look, motion and frame gives a real picture', () async {
      final r = Raster(Uint8List.fromList([for (var i = 0; i < 90 * 70; i++) ...[i % 256, i * 3 % 256, i ~/ 90 * 3, 255]]), 90, 70);
      for (final (l, m, f) in [for (final l in looks) (l, 'none', 'none'), for (final m in motions) ('cartoon', m, 'none'), for (final f in frames) ('none', 'hearts', f)]) {
        final p = await makePhoto(r, look: l, motion: m, frame: f);
        expect(p.type, m == 'none' ? 'jpg' : 'mov');
        final film = Movie.read(p.data), d = img.decodeJpg(film?.frames.last ?? p.data)!;
        expect([d.width, d.height, film?.frames.length ?? 1], [p.w, p.h, m == 'none' ? 1 : steps], reason: '$l $m $f');
        expect(base64.decode(p.thumb).length, lessThan(1200));
      }
      final show = await makeShow([r, r, r]), gif = img.decodeGif(await toGif(show.data))!;
      expect(show.type, 'mov');
      expect(gif.numFrames, Movie.read(show.data)!.frames.length, reason: 'other apps get a real GIF');
      expect([for (var n = 0; n < show.data.length; n += 997) Movie.read(show.data.sublist(0, n))], everyElement(null), reason: 'a cut file is refused, not a crash');
    });
  });

  test('switching mode loses nothing, erase loses everything', () async {
    final a = await person('wife', 'Priya');
    await a.startPeriod(d(6, 1));
    await a.put({'profile': {...a.profile, 'mode': 'husband'}});
    expect(a.periodOn, false);
    await a.put({'profile': {...a.profile, 'mode': 'wife'}});
    expect(a.periods.length, 1);
    await a.eraseAll();
    expect(await a.store.readAll(), isEmpty);
  });

  test('data survives a restart in SQLite', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(version: 1, onCreate: SqlStore.create));
    final s = SqlStore(db);
    final a = await person('wife', 'Priya', store: s);
    await a.finishTask();
    final b = AppState(store: s, notify: Notify(), server: Server(''), now: a.clockNow);
    await b.load(seed);
    expect(b.careCount, 1);
    expect(b.name, 'Priya');
  });

  test('counts only reminders that really fired, and only with permission', () async {
    var t = DateTime(2026, 6, 10, 10);
    final a = await person('husband', 'Rahul', now: () => t, relay: FakeRelay());
    await a.reschedule();
    t = DateTime(2026, 6, 12, 10);
    await a.set('stats', true);
    await a.reschedule();
    await a.reschedule();
    final sent = a.map('stats').entries.where((e) => e.key.startsWith('nudge_sent')).fold<int>(0, (n, e) => n + (e.value as int));
    expect(sent, 2); // 10 and 11 June at 7 pm
  });

  test('patterns count periods, not days', () {
    final i = insights([Period(d(5, 29), d(6, 2)), Period(d(5, 1), d(5, 5))], {d(4, 29): ['mood'], d(4, 30): ['mood'], d(5, 27): ['mood', 'cramps'], d(5, 29): ['cramps'], d(5, 15): ['headache']});
    expect([i.cycles, i.before, i.during], [2, {'mood': 2, 'cramps': 1}, {'cramps': 1}]);
  });
  test('which reminders fall today', () {
    final day = d(6, 28); // monthly reminders after the 28th come on the 28th
    Map r(String rep, {int? on, List<int> w = const []}) => {'type': 'medicine', 'rep': rep, 'day': on ?? day, 'wds': w, 'on': true};
    expect([dueOn(r('daily'), day), dueOn(r('weekly', w: [weekdayOf(day)]), day), dueOn(r('weekly', w: [weekdayOf(day + 1)]), day), dueOn(r('once', on: day - 1), day), dueOn(r('monthly', on: d(5, 31)), day), dueOn({...r('daily'), 'on': false}, day)], [true, true, false, false, true, false]);
  });
  test('week label matches ISO', () {
    expect(isoWeek(d(1, 1, 2027)), '2026-W53');
    expect(isoWeek(d(12, 25)), '2026-W52');
  });
}

// Talks to a running server: SERVER=http://127.0.0.1:8099 flutter test test/live_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:humdono/app_state.dart';
import 'package:humdono/core/crypto.dart';
import 'package:humdono/core/store.dart';
import 'package:humdono/services/notify.dart';
import 'package:humdono/services/server.dart';

void main() {
  final url = Platform.environment['SERVER'];
  test('app and real server work together', () async {
    final seed = File('assets/content.json').readAsStringSync();
    Future<AppState> person(String mode, String name) async {
      final a = AppState(store: MemoryStore(), notify: Notify(), server: Server(url!));
      await a.load(seed);
      await a.put({'profile': {'name': name, 'mode': mode, 'partner': ''}, 'settings': {'stats': true}});
      addTearDown(a.dispose);
      return a;
    }

    final w = await person('wife', 'Priya'), h = await person('husband', 'Rahul');
    await w.refreshContent();
    expect(w.content.version, greaterThan(0));
    await w.refreshContent(); // 304 path
    // The real way in: a link, and then the open line on both phones.
    w.listen(true);
    h.listen(true);
    final link = await w.inviteLink();
    await h.acceptInvite(AppState.inviteIn(link)!);
    Future<void> until(bool Function() f, String what) async {
      final end = DateTime.now().add(const Duration(seconds: 8));
      while (!f()) {
        if (DateTime.now().isAfter(end)) fail('waited too long: $what');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    await until(() => w.paired && w.online && h.online, 'the link connects both');
    final began = DateTime.now();
    await h.sendLove('touch', 'live');
    await h.syncNow();
    await until(() => w.newLove.isNotEmpty, 'the message arrives by itself');
    // ignore: avoid_print
    print('arrived after ${DateTime.now().difference(began).inMilliseconds} ms');
    await until(() => h.list('love').single['ok'] == true, 'and the sender sees that it did');
    await w.put({'love': null});
    await h.put({'love': null});
    w.listen(false);
    h.listen(false);
    await w.share('need', true);
    await w.logDay(w.today, {'need': 'alone'});
    await w.syncNow();
    expect(w.syncError, null);
    await h.syncNow();
    expect(h.peerNeed, 'alone');
    expect(h.task.id, 'h-space');

    await w.sendLove('note', 'Tum ho to ghar hai');
    await w.syncNow();
    await h.syncNow();
    expect(h.newLove.single['x'], 'Tum ho to ghar hai');
    await h.reactLove(h.newLove.single['id'], 'heart');
    await h.syncNow();
    await w.syncNow();
    expect(w.list('love').single['r'], 'heart');

    final bytes = Uint8List.fromList(List.generate(300000, (i) => i * 13 % 251));
    await w.sendPhoto(bytes, type: 'jpg', w: 30, h: 40, caption: 'Chhat');
    await w.syncNow();
    await h.syncNow();
    await h.fetchPics();
    expect(await h.pic(h.album.single), bytes, reason: 'the photo arrives whole');
    await w.syncNow();
    expect(w.album.single['ok'], true);

    await w.makeVault('meri chai 123');
    await w.cloudBackup();
    final id = w.map('cloud')['id'] as String;
    final code = await w.makeLogin('Priya@Example.in', 'nayi chai 456');
    for (final (mail, secret) in [('priya@example.in', 'nayi chai 456'), ('', code)]) {
      final l = await person('husband', 'X');
      await l.login(mail, secret);
      expect([l.name, l.loginEmail], ['Priya', 'priya@example.in']);
    }
    await expectLater((await person('husband', 'X')).login('priya@example.in', 'galat'), throwsA(isA<WrongPassword>()));
    await expectLater(h.makeLogin('priya@example.in', 'kuch aur 789'), throwsA(isA<ServerError>().having((e) => e.status, 'status', 409)));
    await h.put({'cloud': null});
    final fresh = await person('husband', 'X');
    await fresh.restoreCloud(id, 'nayi chai 456');
    expect(fresh.name, 'Priya');
    await until(() => fresh.album.isNotEmpty, 'the photo comes back from the server');
    expect(await fresh.pic(fresh.album.single), bytes);
    await fresh.cloudDelete(); // the restored phone may delete it
    await expectLater(fresh.server.getBackup(id), throwsA(isA<ServerError>().having((e) => e.status, 'status', 404)));

    await h.opened();
    await h.finishTask();
    await h.sendStats();
    expect(h.map('stats'), isEmpty);
    await h.sendFeedback('idea', 'live test, no name', named: true);
    // An email typed offline goes out later; one typed online at once.
    await h.setEmail('rahul@example.in', later: true);
    await h.greet();
    expect(h.map('person')['day'], h.today);
    expect(h.userCode, matches(RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}$')));
    // ignore: avoid_print
    print('user code ${h.userCode}');
    expect('${h.snapshot()}', isNot(contains('example.in')), reason: 'the partner never gets it');
    await h.sendFeedback('bug', 'live test, with email', named: true);
    await expectLater(h.setEmail('not an email'), throwsA(isA<ServerError>()));
    expect(h.email, 'rahul@example.in');
    // Deleted on the server: the app stops showing it.
    final key = h.map('person')['key'];
    await h.server.dropPerson(key);
    await h.put({'person': {...h.map('person'), 'day': h.today - 1}});
    await h.greet();
    expect(h.email, '');
    await h.setEmail('rahul@example.in');
    await h.setEmail('');
    expect(h.map('person'), isEmpty);
    if (Platform.environment['KEEP'] != null) {
      await h.setEmail('rahul@example.in');
      await h.sendFeedback('bug', 'Notification nahi aata', named: true);
    }
    await expectLater(h.redeem('GALAT'), throwsA(isA<ServerError>()));
  }, skip: url == null ? 'set SERVER to run' : false, timeout: const Timeout(Duration(minutes: 1)));
}

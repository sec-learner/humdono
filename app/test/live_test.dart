// Talks to a running server: SERVER=http://127.0.0.1:8099 flutter test test/live_test.dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:humdono/app_state.dart';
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
    await h.openLink(await w.pairingLink());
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

    await w.makeVault('meri chai 123');
    await w.cloudBackup();
    final id = w.map('cloud')['id'] as String;
    final fresh = await person('husband', 'X');
    await fresh.restore(await fresh.server.getBackup(id), 'meri chai 123');
    expect(fresh.name, 'Priya');
    await fresh.cloudDelete(); // the restored phone may delete it
    await expectLater(fresh.server.getBackup(id), throwsA(isA<ServerError>().having((e) => e.status, 'status', 404)));

    await h.opened();
    await h.finishTask();
    await h.sendStats();
    expect(h.map('stats'), isEmpty);
    await h.server.feedback('idea', 'live test', '1');
    await expectLater(h.redeem('GALAT'), throwsA(isA<ServerError>()));
  }, skip: url == null ? 'set SERVER to run' : false, timeout: const Timeout(Duration(minutes: 1)));
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:humdono/app_state.dart';
import 'package:humdono/core/dates.dart';
import 'package:humdono/core/store.dart';
import 'package:humdono/services/notify.dart';
import 'package:humdono/services/server.dart';
import 'package:humdono/ui/emoji.dart';
import 'package:humdono/ui/fest_page.dart';
import 'package:humdono/ui/fun_page.dart';
import 'package:humdono/ui/know_page.dart';
import 'package:humdono/ui/mark_page.dart';
import 'package:humdono/core/marks.dart';
import 'package:image/image.dart' as img;
import 'package:humdono/ui/gift.dart';
import 'package:humdono/ui/photo_page.dart';
import 'package:humdono/ui/round_page.dart';
import 'package:humdono/ui/trip.dart';
import 'package:humdono/ui/wall.dart';
import 'package:humdono/ui/backup_page.dart';
import 'package:humdono/ui/calendar_page.dart';
import 'package:humdono/ui/chat_page.dart';
import 'package:humdono/ui/day_page.dart';
import 'package:humdono/ui/home.dart';
import 'package:humdono/ui/ideas_page.dart';
import 'package:humdono/ui/info_page.dart';
import 'package:humdono/ui/kit.dart';
import 'package:humdono/ui/love_page.dart';
import 'package:humdono/ui/month_page.dart';
import 'package:humdono/ui/wish_page.dart';
import 'package:humdono/ui/pregnancy_page.dart';
import 'package:humdono/ui/question.dart';
import 'package:humdono/ui/lock.dart';
import 'package:humdono/ui/onboarding.dart';
import 'package:humdono/ui/pair_page.dart';
import 'package:humdono/ui/premium_page.dart';
import 'package:humdono/ui/reminders_page.dart';
import 'package:humdono/ui/report.dart';
import 'package:humdono/ui/settings_page.dart';
import 'package:humdono/ui/us_page.dart';
import 'package:humdono/core/crypto.dart';
import 'package:material_ui/material_ui.dart';

final seed = File('assets/content.json').readAsStringSync();

Future<AppState> make({String? mode, String lang = 'hg'}) async {
  final a = AppState(store: MemoryStore(), notify: Notify(), server: Server(''), now: () => DateTime(2026, 6, 10, 10));
  await a.load(seed);
  await a.put({'settings': {'lang': lang, 'script': lang == 'hg' ? 'hg' : 'hi'}});
  if (mode != null) await a.put({'profile': {'name': 'Rahul', 'partner': 'Priyadarshini', 'mode': mode, 'married': true}});
  return a;
}

Future<void> show(WidgetTester t, AppState a, Widget w, {Size size = const Size(390, 800), double scale = 1, Brightness b = Brightness.light}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(AppScope(app: a, child: MaterialApp(theme: themeOf(b), builder: (c, ch) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: LockGate(child: ch!)), home: w)));
  await t.pumpAndSettle();
}

/// Lets the debounced save timer finish so the test can end cleanly.
Future<void> done(WidgetTester t, AppState a) async {
  await t.pumpWidget(const SizedBox());
  a.dispose();
}

void main() {
  setUpAll(() async {
    GiftScene.frozen = true;
    for (final (f, files) in [('Mukta', ['Mukta-Regular', 'Mukta-SemiBold', 'Mukta-Bold']), ('Baloo', ['Baloo2'])]) {
      final l = FontLoader(f);
      for (final x in files) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$x.ttf').readAsBytesSync())));
      }
      await l.load();
    }
  });

  testWidgets('onboarding: a woman gets the cycle tab', (t) async {
    final a = await make();
    await show(t, a, Builder(builder: (c) => c.app.onboarded ? const Home() : const Onboarding()));
    await t.tap(find.text('Naya hoon, shuru karo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mahila'));
    await t.tap(find.text('Shaadi-shuda'));
    await t.enterText(find.byType(TextField).at(1), 'Rahul');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Aage'));
    await t.tap(find.text('Aage'));
    await t.pumpAndSettle();
    expect(find.text('Aap kaun ho?'), findsOneWidget, reason: 'must not pass without the 18+ tick');
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.text('Aage'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aage'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aaj ka kaam dikhao'));
    await t.pumpAndSettle();
    expect(find.text('Aaj main Rahul ke liye kya karun?'), findsOneWidget);
    await t.tap(find.text('Cycle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Period aaj shuru hua'));
    await t.pumpAndSettle();
    expect(a.periods.single.start, dayOf(DateTime(2026, 6, 10)));
    expect(find.text('Period aaj khatam hua'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('husband: finish today, undo, and see a kind popup after days away', (t) async {
    final a = await make(mode: 'husband');
    await a.put({'ui': {'open': a.today - 6, 'first': a.today - 20}, 'care': {'${a.today - 6}': {'id': 'h-chai', 'done': true}}});
    await show(t, a, const Home());
    expect(find.text('Achha laga tum aaye'), findsOneWidget);
    await t.tap(find.text('Aasaan wala dikhao'));
    await t.pumpAndSettle();
    expect(a.task.minutes, lessThanOrEqualTo(2));
    await t.tap(find.text('Ho gaya'));
    await t.pumpAndSettle();
    expect(a.careCount, 2);
    await t.tap(find.text('Galti se dabaya'));
    await t.pumpAndSettle();
    expect(a.careCount, 1);
    expect(find.text('Mera din'), findsOneWidget);
    expect(find.text('Cycle'), findsNothing);
    await done(t, a);
  });

  testWidgets('wrong PIN keeps the app shut, right PIN opens it', (t) async {
    final a = await make(mode: 'wife');
    await t.runAsync(() async => a.put({'lock': {'salt': 's', 'hash': await hashPin('1234', 's')}}));
    await show(t, a, const Text('ANDAR'));
    Future<void> pin(String p) async {
      for (final k in p.split('')) {
        await t.tap(find.text(k));
        await t.pump();
      }
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 40));
      }
    }
    expect(find.text('ANDAR'), findsNothing);
    await pin('9999');
    expect(find.text('PIN galat hai'), findsOneWidget);
    await pin('1234');
    expect(find.text('ANDAR'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('a new install is English with Hindi content, and Settings changes each', (t) async {
    final a = AppState(store: MemoryStore(), notify: Notify(), server: Server(''), now: () => DateTime(2026, 6, 10, 10));
    await a.load(seed);
    await show(t, a, const Onboarding());
    expect(find.text('One small thing every day, for each other.'), findsOneWidget);
    await a.put({'profile': {'name': 'Rahul', 'partner': 'Priya', 'mode': 'husband', 'married': true}});
    await show(t, a, const Home());
    expect(find.text('What can I do for Priya today?'), findsOneWidget);
    expect(find.text(a.task.title.hi), findsOneWidget);
    await show(t, a, const SettingsPage());
    await t.tap(find.text('Hinglish').first);
    await t.pumpAndSettle();
    expect(find.text('App ki bhasha'), findsOneWidget);
    expect(a.hindi, true, reason: 'content script is a separate choice');
    await t.tap(find.text('Hinglish').last);
    await t.pumpAndSettle();
    expect(a.hindi, false);
    await done(t, a);
  });

  testWidgets('email: optional at the start, checked, sent later, taken back', (t) async {
    final calls = <String>[];
    final a = AppState(store: MemoryStore(), notify: Notify(), server: Server('http://x', client: MockClient((r) async {
      calls.add('${r.method} ${r.url.path.split('/')[3]} ${r.body}');
      return http.Response('{}', 200);
    })), now: () => DateTime(2026, 6, 10, 10));
    await a.load(seed);
    await show(t, a, const Onboarding(), size: const Size(390, 1100));
    await t.tap(find.text('I\'m new, start'));
    await t.pumpAndSettle();
    for (final x in ['Man', 'Married', 'I am 18 or older']) {
      await t.tap(find.text(x));
      await t.pumpAndSettle();
    }
    await t.enterText(find.byType(TextField).last, 'rahul@x');
    await t.tap(find.text('Next'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('That email does not look right. Please check it.'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, ' rahul@example.in ');
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.tap(find.text('Show today\'s idea'));
    await t.pumpAndSettle();
    expect(a.onboarded, true);
    expect(a.onboarded, true);
    // The phone's model is asked for outside the test's own clock.
    Future<void> real() async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await t.pumpAndSettle();
      }
    }

    await real();
    expect(calls.where((c) => c.startsWith('PUT person') && c.contains('rahul@example.in')), hasLength(1));
    await show(t, a, Scaffold(body: SingleChildScrollView(child: const EmailSheet())));
    await t.tap(find.text('Remove my email'));
    await real();
    expect(calls.any((c) => c.startsWith('DELETE person')), true);
    expect(a.email, '');
    await done(t, a);
  });

  testWidgets('login: offered at the start and on Today, checked before it is sent', (t) async {
    final calls = <String>[];
    final a = AppState(store: MemoryStore(), notify: Notify(), server: Server('http://x', client: MockClient((r) async {
      calls.add(r.url.path);
      return http.Response('{}', 200);
    })), now: () => DateTime(2026, 6, 10, 10));
    await a.load(seed);
    await show(t, a, const Onboarding(), size: const Size(390, 1100));
    await t.tap(find.text('I have a login'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Log in'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Enter your password or recovery code.'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'meri chai 123');
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Log in'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('That email does not look right. Please check it.'), findsOneWidget, reason: 'only a recovery code goes without an email');
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(calls.where((c) => c.contains('account')), isEmpty);

    await t.pageBack();
    await t.pumpAndSettle();
    await a.put({'profile': {'name': 'Rahul', 'mode': 'husband', 'partner': 'Priya', 'married': true, 'gender': 'm'}});
    await show(t, a, const Scaffold(body: TodayTab()), size: const Size(390, 3000));
    await t.tap(find.text('Make a login'));
    await t.pumpAndSettle();
    expect(find.byType(MakeLoginPage), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'rahul@example.in');
    await t.enterText(find.byType(TextField).at(1), 'meri chai 123');
    await t.enterText(find.byType(TextField).at(2), 'meri chai 124');
    await t.tap(find.widgetWithText(FilledButton, 'Make a login'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text("The two passwords don't match."), findsOneWidget);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    // The list of first steps goes, then the login card alone asks once more.
    await t.tap(find.text('Hide this card'));
    await t.pumpAndSettle();
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
    expect(find.text('Make a login'), findsNothing);
    expect(calls.where((c) => c.contains('account')), isEmpty);
    await done(t, a);
  });

  testWidgets('a festival wish goes out, and I can react to my own message', (t) async {
    final a = await make(mode: 'husband', lang: 'en');
    await a.put({'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'peer': {'n': 'Priya', 'm': 'wife', 'hist': [[a.today - 1, null], [a.today - 30, a.today - 26]], 'about': {'food': 'Rajma'}}});
    await show(t, a, const FestPage(), size: const Size(390, 6000));
    await t.tap(find.text('Muslim'));
    await t.pumpAndSettle();
    expect(find.text('🪔'), findsNothing);
    await t.tap(find.text('All'));
    await t.pumpAndSettle();
    await t.tap(find.text('दिवाली'));
    await t.pumpAndSettle();
    final line = a.festival('e-diwali')!.wishes[1].get(true);
    await t.tap(find.text(line));
    await t.tap(find.byKey(const ValueKey('design-fatake')));
    await t.pumpAndSettle();
    expect(find.text(line), findsNWidgets(2), reason: 'on the card and in the list');
    await t.tap(find.textContaining('Send the wish'));
    await t.pumpAndSettle();
    expect([a.allLove.single['k'], a.allLove.single['x'], a.allLove.single['e'], a.allLove.single['v']], ['fest', line, 'e-diwali', 'fatake']);
    await t.pumpWidget(const SizedBox());
    await show(t, a, const ChatPage());
    await t.longPress(find.text(line));
    await t.pumpAndSettle();
    await t.tap(find.byWidgetPredicate((w) => w is BigEmoji && w.emoji == '😍'));
    await t.pumpAndSettle();
    expect(a.allLove.single['e1'], '😍');
    expect(find.text('😍'), findsOneWidget);
    // What she shows is in one place.
    await show(t, a, const PartnerPage(), size: const Size(390, 3000));
    expect(find.textContaining('On their period, day 2'), findsWidgets);
    expect(find.text('Rajma'), findsOneWidget);
    expect(find.textContaining('after 29 days'), findsOneWidget);
    await show(t, a, const HelpPage(), size: const Size(390, 3000));
    await t.enterText(find.byType(TextField), 'pin');
    await t.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    await done(t, a);
  });

  testWidgets('chat: a quote leads to its message, and typed words stay', (t) async {
    final a = await make(mode: 'husband', lang: 'en');
    final d = a.today, now = a.clockNow().millisecondsSinceEpoch;
    await a.put({
      'ui': {'tipHold': true, 'start': 'no', 'askLogin': 'no', 'askBackup': true},
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'peer': {'n': 'Priya'},
      'love': [
        for (var i = 0; i < 300; i++) {'id': 'm$i', 'd': d, 'at': now - 90000000 + i * 200000, 'k': 'note', 'x': 'Baat number $i ${'lambi ' * (i % 23 * 4)}', 'out': i.isEven, 'seen': d, 're': ?(i == 299 ? 'm4' : i == 5 ? 'm290' : null)},
      ],
    });
    await show(t, a, const Home());
    await t.tap(find.text('Chat'));
    await t.pumpAndSettle();
    expect(find.textContaining('Baat number 4 '), findsOneWidget, reason: 'only the quote of it');
    await t.tap(find.textContaining('You: Baat number 4 '));
    await t.pumpAndSettle();
    final far = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('Baat number 4 '));
    expect(far, findsOneWidget);
    expect(t.getCenter(far).dy, inInclusiveRange(120, 680));
    // And back down from there, to one that is newer.
    await t.ensureVisible(find.textContaining('You: Baat number 290 '));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('You: Baat number 290 '));
    await t.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('Baat number 290 ')), findsOneWidget);
    await t.tap(find.byTooltip('Go to the newest message'));
    await t.pumpAndSettle();
    expect(find.textContaining('Baat number 299 '), findsOneWidget);
    // A swipe opens the keyboard at once.
    expect(t.testTextInput.isVisible, false);
    await t.drag(find.textContaining('Baat number 299 '), const Offset(260, 0));
    await t.pumpAndSettle();
    expect(a.replyTo.value, 'm299');
    expect(t.testTextInput.isVisible, true);
    await t.enterText(find.byType(TextField), 'aadhi likhi baat');
    for (final tab in ['My day', 'Reminders', 'Us', 'Today']) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      await t.tap(find.text('Chat'));
      await t.pumpAndSettle();
      expect(find.text('aadhi likhi baat'), findsOneWidget, reason: tab);
    }
    expect(a.replyTo.value, 'm299');
    expect(jsonDecode((await a.store.readAll())['draft']!)['chat'], 'aadhi likhi baat', reason: 'also when the phone closes the app');
    await t.tap(find.byTooltip('Send'));
    await t.pumpAndSettle();
    expect([a.allLove.last['x'], a.allLove.last['re'], a.drafts['chat']], ['aadhi likhi baat', 'm299', null]);
    await done(t, a);
  });

  testWidgets('a form left without Save waits as a draft and is not shared', (t) async {
    final a = await make(mode: 'wife', lang: 'en');
    await show(t, a, const AboutMePage());
    await t.enterText(find.byType(TextField).first, 'Chai pehle');
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    expect(a.map('about'), isEmpty);
    await show(t, a, const AboutMePage());
    expect(find.text('Chai pehle'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Save'), 300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    expect([a.map('about').values.single, a.drafts['about']], ['Chai pehle', null]);
    await done(t, a);
  });

  testWidgets('photo: marks are drawn, undone and kept', (t) async {
    final a = await make(mode: 'husband', lang: 'en'), marks = <Stroke>[];
    final white = img.encodeJpg(img.Image(width: 60, height: 80)..clear(img.ColorRgb8(255, 255, 255)));
    await show(t, a, MarkPage((data: white, type: 'jpg', w: 60, h: 80, thumb: ''), marks));
    final box = t.getRect(find.byKey(const ValueKey('paper')));
    await t.dragFrom(box.center, const Offset(60, 40));
    await t.tap(find.byKey(const ValueKey('ink-Blue')));
    await t.tap(find.text('Circle'));
    await t.pumpAndSettle();
    await t.dragFrom(box.topLeft + const Offset(40, 40), const Offset(90, 70));
    await t.tapAt(box.center); // a tap with the circle leaves nothing
    await t.pumpAndSettle();
    expect([for (final m in marks) m.pen], [Pen.pencil, Pen.ring]);
    expect(marks.last.color, const Color(0xFF2F80FF));
    expect(marks.expand((m) => m.at).every((o) => o.dx >= 0 && o.dx <= 1 && o.dy >= 0 && o.dy <= 1), true);
    await t.tap(find.byTooltip('Undo'));
    await t.pumpAndSettle();
    expect(marks.length, 1);
    await t.tap(find.byTooltip('Redo'));
    await t.pumpAndSettle();
    expect(marks.length, 2);
    await done(t, a);
  });

  testWidgets('asking for a dish: pick, choose who cooks, send', (t) async {
    final a = await make(mode: 'husband');
    await a.put({'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}});
    await show(t, a, const WishPage('cook'));
    expect(find.text('Aage'), findsNothing);
    await t.ensureVisible(find.text('Saath banayein'));
    await t.pumpAndSettle();
    await t.tap(find.text('Saath banayein'));
    await t.ensureVisible(find.text('Biryani'));
    await t.tap(find.text('Biryani'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aage (1)'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Aaj ye saath me banayein? Biryani'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('chat: news on Today opens the chat, a tap answers, a reply is written', (t) async {
    final a = await make(mode: 'wife');
    await a.put({
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0},
      'love': [{'id': 'l', 'd': a.today, 'at': DateTime(2026, 6, 10, 9).millisecondsSinceEpoch, 'k': 'note', 'x': 'RAAZ', 'out': false}, {'id': 'b', 'd': a.today, 'at': DateTime(2026, 6, 10, 9, 5).millisecondsSinceEpoch, 'k': 'cook', 'x': 'Biryani?', 'out': false}],
    });
    await show(t, a, const Home());
    expect(find.text('RAAZ'), findsNothing);
    await t.tap(find.text('Kholo'));
    await t.pumpAndSettle();
    expect(find.text('RAAZ'), findsOneWidget);
    expect(a.newLove, isEmpty);
    await t.longPress(find.text('RAAZ'));
    await t.pumpAndSettle();
    await t.tap(find.text('🤗'));
    await t.pumpAndSettle();
    expect(a.loveOf('l')!['r'], 'hug');
    await t.longPress(find.text('RAAZ'));
    await t.pumpAndSettle();
    await t.tap(find.text('Jawab do'));
    await t.pumpAndSettle();
    expect(find.textContaining('Priyadarshini: RAAZ'), findsOneWidget);
    expect(find.text('Haan, zaroor'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('emoji: my own row, all of them behind the plus, and each moves in its way', (t) async {
    expect(emojiOnly('❤️'), ['❤️']);
    expect(emojiOnly('👍🏽 🇮🇳 👨‍👩‍👧')?.length, 3);
    for (final x in ['', 'ok ❤️', '123', '😀😀😀😀😀😀😀']) {
      expect(emojiOnly(x), null, reason: x);
    }
    expect([for (final e in ['❤️', '😂', '😭', '🔥', '🎉', '👋🏽', '🦋', '🚗', '🍕', '🐶', '🧵']) actOf(e)], [Act.beat, Act.laugh, Act.cry, Act.fire, Act.party, Act.wave, Act.fly, Act.drive, Act.eat, Act.jump, Act.pop]);
    for (final x in Act.values) {
      for (final at in [0.0, 1.0]) {
        final p = poseOf(x, at);
        expect(p.x.abs() + p.y.abs() + sin(p.turn).abs() + (p.sx - 1).abs() + (p.sy - 1).abs(), lessThan(.12), reason: '$x must start and end at rest');
      }
    }
    final a = await make(mode: 'wife');
    await a.put({
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0},
      'love': [{'id': 'l', 'd': a.today, 'at': 5, 'k': 'note', 'x': 'RAAZ', 'out': false, 'seen': a.today}],
    });
    await t.runAsync(Emoji.all);
    await show(t, a, const ChatPage());
    await t.longPress(find.text('RAAZ'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'butterfly');
    await t.pumpAndSettle();
    await t.tap(find.text('🦋'));
    await t.pumpAndSettle();
    expect(a.loveOf('l')!['r'], '🦋');
    expect(a.recentEmoji, ['🦋']);
    await t.longPress(find.text('RAAZ'));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(QuickRow), matching: find.text('🦋')));
    await t.pumpAndSettle();
    expect(a.loveOf('l')!['r'], null, reason: 'the same one again takes it back');
    await t.longPress(find.text('RAAZ'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ye emoji badlo'));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(InputChip), matching: find.text('🔥')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'तितली');
    await t.pumpAndSettle();
    await t.tap(find.text('🦋').last);
    await t.pumpAndSettle();
    expect(a.quick, contains('🦋'));
    expect(a.quick, isNot(contains('🔥')));
    await done(t, a);
  });

  testWidgets('this or that: my pick stays hidden until theirs', (t) async {
    final a = await make(mode: 'wife');
    await a.put({
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0},
      'love': [{'id': 'q', 'd': a.today, 'at': 5, 'k': 'game', 'x': 'Chai ya coffee?', 'g': {'id': 'g-01', 'a': 'Chai', 'b': 'Coffee', 'm': 1}, 'out': false, 'seen': a.today}],
    });
    await show(t, a, const ChatPage());
    expect(find.textContaining('Priyadarshini', findRichText: true).evaluate().length, 1, reason: 'only the title');
    await t.tap(find.text('Coffee'));
    await t.pumpAndSettle();
    expect(a.loveOf('q')!['r'], '1');
    expect(find.text('✓ Coffee  ·  aap  ·  Priyadarshini'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('an opened surprise fills the screen', (t) async {
    final a = await make(mode: 'wife');
    GiftScene.frozen = true;
    addTearDown(() => GiftScene.frozen = false);
    await show(t, a, const GiftPage({'s': 'box', 'x': 'Tumhare liye', 'out': false}));
    expect(t.getSize(find.byType(GiftScene)), const Size(390, 800));
    expect(t.getRect(find.text('Tumhare liye')).center.dx, closeTo(195, 2));
    expect(t.getRect(find.byIcon(Icons.close)).right, lessThan(60));
    await done(t, a);
  });

  testWidgets('a round is played inside its message, and stays one card', (t) async {
    final a = await make(mode: 'wife');
    await a.put({'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}});
    await show(t, a, const GamePage());
    await t.tap(find.byTooltip('Poora round bhejo').first);
    await t.pump(const Duration(seconds: 1));
    final x = a.list('love').single, q = x['q'] as List;
    expect((x['k'], q.length, x['out']), ('round', 10, true));
    await show(t, a, const ChatPage(), size: const Size(390, 900));
    expect(find.text(q[0][1]), findsOneWidget, reason: 'the sender sees the answers to choose from');
    expect(find.textContaining('ke jawab ka intezaar'), findsOneWidget);
    await a.put({'love': [...a.list('love'), {'id': 'z', 'd': a.today, 'at': (x['at'] as int) + 9, 'k': 'picks', 're': x['id'], 'v': '0101010101', 'x': 'jawab', 'out': false}]});
    await t.pumpAndSettle();
    expect(find.byType(Bubble), findsOneWidget);
    expect(find.text('✓ ${q[0][1]}  ·  Priyadarshini'), findsOneWidget);
    await t.tap(find.text('Main bhi khelun'));
    await t.pumpAndSettle();
    expect(find.textContaining('·  Priyadarshini'), findsNothing, reason: 'closed while mine are open');
    for (var i = 0; i < 10; i++) {
      await t.tap(find.text(q[i][1]));
      await t.pumpAndSettle();
    }
    expect(a.picksOf(x['id'], true), List.filled(10, 0));
    expect(find.text('10 me se 5 jawab ek jaise'), findsOneWidget);
    expect(find.byType(Bubble), findsOneWidget);
    expect(a.playOf(x['id']), isEmpty);
    await a.dropLove(x['id']);
    expect(a.allLove, isEmpty, reason: 'the answers go with their round');
    await done(t, a);
  });

  testWidgets('one question is answered with one tap in the chat', (t) async {
    final a = await make(mode: 'wife');
    await a.put({
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0},
      'love': [{'id': 'q', 'd': a.today, 'at': 5, 'k': 'round', 'x': 'Monday ko kya plan hai', 'q': [['Monday ko kya plan hai', 'Film', 'Ghar']], 'gr': 'own', 'out': false, 'seen': a.today}],
    });
    await show(t, a, const ChatPage());
    expect(find.text('Monday ko kya plan hai'), findsOneWidget);
    await t.tap(find.text('Ghar'));
    await t.pumpAndSettle();
    expect(a.picksOf('q', true), [1]);
    expect(find.text('✓ Ghar  ·  aap'), findsOneWidget);
    expect(find.byType(Bubble), findsOneWidget);
    await done(t, a);
  });

  testWidgets('coming home: one thing to a line, the time once', (t) async {
    final a = await make(mode: 'wife');
    J way(String x) => {'id': 'w', 'd': a.today, 'at': a.clockNow().millisecondsSinceEpoch - 60000, 'k': 'way', 'st': 'left', 'eta': 630, 'v': '🚌', 'x': x, 'out': false, 'seen': a.today};
    for (final x in ['Raaste me hoon, lagbhag 10:30 am tak ghar. Mil jaye to achha: ek hug. Kuch laana hai? Jaldi aata hoon', '🚌 Raaste me hoon, lagbhag 10:30\u00a0am tak ghar.\n🤗 Mil jaye to achha: ek hug\n💬 Jaldi aata hoon\n🛍️ Kuch laana hai?']) {
      expect(wayLines(way(x)).length, 4);
      await a.put({'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'love': [way(x)]});
      await show(t, a, const ChatPage());
      expect(find.textContaining('10:30'), findsOneWidget);
      double y(String s) => t.getTopLeft(find.textContaining(s)).dy;
      expect([y('Raaste me hoon') < y('10:30'), y('10:30') < y('Mil jaye'), y('Mil jaye') < y('laana hai?')], everyElement(true));
    }
    await t.tap(find.text('Kuch nahi, bas aa jao'));
    await t.pumpAndSettle();
    expect(a.loveOf('w')!['r'], 'none');
    await done(t, a);
  });

  testWidgets('no line of a poem runs into the next, on any phone', (t) async {
    final a = await make(mode: 'wife');
    for (final hindi in [true, false]) {
      for (final (w, scale) in [(230.0, 1.0), (284.0, 1.0), (284.0, 1.6)]) {
        for (final s in a.content.shayari) {
          final x = s.text.get(hindi);
          await show(t, a, Center(child: SizedBox(width: w, child: Material(child: Verse(x, style: const TextStyle(fontFamily: 'Baloo', fontSize: 18))))), scale: scale);
          expect(t.takeException(), null, reason: s.id);
          final parts = [for (final e in t.widgetList<Text>(find.byType(Text))) e.data!];
          expect(parts.join(' '), x.replaceAll('\n', ' '), reason: s.id);
          // Every line starts at the very left; what is left over never does.
          final starts = [for (final e in find.byType(Text).evaluate()) if (t.getTopLeft(find.byWidget(e.widget)).dx < (390 - w) / 2 + 9) (e.widget as Text).data!];
          expect(starts.length, x.split('\n').length, reason: s.id);
        }
      }
    }
    await done(t, a);
  });

  testWidgets('every list of kinds opens on all of them', (t) async {
    final a = await make(mode: 'wife');
    for (final p in const [StickerPage(), LovePage(), ShayariPage(), GamePage(), WishPage('cook'), WishPage('bring'), IdeasPage()]) {
      await show(t, a, p);
      expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Sab').first).selected, true, reason: '$p');
    }
    await show(t, a, const Scaffold(body: SingleChildScrollView(child: ThankSheet())));
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Sab')).selected, true);
    await done(t, a);
  });

  testWidgets('things to bring are ticked off one by one', (t) async {
    final a = await make(mode: 'husband');
    await a.put({
      'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0},
      'love': [{'id': 'b', 'd': a.today, 'at': 5, 'k': 'bring', 'x': 'Aate waqt ye le aana: Doodh ×2, Bread', 'o': ['Doodh ×2', 'Bread'], 'out': false, 'seen': a.today}],
    });
    await show(t, a, const ChatPage());
    expect(find.text('Aate waqt ye le aana'), findsOneWidget);
    await t.tap(find.text('Bread'));
    await t.pumpAndSettle();
    expect((a.loveOf('b')!['r'], a.toBring.length), ('got:1', 1));
    expect(find.textContaining('2 me se 1 le liya'), findsOneWidget);
    await t.tap(find.text('Doodh ×2'));
    await t.pumpAndSettle();
    expect((a.loveOf('b')!['r'], a.toBring.length), ('got', 0));
    await done(t, a);
  });

  testWidgets('luck picks a dish, and thanks names more than one reason', (t) async {
    final a = await make(mode: 'wife');
    await show(t, a, const WishPage('cook'));
    await t.tap(find.text('🎲'));
    await t.pumpAndSettle();
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.tap(find.text('Yahi khayenge'));
    await t.pumpAndSettle();
    expect(find.text('Aage (1)'), findsOneWidget);
    await show(t, a, const ThankSheet().scaffold);
    await t.tap(find.text('meri baat sunne'));
    await t.tap(find.text('mujhe hansane'));
    await t.pumpAndSettle();
    expect(find.text('Thank you 🌹 Meri baat sunne aur mujhe hansane ke liye'), findsOneWidget);
    await done(t, a);
  });

  testWidgets('a locked app does not mark messages as read', (t) async {
    final a = await make(mode: 'wife');
    await a.put({'lock': {'salt': 's', 'hash': 'x'}, 'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'love': [{'id': 'l', 'd': a.today, 'at': 1, 'k': 'note', 'x': 'RAAZ', 'out': false}]});
    await show(t, a, const ChatPage());
    expect(a.newLove.length, 1);
    a.covered.value = false;
    await t.pumpAndSettle();
    expect(a.newLove, isEmpty);
    await done(t, a);
  });

  testWidgets('question: partner answer opens after mine; calendar adds a past day', (t) async {
    final a = await make(mode: 'wife');
    await a.put({'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'panswers': {'${a.today}': {'q': a.question!.id, 't': 'x', 'x': 'RAAZ'}}});
    await show(t, a, Scaffold(body: ListView(children: const [QuestionCard()])));
    expect(find.textContaining('RAAZ'), findsNothing);
    await t.tap(find.text('Jawab likho'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'chai');
    await t.tap(find.text('Jawab do'));
    await t.pumpAndSettle();
    expect(find.textContaining('RAAZ'), findsOneWidget);
    await show(t, a, const CalendarPage());
    await t.tap(find.text('5'));
    await t.pumpAndSettle();
    await t.tap(find.text('Period is din shuru hua'));
    await t.pumpAndSettle();
    expect(a.periods.single.start, dayOf(DateTime.utc(2026, 6, 5)));
    await done(t, a);
  });

  testWidgets('doctor report is a PDF', (t) async {
    final a = await make(mode: 'wife');
    await a.put({'periods': [for (final x in [95, 66, 38, 9]) {'s': a.today - x, 'e': a.today - x + 4}], 'd:${a.today}': {'sym': ['cramps'], 'note': 'raaz'}});
    final pdf = await t.runAsync(() => buildReport(a));
    expect(String.fromCharCodes(pdf!.take(4)), '%PDF');
    if (Platform.environment['OUT'] case final o?) File('$o/report.pdf').writeAsBytesSync(pdf);
    await done(t, a);
  });

  // Any overflow or exception fails these. 320 wide with large text is the
  // hardest case a cheap phone will give us.
  for (final mode in ['wife', 'husband']) {
    for (final (lang, scale, b) in [('hg', 1.0, Brightness.light), ('en', 1.4, Brightness.dark)]) {
      testWidgets('every screen fits: $mode $lang x$scale', (t) async {
        final a = await make(mode: mode, lang: lang);
        final d = a.today;
        await a.put({
          'periods': [{'s': d - 59, 'e': d - 55}, {'s': d - 26, 'e': d - 22}],
          'pair': {'s': b64u(List.filled(32, 7)), 'side': 'A', 'seen': 0}, 'share': {'phase': true},
          'peer': {'n': 'Priyadarshini', 'phases': [[d, 'slow']], 'range': [d + 2, d + 5], 'hist': [[d - 27, d - 23], [d - 56, d - 51]], 'about': {'food': 'Rajma chawal, maa ke haath jaisa', 'angry': 'Thodi der akela chhod do, phir chai'}, 'need': {'d': d, 'v': 'chai'}, 'day': {'d': d, 'v': ['tired', 'talk']}, 'sym': {'d': d, 'v': ['cramps', 'mood']}, 'work': {'days': [1, 2, 3, 4, 5], 'start': 600, 'end': 1140, 'leave': 540, 'off': []}, 'care': [d]},
          'reminders': [{'id': 'a', 'type': 'medicine', 'title': 'BP ki dawai subah khane ke baad', 't': 540, 'rep': 'weekly', 'wds': [1, 2, 3, 4, 5, 6, 7], 'day': d, 'on': true, 'stock': 3}, {'id': 'b', 'type': 'birthday', 'title': 'Mummy ji ka birthday', 't': 540, 'day': d + 3, 'on': true}],
          'chores': [{'id': 'c', 'title': 'Doodh', 'mine': true, 'at': 1}, {'id': 'e', 'title': 'Bijli ka bill', 'mine': false, 'at': 1}],
          'shop': [{'id': 's', 'title': 'Atta aur doodh aur bachche ki dawai', 'got': true, 'at': 1}],
          'answers': {'$d': {'q': a.question!.id, 't': 'Aaj ka sabse achha pal?', 'x': 'Shaam ki chai chhat par'}}, 'panswers': {'$d': {'q': a.question!.id, 't': 'Aaj?', 'x': 'Tumhari hansi'}},
          'days': {'${d - 26}': {'sym': ['cramps', 'mood'], 'flow': 'heavy'}, '${d - 28}': {'sym': ['mood']}},
          'love': [
            {'id': 'l1', 'd': d, 'at': 1, 'k': 'note', 'x': 'Tum ho, to ghar ghar lagta hai, aur bheed me bhi nazar tumhi ko dhoondhti hai', 'out': false},
            {'id': 'l2', 'd': d, 'at': 2, 'k': 'coupon', 'x': '30 minute, bina phone, sirf tumhari baat', 'out': false, 'seen': d},
            {'id': 'l3', 'd': d, 'at': 3, 'k': 'letter', 'x': 'x' * 40, 'op': d + 5, 'out': false}, {'id': 'l4', 'd': d, 'at': 4, 'k': 'letter', 'x': 'Main yahin hoon. ' * 30, 'w': 'angry', 'out': false},
            {'id': 'b1', 'd': d, 'at': 6, 'k': 'bring', 'x': 'Aate waqt ye le aana: Chocolate, Gajra, Garam samose', 'i': ['w-chocolate', 'w-gajra', 'w-samosa', 'w-new'], 'out': false, 'seen': d},
            {'id': 'k1', 'd': d, 'at': 7, 'k': 'cook', 'x': 'Aaj ye khane ka mann hai: Biryani', 'i': ['w-biryani'], 'out': true, 'r': 'yes'},
            {'id': 'y1', 'd': d, 'at': 8, 'k': 'way', 'x': 'Raaste me hoon, lagbhag 7:10 pm tak ghar. Kuch laana hai?', 'eta': 1150, 'out': false, 'seen': d},
            {'id': 's1', 'd': d, 'at': 9, 'k': 'sticker', 'x': 'Pyar wali jhappi', 's': 'hug', 'out': false, 'seen': d},
            for (final (i, x) in ['❤️', '😂🔥', '🚗🦋🎉😴'].indexed) {'id': 'e$i', 'd': d, 'at': 10 + i, 'k': 'note', 'x': x, 'out': i.isEven, 'seen': d},
            {'id': 'p1', 'd': d, 'at': 20, 'k': 'pic', 'x': 'Chhat par', 'p': {'i': 'a' * 64, 'k': 'k', 'm': 'jpg', 'w': 300, 'h': 400, 't': ''}, 'out': false, 'seen': d}, {'id': 'p2', 'd': d, 'at': 21, 'k': 'pic', 'x': '📷', 'lost': true, 'p': {'i': 'b' * 64, 'k': 'k', 'm': 'gif', 'w': 900, 'h': 300, 't': 'zz'}, 'out': true},
            {'id': 'g1', 'd': d, 'at': 22, 'k': 'gift', 'x': 'Ye sirf tumhare liye', 's': 'moon', 'out': false, 'seen': d}, {'id': 'm1', 'd': d, 'at': 23, 'k': 'mile', 'x': 'Pehli mulaqat, station ke bahar wali chai ki dukaan', 'dt': d - 2000, 'out': true},
            {'id': 'q1', 'd': d, 'at': 24, 'k': 'game', 'x': 'Doston ki party ya sirf hum dono?', 'g': {'id': 'g-01', 'a': 'Party', 'b': 'Hum dono', 'm': 1}, 'out': true, 'r': '1'}, {'id': 'q2', 'd': d, 'at': 25, 'k': 'game', 'x': 'Chai ya coffee?', 'g': {'id': 'g-02', 'a': 'Chai', 'b': 'Coffee', 'm': 1}, 'out': false, 'seen': d},
            {'id': 'r1', 'd': d, 'at': 30, 'k': 'round', 'x': '🍛 Khana-peena: 2 sawaal', 'gr': 'khana', 'q': [['Raat ke 12 baje kya khayein?', 'Garam noodles', 'Ice cream'], ['Roti ya chawal?', 'Roti', 'Chawal']], 'out': false, 'seen': d},
            {'id': 'r2', 'd': d, 'at': 31, 'k': 'round', 'x': '🌠 Sapne: 2 sawaal', 'gr': 'sapne', 'q': [['Lottery lage to pehle?', 'Ghar', 'Duniya ghoomna'], ['60 ki umar me?', 'Pahaad me ghar', 'Bachchon ke paas']], 'out': true}, {'id': 'r3', 'd': d, 'at': 32, 'k': 'picks', 'x': '2 sawaalon ke jawab de diye', 're': 'r2', 'v': '01', 'out': false, 'seen': d}, {'id': 'r4', 'd': d, 'at': 33, 'k': 'picks', 'x': 'x', 're': 'r2', 'v': '11', 'out': true},
            {'id': 'c1', 'd': d, 'at': 34, 'k': 'choose', 'x': 'Raat ko kya khayein? Tum chuno.', 'o': ['Paneer butter masala', 'Sarson ka saag, makki ki roti'], 'out': false, 'seen': d}, {'id': 'c2', 'd': d, 'at': 35, 'k': 'choose', 'x': 'Aaj kya khayein?', 'o': ['Poha', 'Upma'], 'r': '1', 'out': true},
            {'id': 'b2', 'd': d, 'at': 36, 'k': 'bring', 'x': 'Aaj hi ye chahiye: Doodh ×2, Dhaniya, mirch, nimbu', 'o': ['Doodh ×2', 'Dhaniya, mirch, nimbu'], 'r': 'got:0', 'out': false, 'seen': d},
            {'id': 'y2', 'd': d, 'at': a.clockNow().millisecondsSinceEpoch - 600000, 'k': 'way', 'x': 'Raaste me hoon', 'st': 'left', 'v': '🚌', 'eta': 620, 'out': false, 'seen': d}, {'id': 'y3', 'd': d, 'at': a.clockNow().millisecondsSinceEpoch - 500000, 'k': 'way', 'x': 'Raaste me hoon', 'st': 'near', 'out': true}, {'id': 'y4', 'd': d, 'at': a.clockNow().millisecondsSinceEpoch - 5 * 3600000, 'k': 'way', 'x': 'Kab tak ghar aana hoga?', 'st': 'ask', 'out': false, 'seen': d},
            {'id': 'f1', 'd': d, 'at': 40, 'k': 'fest', 'x': 'Shubh Diwali! Mere ghar ki roshni tum ho.', 'e': 'e-diwali', 'out': false, 'seen': d, 'e1': '😍', 'e2': '❤️'}, {'id': 'f2', 'd': d, 'at': 41, 'k': 'fest', 'x': 'Naya tyohaar', 'e': 'e-kal', 'out': true, 'r': 'e:🔥', 'e1': '😄'},
            {'id': 'l5', 'd': d, 'at': 5, 'k': 'coupon', 'x': 'Ek date', 'out': true, 'r': 'hug', 'u': d},
          ],
          'info': {'blood': 'B+'}, 'gifts': [{'id': 'g', 'x': 'Haath ki ghadi', 'p': 125000, 'got': false}],
          'thanks': [{'id': 'x', 'd': d, 'x': 'chai ke liye', 'out': false}], 'likes': [{'id': 'l', 'x': 'adrak wali chai', 'like': true}],
          'work': {'days': [1, 2], 'start': 600, 'end': 1140, 'leave': 540, 'before': 15, 'off': [d + 9], 'remind': true},
        });
        final size = scale > 1 ? const Size(320, 640) : const Size(390, 800);
        final screens = <Widget>[
          const Home(), const DayPage().scaffold, const RemindersPage().scaffold, const UsPage().scaffold, const ReminderEditor(), const PartnerWorkPage(), const LikesPage(),
          const SharePage(), const PairPage(), const PremiumPage(), const BackupPage(), const RestorePage(), const MakeLoginPage(), const LoginPage(), const RecoveryPage('ABCDEFGHJKLMNPQRSTUV'), const SettingsPage(), const ReportPage(),
          const ThankSheet().scaffold, const ChoreSheet().scaffold, const PinSheet().scaffold, const EmailSheet().scaffold, const FeedbackSheet().scaffold, const Onboarding(),
          const FestPage(), const FestDay('e-diwali'), const FestDay('e-newyear'), MarkPage((data: img.encodeJpg(img.Image(width: 60, height: 80)), type: 'jpg', w: 60, h: 80, thumb: ''), []), FestCardPage({'id': 'f1', 'k': 'fest', 'x': 'Shubh Diwali! Mere ghar ki roshni tum ho.', 'e': 'e-diwali', 'out': false}), const PartnerPage(), const AboutMePage(), const HelpPage(),
          const IdeasPage(), const MonthPage(), const BreathPage(), const InfoPage(), const AnswersPage(), const CalendarPage(), const InsightsPage(), DaySheet(d - 26).scaffold,
          const LovePage(), const ShayariPage(), const CouponPage(), const LettersPage(), const ChatPage(), const JoinedPage(), const MoreSheet().scaffold, const ActSheet({'id': 'l1', 'k': 'note', 'x': 'x', 'out': false}).scaffold, const LoveSheet('l1').scaffold, const LoveSheet('l2').scaffold, const LoveSheet('l4').scaffold, const LoveSheet('l5').scaffold,
          const LoveSheet('b1').scaffold, const LoveSheet('k1').scaffold, const LoveSheet('y1').scaffold, const LoveSheet('s1').scaffold, const WishPage('cook'), const WishPage('bring'), const WayPage(), const StickerPage(), const CreditsPage(), const GamePage(), const RoundPage('r1'), const RoundPage('r2'), const RoundPage('gone'), const TripCards().scaffold, const StoryPage(), const GiftMaker(), const AlbumPage(), const PhotoSheet().scaffold, const WallSheet().scaffold, const QuickEdit().scaffold, const ChatSearch(), const PhotoPage('p1'), GiftPage(a.loveOf('g1')!),
          const SendSheet(text: 'x', kind: 'sticker', extra: {'s': 'way'}).scaffold,
          SendSheet(text: a.content.shayari.first.text.get(a.hindi), kind: 'poem', by: 'Ghalib').scaffold, const SendSheet(kind: 'coupon').scaffold,
        ];
        for (final s in screens) {
          await show(t, a, s, size: size, scale: scale, b: b);
          for (final sc in find.byType(ListView).evaluate().toList()) {
            if (!sc.mounted) continue; // one inside another may have scrolled away
            await t.drag(find.byWidget(sc.widget), const Offset(0, -1500), warnIfMissed: false);
            await t.pumpAndSettle();
          }
          final e = t.takeException();
          expect(e, null, reason: '$s ${e is FlutterError ? e.toStringDeep() : ''}');
          await t.pumpWidget(const SizedBox());
        }
        if (mode == 'wife') {
          await a.put({'preg': {'due': d + 120, 'ask': [{'id': 'q', 'x': 'Kya main bus me safar kar sakti hoon?', 'ok': false}]}});
          await show(t, a, const PregnancyPage().scaffold, size: size, scale: scale, b: b);
          expect(t.takeException(), null);
          expect(find.textContaining(lang == 'hg' ? 'Hafta 22' : 'Week 22'), findsOneWidget);
        }
        await done(t, a);
      });
    }
  }

  test('white text stays readable on the main card at every hour', () {
    double c(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }

    for (final t in tones.values) {
      for (final base in [t.$1, t.$2]) {
        for (var h = 0; h < 24; h++) {
          for (final g in dayLight(base, h).colors) {
            expect(c(Color.alphaBlend(Colors.white.withValues(alpha: .85), g), g), greaterThan(4.5), reason: '$base at $h');
          }
        }
      }
    }
  });

  testWidgets('petals fall once, go away, and respect less motion', (t) async {
    Widget app(bool still) => MaterialApp(theme: themeOf(Brightness.light), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: still), child: w!), home: Builder(builder: (c) => TextButton(onPressed: () => petals(c), child: const Text('go'))));
    await t.pumpWidget(app(true));
    await t.tap(find.text('go'));
    await t.pump();
    expect(find.byType(Petals), findsNothing);
    await t.pumpWidget(app(false));
    await t.tap(find.text('go'));
    await t.pump();
    expect(find.byType(Petals), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byType(Petals), findsNothing);
  });
}

extension on Widget {
  Widget get scaffold => Scaffold(body: SafeArea(child: this is ThankSheet || this is ChoreSheet || this is PinSheet || this is DaySheet || this is LoveSheet || this is SendSheet ? SingleChildScrollView(child: this) : this));
}

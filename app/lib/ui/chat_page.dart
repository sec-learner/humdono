import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/dates.dart';
import 'home.dart' show ThankSheet;
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';
import 'pair_page.dart';
import 'premium_page.dart';
import 'setup.dart';
import 'wish_page.dart';

/// Everything the two have sent each other, in one place and in order.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final c = TextEditingController(), scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => setState(() {});

  /// Only what a person can really see counts as read: not behind the PIN,
  /// not under another page, not while the phone is in a pocket.
  void _seen(AppState a) {
    final s = WidgetsBinding.instance.lifecycleState;
    if (a.newLove.isEmpty || a.covered.value || (s != null && s != AppLifecycleState.resumed) || ModalRoute.of(context)?.isCurrent == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) a.markSeen().ignore();
    });
  }

  Future<void> _send(AppState a) async {
    final x = c.text.trim();
    if (x.isEmpty) return;
    c.clear();
    final re = a.replyTo.value;
    a.replyTo.value = null;
    await a.sendLove('note', x, extra: {'re': ?re});
    if (scroll.hasClients) scroll.jumpTo(0);
    a.auto ? a.syncNow().ignore() : mounted ? await deliver(context) : null;
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, l = a.timeline;
    return ListenableBuilder(listenable: Listenable.merge([a.covered, a.replyTo]), builder: (context, _) {
      _seen(a);
      final re = a.loveOf(a.replyTo.value);
      return Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.partner, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleLarge),
            if (a.paired)
              Row(children: [
                Icon(a.syncError != null ? Icons.cloud_off_outlined : Icons.lock_outline, size: 13, color: p.mut),
                const SizedBox(width: 4),
                Expanded(child: Text(a.syncError == 'offline' ? a.tr('Internet ka intezaar', 'Waiting for internet') : a.tr('Sirf aap dono padh sakte ho', 'Only you two can read this'), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
              ]),
          ]),
          actions: [if (a.paired) IconButton(tooltip: a.tr('Jodne ki settings', 'Connection settings'), icon: const Icon(Icons.tune), onPressed: () => context.go(const SharePage()))],
        ),
        body: SafeArea(child: Column(children: [
          if (a.paired && a.server.on && !a.auto) _Strip(
            a.tr('Message abhi apne aap nahi jaate.', 'Messages do not go by themselves yet.'), a.tr('Chalu karo', 'Turn on'),
            () => a.premium ? a.set('autoSync', true) : context.go(const PremiumPage()),
          ),
          if (a.auto) const SetupStrip(),
          Expanded(
            child: !a.paired
                ? const _NotPaired()
                : l.isEmpty
                ? Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: Column(children: [const Mark(size: 64), const SizedBox(height: 18), Text(a.tr('Pehla message bhejo. Yahan sab jama rahega.', 'Send the first message. Everything is kept here.'), textAlign: TextAlign.center, style: context.text.bodyLarge)])))
                : ListView.builder(
                    controller: scroll, reverse: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), itemCount: l.length,
                    itemBuilder: (context, n) {
                      final i = l.length - 1 - n, x = l[i], day = _day(x), first = i == 0 || _day(l[i - 1]) != day;
                      return Column(key: ValueKey('${x['k']}${x['id']}${x['out']}'), children: [
                        if (first) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(day == a.today ? a.tr('Aaj', 'Today') : day == a.today - 1 ? a.tr('Kal', 'Yesterday') : '${weekdayName(weekdayOf(day), a.en)}, ${shortDate(day)}', style: context.text.bodySmall)),
                        _Swipe(x, child: Bubble(x)),
                      ]);
                    }),
          ),
          if (a.paired) ...[
            if (re != null) Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 0), padding: const EdgeInsets.only(left: 12), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Expanded(child: Text('${re['out'] == true ? a.tr('Aap', 'You') : a.partner}: ${brief(a, re)}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                IconButton(tooltip: a.tr('Jawab band karo', 'Stop replying'), icon: const Icon(Icons.close, size: 20), onPressed: () => a.replyTo.value = null),
              ]),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(4, 6, 8, 8), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(tooltip: a.tr('GIF, khana, shayari aur baaki', 'GIF, food, shayari and more'), icon: const Icon(Icons.add_circle_outline, size: 28), onPressed: () => context.sheet(const MoreSheet())),
              Expanded(child: TextField(
                controller: c, minLines: 1, maxLines: 5, textCapitalization: TextCapitalization.sentences, inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                decoration: InputDecoration(isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13), hintText: a.tr('Message likho', 'Write a message')),
              )),
              const SizedBox(width: 6),
              IconButton.filled(tooltip: a.tr('Bhejo', 'Send'), iconSize: 24, onPressed: c.text.trim().isEmpty ? null : () => _send(a), icon: const Icon(Icons.send)),
            ])),
          ],
        ])),
      );
    });
  }

  static int _day(J x) => dayOf(DateTime.fromMillisecondsSinceEpoch(x['at']));
}

/// One line that stands for a message, in quotes and in the reply bar.
String brief(AppState a, J x) => x['k'] == 'letter' ? a.tr('Chitthi', 'A letter') : x['k'] == 'sticker' ? 'GIF: ${x['x']}' : x['x'];

class _Strip extends StatelessWidget {
  final String text, button;
  final VoidCallback onTap;
  const _Strip(this.text, this.button, this.onTap);
  @override
  Widget build(BuildContext context) => Container(color: context.pal.soft, padding: const EdgeInsets.fromLTRB(16, 4, 8, 4), child: Row(children: [Expanded(child: Text(text)), TextButton(onPressed: onTap, child: Text(button))]));
}

class _NotPaired extends StatelessWidget {
  const _NotPaired();
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: Column(children: [
      const Mark(size: 76),
      const SizedBox(height: 22),
      Text(a.inviting ? a.tr('${a.partner} ke judne ka intezaar', 'Waiting for ${a.partner} to join') : a.tr('Yahan aap dono ki baatein rahengi', 'Your conversation will live here'), textAlign: TextAlign.center, style: context.text.titleLarge),
      const SizedBox(height: 8),
      Text(a.tr('Message, GIF, khane ki farmaish, sab ek jagah. Ise aap dono ke alawa koi nahi padh sakta.', 'Messages, GIFs, food requests, all in one place. Nobody but you two can read it.'), textAlign: TextAlign.center),
      const SizedBox(height: 22),
      Doing(a.inviting ? a.tr('Link dobara dekho', 'See the link again') : a.tr('${a.partner} ko jodo', 'Connect ${a.partner}'), () async => context.go(const PairPage()).ignore()),
    ])));
  }
}

/// Pull a message to the right to answer it.
class _Swipe extends StatelessWidget {
  final J x;
  final Widget child;
  const _Swipe(this.x, {required this.child});
  @override
  Widget build(BuildContext context) {
    if (const {'thanks', 'answer'}.contains(x['k']) || context.app.sealed(x)) return child;
    return Dismissible(
      key: ValueKey('swipe${x['id']}'), direction: DismissDirection.startToEnd, dismissThresholds: const {DismissDirection.startToEnd: .2},
      background: Align(alignment: Alignment.centerLeft, child: Icon(Icons.reply, color: context.pal.mut)),
      confirmDismiss: (_) async {
        context.appNow.replyTo.value = x['id'];
        return false;
      },
      child: child,
    );
  }
}

class Bubble extends StatelessWidget {
  final J x;
  const Bubble(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, mine = x['out'] == true, k = x['k'] as String;
    final ink = mine ? p.onNeel : p.ink, dim = ink.withValues(alpha: .72), haldi = mine ? Pal.dark.haldi : p.ink;
    final quoted = a.loveOf(x['re']), answers = replies[k], sticker = x['s'] as String?;
    final shut = k == 'letter' && !mine && (a.sealed(x) || x['seen'] == null);
    Widget small(String s, [IconData? i]) => Padding(padding: const EdgeInsets.only(bottom: 2), child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (i != null) ...[Icon(i, size: 17, color: haldi), const SizedBox(width: 6)],
          Flexible(child: Text(s, style: TextStyle(color: haldi, fontSize: 14, fontWeight: FontWeight.w600))),
        ]));
    final body = Text(shut ? (a.sealed(x) ? a.tr('${shortDate(x['op'])} ko khulegi', 'Opens on ${shortDate(x['op'])}') : a.tr('Kholne ke liye dabao', 'Tap to open')) : x['hide'] == true ? a.tr('Aaj ke sawaal ka jawab diya. “Aaj” page par aap jawab doge to khulega.', 'Answered the question. It opens once you answer on the “Today” page.') : k == 'thanks' ? a.tr('Thank you, ${x['x']}', 'Thank you, ${x['x']}') : x['x'],
        style: TextStyle(color: ink, fontSize: k == 'poem' ? 18 : 17, height: 1.4, fontFamily: k == 'poem' ? 'Baloo' : 'Mukta', fontVariations: k == 'poem' ? const [FontVariation('wght', 600)] : null));
    final pics = [for (final i in x['i'] as List? ?? const []) ...a.content.wishes.where((w) => w.id == i)].take(3).toList();
    final at = DateTime.fromMillisecondsSinceEpoch(x['at']);
    final foot = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(clock(at.hour * 60 + at.minute), style: TextStyle(fontSize: 12, color: sticker == null ? dim : p.mut)),
      if (mine && !const {'thanks', 'answer'}.contains(k)) ...[
        const SizedBox(width: 4),
        // Whether it arrived, never whether it was read: that would only press.
        Icon(x['ok'] == true ? Icons.done_all : x['up'] == true ? Icons.done : Icons.schedule, size: 15, color: sticker == null ? dim : p.mut,
            semanticLabel: x['ok'] == true ? a.tr('Unke phone par pahunch gaya', 'Reached their phone') : x['up'] == true ? a.tr('Bhej diya', 'Sent') : a.tr('Jaana baaki hai', 'Not sent yet')),
      ],
    ]);
    final said = x['r'] == null ? null : answers == null ? reactions[x['r']] : say(a, answers)[x['r']];
    final box = sticker != null
        ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [ClipRRect(borderRadius: BorderRadius.circular(18), child: StickerArt(sticker, text: x['x'], size: 170)), const SizedBox(height: 3), foot])
        : Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
            decoration: BoxDecoration(color: mine ? p.neel : p.card, border: mine ? null : Border.all(color: p.line), boxShadow: mine ? null : softShadow(context), borderRadius: BorderRadius.circular(18).copyWith(bottomRight: mine ? const Radius.circular(5) : null, bottomLeft: mine ? null : const Radius.circular(5))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (quoted != null) Container(margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.fromLTRB(10, 5, 10, 5), decoration: BoxDecoration(color: ink.withValues(alpha: .09), borderRadius: BorderRadius.circular(9)), child: Text('${quoted['out'] == true ? a.tr('Aap', 'You') : a.partner}: ${brief(a, quoted)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: dim, fontSize: 14))),
              if (pics.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8, top: 3), child: Row(children: [for (final w in pics) Expanded(child: Padding(padding: const EdgeInsets.only(right: 5), child: ClipRRect(borderRadius: BorderRadius.circular(11), child: AspectRatio(aspectRatio: pics.length == 1 ? 1.7 : 1, child: WishPic(w)))))])),
              ...switch (k) {
                'coupon' => [small(x['u'] == null ? 'Love coupon' : a.tr('Coupon, ${shortDate(x['u'])} ko istemal hua', 'Coupon, used on ${shortDate(x['u'])}'), Icons.confirmation_number_outlined)],
                'letter' => [small(x['w'] == null ? a.tr('Chitthi', 'Letter') : say(a, openWhen)[x['w']] ?? '', shut ? Icons.mail_lock_outlined : Icons.drafts_outlined)],
                'answer' => [small(x['t'] ?? '', Icons.help_outline)],
                'way' => [small(a.tr('Ghar aana', 'Coming home'), Icons.directions_walk)],
                'thanks' => [small(a.tr('Shukriya', 'Gratitude'), Icons.favorite)],
                _ => const <Widget>[],
              },
              body,
              if (x['by'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(x['by'], style: TextStyle(color: dim, fontSize: 14))),
              Align(alignment: Alignment.centerRight, widthFactor: 1, child: foot),
            ]),
          );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(padding: const EdgeInsets.only(bottom: 8), child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * .8).clamp(0, 440)),
        child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          Semantics(button: true, child: GestureDetector(
            onTap: a.sealed(x) && !mine ? null : () => k == 'thanks' || k == 'answer' ? null : openLove(context, x),
            onLongPress: a.sealed(x) && !mine ? null : () => context.sheet(ActSheet(x)), child: box,
          )),
          if (!mine && answers != null && x['r'] == null && x['d'] >= a.today - 1)
            Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final e in say(a, answers).entries) ActionChip(label: Text(e.value), onPressed: () => _react(context, e.key))]))
          else if (said != null)
            Padding(padding: const EdgeInsets.only(top: 3), child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)), child: Text(answers == null ? said : '${mine ? a.partner : a.tr('Aap', 'You')}: $said', style: const TextStyle(fontSize: 15)))),
        ]),
      )),
    );
  }

  Future<void> _react(BuildContext context, String r) async {
    final a = context.appNow;
    await a.reactLove(x['id'], r);
    if (a.auto) {
      a.syncNow().ignore();
    } else if (context.mounted) {
      await deliver(context);
    }
  }
}

/// What can be done with one message.
class ActSheet extends StatelessWidget {
  final J x;
  const ActSheet(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, plain = const {'thanks', 'answer'}.contains(x['k']);
    ListTile act(IconData i, String t, Future<void> Function() f) => ListTile(contentPadding: EdgeInsets.zero, leading: Icon(i), title: Text(t), onTap: () {
          Navigator.pop(context);
          f().ignore();
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!plain && x['out'] != true && replies[x['k']] == null)
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final r in reactions.entries)
            IconButton(tooltip: r.key, isSelected: x['r'] == r.key, onPressed: () {
              Navigator.pop(context);
              a.reactLove(x['id'], r.key).then((_) => a.auto ? a.syncNow() : null).ignore();
            }, icon: Text(r.value, style: const TextStyle(fontSize: 28))),
        ]),
      if (!plain) act(Icons.reply, a.tr('Jawab do', 'Reply'), () async => a.replyTo.value = x['id']),
      if (x['hide'] != true) act(Icons.copy, a.tr('Copy karo', 'Copy'), () => Clipboard.setData(ClipboardData(text: x['x']))),
      if (x['hide'] != true) act(Icons.share_outlined, a.tr('Kahin aur bhejo', 'Share elsewhere'), () => SharePlus.instance.share(ShareParams(text: x['x']))),
      if (!plain) act(Icons.delete_outline, a.tr('Mere phone se hatao', 'Remove from my phone'), () => a.dropLove(x['id'])),
    ]);
  }
}

/// Everything else that can be sent from the chat.
class MoreSheet extends StatelessWidget {
  const MoreSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    final all = <(IconData, String, Widget)>[
      (Icons.gif_box_outlined, 'GIF', const StickerPage()), (Icons.restaurant, a.tr('Kya khayein?', 'What to eat?'), const WishPage('cook')),
      (Icons.shopping_bag_outlined, a.tr('Ye le aana', 'Please bring'), const WishPage('bring')), (Icons.directions_walk, a.tr('Ghar aa rahe hain', 'Coming home'), const WayPage()),
      (Icons.auto_stories_outlined, a.tr('Shayari', 'Shayari'), const ShayariPage()), (Icons.format_quote, a.tr('Bane banaye message', 'Ready lines'), const LovePage()),
      (Icons.confirmation_number_outlined, a.tr('Love coupon', 'Love coupon'), const CouponPage()), (Icons.mail_lock_outlined, a.tr('Chitthi', 'Letter'), const LettersPage()),
    ];
    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 300 ? 2 : 3, w = (c.maxWidth - (n - 1) * 8) / n;
      Widget tile(IconData i, String t, VoidCallback f) => SizedBox(width: w, child: Material(color: context.pal.card, borderRadius: BorderRadius.circular(16), child: InkWell(borderRadius: BorderRadius.circular(16), onTap: f, child: Padding(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6), child: Column(children: [Icon(i, size: 28), const SizedBox(height: 6), Text(t, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall!.copyWith(color: context.pal.ink))])))));
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, t, page) in all) tile(i, t, () {
          final nav = Navigator.of(context)..pop();
          nav.push(MaterialPageRoute<void>(builder: (_) => page));
        }),
        tile(Icons.favorite_border, 'Thank you', () {
          final root = Navigator.of(context)..pop();
          root.context.open(const ThankSheet());
        }),
      ]);
    });
  }
}

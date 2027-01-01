import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/dates.dart';
import 'backup_page.dart';
import 'emoji.dart';
import 'fun_page.dart';
import 'fest_page.dart';
import 'gift.dart';
import 'home.dart' show ThankSheet;
import 'round_page.dart';
import 'trip.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';
import 'pair_page.dart';
import 'photo_page.dart';
import 'premium_page.dart';
import 'setup.dart';
import 'wall.dart';
import 'wish_page.dart';

/// Everything the two have sent each other, in one place and in order.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  late final c = Draft(context.appNow, 'chat');
  late final AppState app = context.appNow;
  final scroll = ScrollController(), focus = FocusNode();
  final _built = <String, BuildContext>{}; // the messages that are laid out now
  String? _lit;
  int _flash = 0;
  bool emoji = false;
  String? _last; // the newest message seen so far
  Uint8List? _own;
  int? _ownN;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(() => setState(() {}));
    app.goTo.addListener(_goTo);
    app.replyTo.addListener(_answer);
    WidgetsBinding.instance.addPostFrameCallback((_) => _goTo());
    if (app.writeNow) _answer();
    focus.addListener(() => focus.hasFocus && emoji ? setState(() => emoji = false) : null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    app.goTo.removeListener(_goTo);
    app.replyTo.removeListener(_answer);
    c.dispose();
    scroll.dispose();
    focus.dispose();
    super.dispose();
  }

  /// Choosing a message to answer means wanting to write, so the keyboard
  /// opens. It is asked for by itself too: a field that still has the focus
  /// does not bring back a keyboard that was put away.
  void _answer() {
    if (app.replyTo.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      app.writeNow = false;
      focus.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show').ignore();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _goTo() {
    final id = app.goTo.value;
    if (!mounted || id == null) return;
    app.goTo.value = null;
    _jump(id).ignore();
  }

  /// Goes to a message and lights it up. Far ones have no place yet, so the
  /// list is moved by a good guess until the message is there.
  Future<void> _jump(String id) async {
    final l = app.timeline, re = app.loveOf(id), want = l.any((x) => x['id'] == id) ? id : re?['re'];
    final i = l.indexWhere((x) => x['id'] == want);
    if (i < 0 || !scroll.hasClients) return context.say(app.tr('Wo message ab yahan nahi hai.', 'That message is no longer here.'));
    final place = {for (final (k, x) in l.indexed) x['id'] as String: l.length - 1 - k}, n = l.length - 1 - i;
    for (var step = 0; step < 90 && !_built.containsKey(want); step++) {
      final here = [for (final k in _built.keys) ?place[k]]..sort(), p = scroll.position;
      if (here.isEmpty) break;
      final each = (p.viewportDimension + 500) / here.length, off = n > here.last ? n - here.last : n - here.first;
      final by = (off * each).clamp(-p.viewportDimension * 15, p.viewportDimension * 15), least = p.viewportDimension * .6;
      final to = (p.pixels + (by.abs() < least ? least * by.sign : by)).clamp(p.minScrollExtent, p.maxScrollExtent);
      if (to == p.pixels) break;
      scroll.jumpTo(to);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !scroll.hasClients) return;
    }
    final at = _built[want];
    if (at == null || !at.mounted) return;
    setState(() {
      _lit = want;
      _flash++;
    });
    await Scrollable.ensureVisible(at, alignment: .5, duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _add(String e) {
    final s = c.selection, t = c.text, at = s.isValid ? s.start : t.length, to = s.isValid ? s.end : t.length;
    c.value = TextEditingValue(text: t.replaceRange(at, to, e), selection: TextSelection.collapsed(offset: at + e.length));
  }

  /// An emoji that just came, or just went, has its moment over the screen.
  void _moment(AppState a) {
    final l = a.timeline;
    if (l.isEmpty || l.last['id'] == _last) return;
    final x = l.last, first = _last == null;
    _last = x['id'];
    if (first && (x['out'] == true || x['seen'] != null)) return;
    final e = x['k'] == 'note' ? emojiOnly(x['x']) : null;
    if (e == null || a.covered.value || ModalRoute.of(context)?.isCurrent == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? burst(context, e.first) : null);
  }

  /// The person's own background is read once, and again when they change it.
  void _wall(AppState a) {
    if (a.setting('wall', 'auto') != 'own' || _ownN == a.setting('wallN', 0)) return;
    _ownN = a.setting('wallN', 0);
    a.store.getPic('wall').then((b) => mounted ? setState(() => _own = b) : null).ignore();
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
      _moment(a);
      _wall(a);
      final re = a.loveOf(a.replyTo.value);
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 14,
          title: Row(children: [
            Container(
              width: 42, height: 42, margin: const EdgeInsets.only(right: 11), alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: softShadow(context), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: a.wife ? [p.him, Color.lerp(p.him, p.neel, .55)!] : [p.her, Color.lerp(p.her, p.haldi, .55)!])),
              child: Text(a.partner.characters.first.toUpperCase(), textScaler: TextScaler.noScaling, style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? p.bg : Colors.white, fontFamily: 'Baloo', fontSize: 21, height: 1.2, fontVariations: const [FontVariation('wght', 700)])),
            ),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.partner, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleLarge),
            if (a.paired)
              Row(children: [
                Icon(a.syncError != null ? Icons.cloud_off_outlined : Icons.lock_outline, size: 13, color: p.mut),
                const SizedBox(width: 4),
                Expanded(child: Text(a.syncError == 'offline' ? a.tr('Internet ka intezaar', 'Waiting for internet') : a.tr('Sirf aap dono padh sakte ho', 'Only you two can read this'), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
              ]),
          ])),
          ]),
          actions: [
            if (l.isNotEmpty) IconButton(tooltip: a.tr('Chat me dhoondho', 'Search the chat'), icon: const Icon(Icons.search), onPressed: () => context.go(const ChatSearch())),
            IconButton(tooltip: a.tr('Chat ka rang', 'Chat background'), icon: const Icon(Icons.palette_outlined), onPressed: () => context.open(const WallSheet())),
            if (a.paired) IconButton(tooltip: a.tr('Jodne ki settings', 'Connection settings'), icon: const Icon(Icons.tune), onPressed: () => context.go(const SharePage())),
          ],
        ),
        body: ChatWall(a.setting('wall', 'auto'), own: _own, child: SafeArea(child: Column(children: [
          if (a.paired && a.server.on && !a.auto) _Strip(
            a.tr('Message abhi apne aap nahi jaate.', 'Messages do not go by themselves yet.'), a.tr('Chalu karo', 'Turn on'),
            () => a.premium ? a.set('autoSync', true) : context.go(const PremiumPage()),
          ),
          if (a.auto) const SetupStrip(),
          if (a.paired && l.isNotEmpty && a.map('ui')['tipHold'] != true) _Strip(
            a.tr('Kisi bhi message ko dabaye rakho: emoji, jawab, copy. Dono laga sakte ho.', 'Press and hold any message for emoji, reply and copy. You can both react.'), a.tr('Samajh gaye', 'Got it'),
            () => a.put({'ui': {...a.map('ui'), 'tipHold': true}}),
          ),
          if (!a.hasVault && a.allLove.length >= 12 && a.map('ui')['askBackup'] != true) _Strip(
            a.tr('Phone kho jaye to bhi chat bachi rahe?', 'Keep this chat even if the phone is lost?'), a.tr('Backup', 'Back up'),
            () => a.put({'ui': {...a.map('ui'), 'askBackup': true}}).then((_) => context.mounted ? context.go(const BackupPage()) : null).ignore(),
          ),
          Expanded(
            child: !a.paired
                ? const _NotPaired()
                : l.isEmpty
                ? Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: Column(children: [const Mark(size: 64), const SizedBox(height: 18), Text(a.tr('Pehla message bhejo. Yahan sab jama rahega.', 'Send the first message. Everything is kept here.'), textAlign: TextAlign.center, style: context.text.bodyLarge)])))
                : Stack(children: [Positioned.fill(child: ListView.builder(
                    controller: scroll, reverse: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), itemCount: l.length,
                    itemBuilder: (context, n) {
                      final i = l.length - 1 - n, x = l[i], day = _day(x), first = i == 0 || _day(l[i - 1]) != day;
                      bool joined(J a, J b) => a['out'] == b['out'] && ((a['at'] as int) - (b['at'] as int)).abs() < 180000;
                      return _Spot(x['id'], _built, key: ValueKey('${x['k']}${x['id']}${x['out']}'), lit: x['id'] == _lit ? _flash : 0, child: Column(children: [
                        if (first) Container(margin: const EdgeInsets.symmetric(vertical: 12), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), decoration: BoxDecoration(color: p.card.withValues(alpha: .88), borderRadius: BorderRadius.circular(14)), child: Text(day == a.today ? a.tr('Aaj', 'Today') : day == a.today - 1 ? a.tr('Kal', 'Yesterday') : '${weekdayName(weekdayOf(day), a.en)}, ${shortDate(day)}', style: context.text.bodySmall)),
                        _Arrive(fresh: x['id'] == _last && DateTime.now().millisecondsSinceEpoch - (x['got'] ?? x['at'] as int) < 4000, mine: x['out'] == true, child: _Swipe(x, child: Bubble(x, tail: i == l.length - 1 || !joined(l[i + 1], x)))),
                      ]));
                    })),
                    Positioned(right: 12, bottom: 10, child: ListenableBuilder(listenable: scroll, builder: (context, _) {
                      final up = scroll.hasClients && scroll.position.hasPixels && scroll.offset > 500;
                      return !up ? const SizedBox.shrink() : IconButton.filled(
                        tooltip: a.tr('Sabse naye message par jao', 'Go to the newest message'), style: IconButton.styleFrom(backgroundColor: p.card, foregroundColor: p.ink, elevation: 3, shadowColor: Colors.black),
                        icon: const Icon(Icons.keyboard_double_arrow_down), onPressed: () => scroll.jumpTo(0),
                      );
                    })),
                  ]),
          ),
          if (a.paired) ...[
            if (re != null) Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 0), padding: const EdgeInsets.only(left: 12), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Expanded(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => a.showMessage(re['id']), child: Text('${re['out'] == true ? a.tr('Aap', 'You') : a.partner}: ${brief(a, re)}', maxLines: 1, overflow: TextOverflow.ellipsis))),
                IconButton(tooltip: a.tr('Jawab band karo', 'Stop replying'), icon: const Icon(Icons.close, size: 20), onPressed: () => a.replyTo.value = null),
              ]),
            ),
            Container(margin: const EdgeInsets.fromLTRB(8, 6, 8, 8), padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(28), boxShadow: softShadow(context), border: Border.all(color: p.line)), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(tooltip: a.tr('GIF, khana, shayari aur baaki', 'GIF, food, shayari and more'), icon: const Icon(Icons.add_circle_outline, size: 28), onPressed: () => context.sheet(const MoreSheet())),
              Expanded(child: TextField(
                controller: c, focusNode: focus, minLines: 1, maxLines: 5, textCapitalization: TextCapitalization.sentences, inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                decoration: InputDecoration(isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13), hintMaxLines: 1, hintText: a.tr('Message likho', 'Write a message')),
              )),
              IconButton(tooltip: emoji ? a.tr('Keyboard', 'Keyboard') : a.tr('Emoji', 'Emoji'), icon: Icon(emoji ? Icons.keyboard_outlined : Icons.emoji_emotions_outlined), onPressed: () {
                if (emoji) return focus.requestFocus();
                focus.unfocus();
                setState(() => emoji = true);
              }),
              if (c.text.isEmpty) IconButton(tooltip: a.tr('Photo', 'Photo'), icon: const Icon(Icons.photo_camera_outlined), onPressed: () => PhotoSheet.start(context)),
              IconButton.filled(tooltip: a.tr('Bhejo', 'Send'), iconSize: 24, onPressed: c.text.trim().isEmpty ? null : () => _send(a), icon: const Icon(Icons.send)),
            ])),
            if (emoji) PopScope(canPop: false, onPopInvokedWithResult: (_, _) => setState(() => emoji = false), child: Material(color: p.bg, child: EmojiPicker(onPick: _add, height: (MediaQuery.sizeOf(context).height * .42).clamp(200, 340)))),
          ],
        ]))),
      );
    });
  }

  static int _day(J x) => dayOf(DateTime.fromMillisecondsSinceEpoch(x['at']));
}

/// One line that stands for a message, in quotes and in the reply bar.
String brief(AppState a, J x) => switch (x['k']) {
      'letter' => a.tr('Chitthi', 'A letter'),
      'sticker' => 'GIF: ${x['x']}',
      'pic' => x['x'] == '📷' ? a.tr('📷 Photo', '📷 Photo') : '📷 ${x['x']}',
      'gift' => '🎁 ${x['x']}',
      'fest' => '${a.festival(x['e'])?.emoji ?? '🎉'} ${x['x']}',
      'way' => wayLines(x).join('  '),
      _ => (x['x'] as String).replaceAll('\n', '  '),
    };

/// A new message comes in from its own side instead of just being there.
class _Arrive extends StatelessWidget {
  final bool fresh, mine;
  final Widget child;
  const _Arrive({required this.fresh, required this.mine, required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: fresh && !MediaQuery.disableAnimationsOf(context) ? 0 : 1, end: 1), duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack, child: child,
        builder: (_, v, child) => v == 1 ? child! : Transform.scale(scale: .7 + .3 * v, alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft, child: Opacity(opacity: v.clamp(0, 1), child: child)),
      );
}

class ChatSearch extends StatefulWidget {
  const ChatSearch({super.key});
  @override
  State<ChatSearch> createState() => _ChatSearchState();
}

class _ChatSearchState extends State<ChatSearch> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = q.length < 2 ? const <J>[] : [for (final x in a.timeline.reversed) if (x['hide'] != true && !(a.sealed(x) && x['out'] != true) && !(x['k'] == 'letter' && x['seen'] == null && x['out'] != true) && brief(a, x).toLowerCase().contains(q)) x];
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Padding(padding: const EdgeInsets.only(right: 12), child: TextField(autofocus: true, onChanged: (v) => setState(() => q = v.trim().toLowerCase()), decoration: InputDecoration(isDense: true, hintText: a.tr('Kya dhoondhna hai?', 'What are you looking for?'))))),
      body: SafeArea(child: l.isEmpty
          ? Center(child: Text(q.length < 2 ? a.tr('Kam se kam do akshar likho', 'Type at least two letters') : a.tr('Kuch nahi mila', 'Nothing found')))
          : ListView.builder(padding: const EdgeInsets.all(12), itemCount: l.length, itemBuilder: (_, i) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: l[i]['out'] == true ? Alignment.centerRight : Alignment.centerLeft, child: TextButton.icon(
                onPressed: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  a.showMessage(l[i]['id']);
                },
                icon: const Icon(Icons.my_location, size: 17), label: Text('${shortDate(l[i]['d'])} ${dateOf(l[i]['d']).year}, ${a.tr('chat me dikhao', 'show in chat')}'),
              )),
              Bubble(l[i], key: ValueKey('${l[i]['k']}${l[i]['id']}')),
            ]))),
    );
  }
}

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

/// Knows where a message is on the screen, and lights it up once it was sought.
class _Spot extends StatefulWidget {
  final String id;
  final Map<String, BuildContext> built;
  final int lit;
  final Widget child;
  const _Spot(this.id, this.built, {super.key, required this.lit, required this.child});
  @override
  State<_Spot> createState() => _SpotState();
}

class _SpotState extends State<_Spot> {
  @override
  void initState() {
    super.initState();
    widget.built[widget.id] = context;
  }

  @override
  void dispose() {
    if (widget.built[widget.id] == context) widget.built.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        if (widget.lit > 0) Positioned.fill(child: TweenAnimationBuilder<double>(
          key: ValueKey(widget.lit), tween: Tween(begin: 1, end: 0), duration: const Duration(milliseconds: 2200), curve: Curves.easeIn,
          builder: (context, v, _) => DecoratedBox(decoration: BoxDecoration(color: context.pal.haldi.withValues(alpha: .5 * v), borderRadius: BorderRadius.circular(16))),
        )),
        SizedBox(width: double.infinity, child: widget.child),
      ]);
}

/// The message that was answered. A tap goes to it.
class _Quote extends StatelessWidget {
  final J x;
  final Color ink, back;
  const _Quote(this.x, {required this.ink, required this.back});
  @override
  Widget build(BuildContext context) {
    final a = context.app, mine = x['out'] == true;
    return Semantics(button: true, hint: a.tr('Us message par jao', 'Go to that message'), child: GestureDetector(
      onTap: () {
        Navigator.of(context).popUntil((r) => r.isFirst);
        a.showMessage(x['id']);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6), clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(9)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 12, 6), decoration: BoxDecoration(border: Border(left: BorderSide(color: mine == a.wife ? context.pal.her : context.pal.him, width: 4))),
          child: Text('${mine ? a.tr('Aap', 'You') : a.partner}: ${brief(a, x)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink, fontSize: 14)),
        ),
      ),
    ));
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

class Bubble extends StatefulWidget {
  final J x;
  final bool tail; // the last of a few in a row
  const Bubble(this.x, {super.key, this.tail = true});
  @override
  State<Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<Bubble> {
  int again = 0;
  J get x => widget.x;

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, mine = x['out'] == true, k = x['k'] as String;
    final ink = mine ? p.onNeel : p.ink, dim = ink.withValues(alpha: .72), haldi = mine ? Pal.dark.haldi : p.ink;
    final quoted = k == 'picks' ? null : a.loveOf(x['re']), answers = repliesTo(x), sticker = x['s'] as String?;
    final shut = k == 'letter' && !mine && (a.sealed(x) || x['seen'] == null);
    Widget small(String s, [IconData? i]) => Padding(padding: const EdgeInsets.only(bottom: 2), child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (i != null) ...[Icon(i, size: 17, color: haldi), const SizedBox(width: 6)],
          Flexible(child: Text(s, style: TextStyle(color: haldi, fontSize: 14, fontWeight: FontWeight.w600))),
        ]));
    final trip = k == 'way' && a.tripOf(mine)?['id'] == x['id'];
    final body = k == 'poem' ? Verse(x['x'], style: TextStyle(color: ink, fontSize: 18, height: 1.4, fontFamily: 'Baloo', fontVariations: const [FontVariation('wght', 600)])) : k == 'way' ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, l) in wayLines(x, bare: trip && x['eta'] != null).indexed) ...[
              Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 5), child: Text(l, style: TextStyle(color: ink, fontSize: 17, height: 1.35))),
              if (i == 0 && trip) Padding(padding: const EdgeInsets.only(top: 4, bottom: 4), child: SizedBox(width: 230, child: TripBar(x, ink: ink))),
            ],
          ]) : Text(shut ? (a.sealed(x) ? a.tr('${shortDate(x['op'])} ko khulegi', 'Opens on ${shortDate(x['op'])}') : a.tr('Kholne ke liye dabao', 'Tap to open')) : x['hide'] == true ? a.tr('Aaj ke sawaal ka jawab diya. “Aaj” page par aap jawab doge to khulega.', 'Answered the question. It opens once you answer on the “Today” page.') : k == 'thanks' ? a.tr('Thank you, ${x['x']}', 'Thank you, ${x['x']}') : k == 'bring' && x['o'] is List ? headOf(x) : x['x'],
        style: TextStyle(color: ink, fontSize: 17, height: 1.4, fontFamily: 'Mukta'));
    final pics = [for (final i in x['i'] as List? ?? const []) ...a.content.wishes.where((w) => w.id == i)].take(3).toList();
    final at = DateTime.fromMillisecondsSinceEpoch(x['at']);
    final game = k == 'game' && x['g'] is Map ? x['g'] as Map : null, photo = k == 'pic' && x['p'] != null, big = k == 'note' && x['re'] == null ? emojiOnly(x['x']) : null;
    final bare = big != null || k == 'gift' || k == 'fest' || sticker != null;
    final foot = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(clock(at.hour * 60 + at.minute), style: TextStyle(fontSize: 12, color: bare ? p.mut : dim)),
      if (mine && !const {'thanks', 'answer'}.contains(k)) ...[
        const SizedBox(width: 4),
        // Whether it arrived, never whether it was read: that would only press.
        Icon(x['ok'] == true ? Icons.done_all : x['up'] == true ? Icons.done : Icons.schedule, size: 15, color: bare ? p.mut : dim,
            semanticLabel: x['ok'] == true ? a.tr('Unke phone par pahunch gaya', 'Reached their phone') : x['up'] == true ? a.tr('Bhej diya', 'Sent') : a.tr('Jaana baaki hai', 'Not sent yet')),
      ],
    ]);
    final said = answers == null || ownButtons.contains(k) ? null : replyText(a, x), marks = [(theirMark(x), a.partner, a.wife ? p.him : p.her), (myMark(x), a.tr('Aap', 'You'), a.wife ? p.her : p.him)];
    final list = k == 'bring' && x['o'] is List;
    final light = Color.lerp(p.neel, a.wife ? p.her : p.him, .38)!;
    final pill = Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), decoration: BoxDecoration(color: p.card.withValues(alpha: .88), borderRadius: BorderRadius.circular(10)), child: foot);
    final box = big != null
        ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Wrap(spacing: 4, children: [for (final e in big) BigEmoji(e, again: again, size: big.length == 1 ? 78 : big.length < 4 ? 52 : 38)])),
            pill,
          ])
        : k == 'gift'
        ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            Container(
              width: 210, height: 230, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: softShadow(context)),
              child: Stack(fit: StackFit.expand, children: [
                GiftScene(x['s'] ?? 'heart', still: true),
                Align(alignment: Alignment.bottomCenter, child: Padding(padding: const EdgeInsets.all(12), child: Text(a.tr('Kholne ke liye dabao', 'Tap to open'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)))),
              ]),
            ),
            const SizedBox(height: 3), pill,
          ])
        : k == 'fest'
        ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [SizedBox(width: 236, child: FestArt(a.festival(x['e']), text: x['x'], design: x['v'], still: true)), const SizedBox(height: 3), pill])
        : sticker != null
        ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [ClipRRect(borderRadius: BorderRadius.circular(18), child: StickerArt(sticker, text: x['x'], size: 170)), const SizedBox(height: 3), pill])
        : Container(
            padding: photo ? const EdgeInsets.fromLTRB(5, 5, 5, 6) : const EdgeInsets.fromLTRB(14, 9, 14, 7),
            // Lit from above, like everything else in the app.
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: mine ? [light, p.neel, p.neel] : [p.card, p.card, Color.lerp(p.card, a.wife ? p.him : p.her, .07)!]), border: Border.all(color: mine ? Colors.white.withValues(alpha: .10) : p.line), boxShadow: softShadow(context), borderRadius: BorderRadius.circular(20).copyWith(bottomRight: mine && widget.tail ? const Radius.circular(5) : null, bottomLeft: !mine && widget.tail ? const Radius.circular(5) : null)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (quoted != null) _Quote(quoted, ink: dim, back: ink.withValues(alpha: .09)),
              if (pics.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8, top: 3), child: Row(children: [for (final w in pics) Expanded(child: Padding(padding: const EdgeInsets.only(right: 5), child: ClipRRect(borderRadius: BorderRadius.circular(11), child: AspectRatio(aspectRatio: pics.length == 1 ? 1.7 : 1, child: WishPic(w)))))])),
              ...switch (k) {
                'coupon' => [small(x['u'] == null ? 'Love coupon' : a.tr('Coupon, ${shortDate(x['u'])} ko istemal hua', 'Coupon, used on ${shortDate(x['u'])}'), Icons.confirmation_number_outlined)],
                'letter' => [small(x['w'] == null ? a.tr('Chitthi', 'Letter') : say(a, openWhen)[x['w']] ?? '', shut ? Icons.mail_lock_outlined : Icons.drafts_outlined)],
                'answer' => [small(x['t'] ?? '', Icons.help_outline)],
                'way' => [small(a.tr('Aana-jaana', 'On the move'), Icons.directions_walk)],
                'thanks' => [small(a.tr('Shukriya', 'Gratitude'), Icons.favorite)],
                'game' => [small(a.tr('Ye ya wo?', 'This or that?'), Icons.sports_esports_outlined)],
                'round' => [small(a.tr('Ye ya wo?', 'This or that?'), Icons.sports_esports_outlined)],
                'picks' => [small(a.loveOf(x['re'])?['x'] ?? a.tr('Ye ya wo?', 'This or that?'), Icons.how_to_vote_outlined)],
                'choose' => [small(a.tr('Kya khayein?', 'What to eat?'), Icons.restaurant)],
                'mile' => [small(x['dt'] is int ? '${shortDate(x['dt'])} ${dateOf(x['dt']).year}' : a.tr('Hamari kahani', 'Our story'), Icons.timeline)],
                _ => const <Widget>[],
              },
              if (photo) ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(width: 236, child: AspectRatio(aspectRatio: (x['p']['w'] / x['p']['h'] as double).clamp(.62, 1.7), child: PicBox(x, sharp: 700)))),
              if (!photo || x['x'] != '📷') Padding(padding: photo ? const EdgeInsets.fromLTRB(9, 7, 9, 0) : EdgeInsets.zero, child: body),
              if (game != null) _Picks(x, ink),
              if (list) BringList(x, ink: ink),
              if (k == 'choose') _Choose(x, ink),
              if (k == 'round') RoundCard(x, ink),
              if (x['by'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(x['by'], style: TextStyle(color: dim, fontSize: 14))),
              Align(alignment: Alignment.centerRight, widthFactor: 1, child: Padding(padding: photo ? const EdgeInsets.only(top: 4, left: 9, right: 9) : EdgeInsets.zero, child: foot)),
            ]),
          );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(padding: EdgeInsets.only(bottom: widget.tail ? 9 : 3), child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * .8).clamp(0, 440)),
        child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          Semantics(button: true, child: GestureDetector(
            onTap: a.sealed(x) && !mine ? null : () {
              if (big != null) {
                setState(() => again++);
                return burst(context, big[again % big.length]);
              }
              switch (k) {
                case 'thanks' || 'answer' || 'game' || 'choose': break;
                case 'round': if ((x['q'] as List).length > 1) context.go(RoundPage(x['id'])).ignore();
                case 'picks': break;
                case 'pic' when photo: if (a.hasPic(x)) context.go(PhotoPage(x['id'])).ignore();
                case 'gift': context.go(GiftPage(x)).ignore();
                case 'fest': context.go(FestCardPage(x)).ignore();
                case 'mile': context.go(const StoryPage()).ignore();
                default: openLove(context, x);
              }
            },
            onLongPress: a.sealed(x) && !mine ? null : () => context.sheet(ActSheet(x)),
            child: bare && quoted != null ? Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [_Quote(quoted, ink: p.ink, back: p.card.withValues(alpha: .9)), box]) : box,
          )),
          if (!mine && answers != null && x['r'] == null && x['d'] >= a.today - 1)
            Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [
              if (asksToBring(x)) ActionChip(avatar: const Icon(Icons.shopping_bag_outlined, size: 18), label: Text(a.tr('Haan, ye le aana…', 'Yes, please bring…')), onPressed: () => context.go(const WishPage('bring'))),
              for (final e in offers(a, x)!.entries) ActionChip(label: Text(e.value), onPressed: () => _react(context, e.key))]))
          else if (said != null)
            Padding(padding: const EdgeInsets.only(top: 3), child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)), child: Text('${mine ? a.partner : a.tr('Aap', 'You')}: $said', style: const TextStyle(fontSize: 15)))),
          if (marks.any((m) => m.$1 != null)) Padding(padding: const EdgeInsets.only(top: 3), child: Wrap(spacing: 5, children: [
            for (final (e, who, c) in marks) if (e != null) Semantics(label: '$who: $e', excludeSemantics: true, button: true, child: GestureDetector(onTap: () => context.sheet(ActSheet(x)), child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12), border: Border.all(color: c, width: 1.5)), child: Text(e, style: const TextStyle(fontSize: 15))))),
          ])),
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

/// Two answers. Mine shows only once both have picked, so nobody is swayed.
class _Picks extends StatelessWidget {
  final J x;
  final Color ink;
  const _Picks(this.x, this.ink);
  @override
  Widget build(BuildContext context) {
    final a = context.app, g = x['g'] as Map, mine = x['out'] == true, sender = g['m'], other = int.tryParse('${x['r']}');
    final me = mine ? sender : other, them = mine ? other : sender, open = other != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      for (final (i, t) in [g['a'], g['b']].indexed)
        PickButton('$t', ink: ink, who: [if (me == i && (mine || open)) a.tr('aap', 'you'), if (open && them == i) a.partner], onTap: mine || open ? null : () {
          if (i == sender) burst(context, '🎉');
          a.reactLove(x['id'], '$i').then((_) => a.auto ? a.syncNow() : context.mounted ? deliver(context) : null).ignore();
        }),
      if (open) Text(me == them ? a.tr('Dono ka ek hi jawab!', 'You both picked the same!') : a.tr('Alag alag, isi me maza hai.', 'Different picks. That is the fun of it.'), style: TextStyle(color: ink, fontWeight: FontWeight.w600))
      else if (mine) Text(a.tr('Unka jawab aane par dono khulenge', 'Both open once they answer'), style: TextStyle(color: ink.withValues(alpha: .75), fontSize: 14)),
    ]);
  }
}

/// A few dishes, and the partner says which.
class _Choose extends StatelessWidget {
  final J x;
  final Color ink;
  const _Choose(this.x, this.ink);
  @override
  Widget build(BuildContext context) {
    final a = context.app, mine = x['out'] == true, got = int.tryParse('${x['r']}');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      for (final (i, t) in (x['o'] as List).indexed)
        PickButton('$t', ink: ink, who: [if (got == i) mine ? a.partner : a.tr('aap', 'you')], onTap: mine || got == i ? null : () {
          burst(context, '😋');
          a.reactLove(x['id'], '$i').then((_) => a.auto ? a.syncNow() : context.mounted ? deliver(context) : null).ignore();
        }),
      Text(got == null ? mine ? a.tr('${a.partner} ke chunne ka intezaar', 'Waiting for ${a.partner} to pick') : a.tr('Ek chuno', 'Pick one') : mine ? a.tr('${a.partner} ne chun liya', '${a.partner} has picked') : a.tr('Aapki pasand chali gayi', 'Your pick is sent'), style: TextStyle(color: ink.withValues(alpha: .75), fontSize: 14)),
    ]);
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
      if (!plain) ...[
        QuickRow(chosen: myMark(x), onPick: (e) {
          final nav = Navigator.of(context), root = nav.context;
          nav.pop();
          if (e != null) burst(root, e);
          setMark(a, x, e).ignore();
        }),
        if (theirMark(x) != null) Text('${a.partner}: ${theirMark(x)}', style: context.text.titleMedium),
      ],
      if (!plain) act(Icons.reply, a.tr('Jawab do', 'Reply'), () async => a.replyTo.value = x['id']),
      if (x['hide'] != true && x['x'] != '📷') act(Icons.copy, a.tr('Copy karo', 'Copy'), () => Clipboard.setData(ClipboardData(text: x['x']))),
      if (x['hide'] != true && x['k'] != 'pic') act(Icons.share_outlined, a.tr('Kahin aur bhejo', 'Share elsewhere'), () => SharePlus.instance.share(ShareParams(text: x['x']))),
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
      (Icons.celebration_outlined, a.tr('Tyohaar ki wish', 'Festival wish'), const FestPage()),
      (Icons.redeem, a.tr('Surprise', 'Surprise'), const GiftMaker()), (Icons.sports_esports_outlined, a.tr('Ye ya wo?', 'This or that?'), const GamePage()),
      (Icons.gif_box_outlined, 'GIF', const StickerPage()), (Icons.restaurant, a.tr('Kya khayein?', 'What to eat?'), const WishPage('cook')),
      (Icons.shopping_bag_outlined, a.tr('Ye le aana', 'Please bring'), const WishPage('bring')), (Icons.directions_walk, a.tr('Ghar aa rahe hain', 'Coming home'), const WayPage()),
      (Icons.auto_stories_outlined, a.tr('Shayari', 'Shayari'), const ShayariPage()), (Icons.format_quote, a.tr('Bane banaye message', 'Ready lines'), const LovePage()),
      (Icons.confirmation_number_outlined, a.tr('Love coupon', 'Love coupon'), const CouponPage()), (Icons.mail_lock_outlined, a.tr('Chitthi', 'Letter'), const LettersPage()),
      (Icons.timeline, a.tr('Hamari kahani', 'Our story'), const StoryPage()),
    ];
    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 300 ? 2 : 3, w = (c.maxWidth - (n - 1) * 8) / n;
      Widget tile(IconData i, String t, VoidCallback f) => SizedBox(width: w, child: Material(color: context.pal.card, borderRadius: BorderRadius.circular(16), child: InkWell(borderRadius: BorderRadius.circular(16), onTap: f, child: Padding(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6), child: Column(children: [Icon(i, size: 28), const SizedBox(height: 6), Text(t, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall!.copyWith(color: context.pal.ink))])))));
      return Wrap(spacing: 8, runSpacing: 8, children: [
        tile(Icons.photo_camera_outlined, a.tr('Photo', 'Photo'), () {
          final root = Navigator.of(context)..pop();
          PhotoSheet.start(root.context).ignore();
        }),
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

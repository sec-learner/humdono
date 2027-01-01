import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/content.dart';
import '../core/dates.dart';
import 'emoji.dart';
import 'home.dart' show sendUpdate, ThankSheet;
import 'kit.dart';
import 'labels.dart';
import 'trip.dart';
import 'wish_page.dart';

/// Delivers what was just added: by auto-sync, by a locked link, or not yet.
Future<void> deliver(BuildContext context) async {
  final a = context.appNow, m = ScaffoldMessenger.of(context);
  void say(String s) => m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  if (a.auto) {
    await a.syncNow();
    say(a.syncError == null ? a.tr('${a.partner} ko bhej diya.', 'Sent to ${a.partner}.') : a.tr('Internet milte hi chala jayega.', 'It will go as soon as you are online.'));
  } else {
    await sendUpdate(a);
  }
}

/// Sends at once and goes to the chat, where it can be seen going out.
Future<void> sendNow(BuildContext context, String kind, String x, J extra) async {
  final a = context.appNow, nav = Navigator.of(context), root = nav.context;
  await a.sendLove(kind, x, extra: extra);
  nav.popUntil((r) => r.isFirst);
  a.showChat();
  a.auto ? a.syncNow().ignore() : root.mounted ? await deliver(root) : null;
}

/// Our own lines carry no name, so that they can be sent as one's own.
String? _poet(AppState a, Shayari s) => s.died == 0 ? null : '${s.poet.get(a.hindi)}, ${s.source.get(a.hindi)}';

/// The quick way in, on "Aaj" and "Hum dono".
class LoveCard extends StatelessWidget {
  const LoveCard({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Pyar jatao', 'Show some love'), style: context.text.titleMedium),
      Text(a.sentLoveToday ? a.tr('Aaj aapne kuch bheja hai. Achha laga hoga.', 'You sent something today. That felt good for both of you.') : a.tr('Ek line bhi bahut hoti hai.', 'Even one line means a lot.'), style: context.text.bodySmall),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ActionChip(avatar: Icon(Icons.favorite, color: context.pal.her), label: Text(a.tr('Yaad aa rahe ho', 'Missing you')), onPressed: () async {
          // What the partner reads is content, so Hindi.
          final x = a.hindi ? 'तुम्हारी याद आ रही है' : 'Tumhari yaad aa rahi hai';
          if (!a.paired) {
            await SharePlus.instance.share(ShareParams(text: '$x ❤️'));
            return;
          }
          await a.sendLove('touch', x);
          if (context.mounted) await deliver(context);
        }),
        ActionChip(avatar: const Icon(Icons.edit_outlined), label: Text(a.tr('Message', 'Message')), onPressed: () => context.go(const LovePage())),
        ActionChip(avatar: const Icon(Icons.gif_box_outlined), label: Text(a.tr('GIF', 'GIF')), onPressed: () => context.go(const StickerPage())),
        ActionChip(avatar: const Icon(Icons.auto_stories_outlined), label: Text(a.tr('Shayari', 'Shayari')), onPressed: () => context.go(const ShayariPage())),
      ]),
    ]));
  }
}

/// A closed envelope. What is inside shows only after the tap.
class LoveArrived extends StatelessWidget {
  const LoveArrived({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, n = a.newLove;
    if (n.isEmpty) return const SizedBox.shrink();
    return Panel(color: context.pal.soft, child: Row(children: [
      Icon(Icons.mail, size: 34, color: a.wife ? context.pal.him : context.pal.her),
      const SizedBox(width: 14),
      Expanded(child: Text(n.length == 1 ? a.tr('${a.partner} ne kuch bheja hai', '${a.partner} sent you something') : a.tr('${a.partner} ne ${n.length} cheezein bheji hain', '${a.partner} sent you ${n.length} things'), style: context.text.titleMedium)),
      const SizedBox(width: 8),
      FilledButton(onPressed: a.showChat, child: Text(a.tr('Kholo', 'Open'))),
    ]));
  }
}

Future<void> openLove(BuildContext context, J x) async {
  final a = context.appNow;
  if (x['out'] == false && x['seen'] == null) await a.editLove(x['id'], {'seen': a.today});
  if (context.mounted) await context.sheet(LoveSheet(x['id']));
}

class LoveSheet extends StatelessWidget {
  final String id;
  const LoveSheet(this.id, {super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, x = a.loveOf(id);
    if (x == null) return const SizedBox.shrink();
    final mine = x['out'] == true, coupon = x['k'] == 'coupon', answers = repliesTo(x);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1), duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic,
        builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child)),
        child: LoveArt(sticker: x['s'], wishes: List<String>.from(x['i'] ?? const []), text: x['k'] == 'way' ? wayLines(x).join('\n') : x['x'], verse: x['k'] == 'poem', by: x['by'], from: mine ? a.name : a.partner, label: coupon ? a.tr('Love coupon', 'Love coupon') : x['w'] != null ? say(a, openWhen)[x['w']] : null),
      ),
      const SizedBox(height: 14),
      if (!mine && answers != null) ...[
        Chips<String>(options: offers(a, x)!, selected: {?x['r']}, onTap: (k) async {
          await a.reactLove(id, k);
          if (context.mounted) await deliver(context);
        }),
        const SizedBox(height: 12),
      ],
      QuickRow(chosen: myMark(x), onPick: (e) async {
        if (e != null) burst(context, e);
        await setMark(a, x, e);
      }),
      const SizedBox(height: 12),
      if (theirMark(x) != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${a.partner}: ${theirMark(x)}', style: context.text.titleMedium)),
      if (mine && answers != null && x['r'] != null)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${a.partner}: ${replyText(a, x) ?? ''}', style: context.text.titleMedium)),
      if (mine && const {'yes', 'got'}.contains(x['r'])) Padding(padding: const EdgeInsets.only(bottom: 12), child: Doing(a.tr('Thank you bolo', 'Say thank you'), () => context.open(const ThankSheet()))),
      if (coupon && x['u'] != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.tr('${shortDate(x['u'])} ko istemal hua', 'Used on ${shortDate(x['u'])}'))),
      if (coupon && !mine && x['u'] == null)
        Doing(a.tr('Coupon istemal karo', 'Use this coupon'), () async {
          await a.useCoupon(id);
          if (context.mounted) await deliver(context);
        })
      else if (!mine && x['k'] == 'way' && x['st'] != 'ask' && a.tripOf(false)?['id'] == id)
        Doing(a.tr('Kuch mangwana hai?', 'Need anything?'), () async {
          Navigator.pop(context);
          context.go(const WishPage('bring')).ignore();
        })
      else if (!mine && answers == null)
        Doing(a.tr('Jawab do', 'Reply'), () async {
          Navigator.of(context).popUntil((r) => r.isFirst);
          a.showChat(reply: id);
        }),
      Center(child: TextButton(onPressed: () async {
        if (!await context.sure(a.tr('Ise hata dein?', 'Remove this?'), a.tr('Sirf aapke phone se hatega.', 'It is removed only from your phone.'), a.tr('Hatao', 'Remove'))) return;
        if (context.mounted) Navigator.pop(context);
        await a.dropLove(id);
      }, child: Text(a.tr('Hatao', 'Remove')))),
    ]);
  }
}

/// The message as a small card, on screen and as a shared picture.
class LoveArt extends StatelessWidget {
  final String text;
  final String? by, from, label, sticker;
  final bool verse;
  final List<String> wishes;
  const LoveArt({super.key, this.verse = false, required this.text, this.sticker, this.wishes = const [], this.by, this.from, this.label});
  @override
  Widget build(BuildContext context) {
    final p = context.pal, long = text.length > 140, a = context.app;
    if (sticker != null) {
      return Center(child: ClipRRect(borderRadius: BorderRadius.circular(18), child: StickerArt(sticker!, text: text, size: 240)));
    }
    // An id the partner's newer app knows and this one does not is skipped.
    final pics = [for (final i in wishes) ...a.content.wishes.where((w) => w.id == i)].take(3).toList();
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: p.neel, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (pics.isEmpty) const Mark(size: 30) else Row(children: [for (final w in pics) Expanded(child: Padding(padding: const EdgeInsets.only(right: 6), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: pics.length == 1 ? 1.7 : 1, child: WishPic(w)))))]),
        const SizedBox(height: 16),
        if (label != null) Text(label!, style: TextStyle(color: p.haldi, fontFamily: 'Mukta', fontWeight: FontWeight.w600)),
        if (TextStyle(color: p.onNeel, fontFamily: 'Baloo', fontVariations: const [FontVariation('wght', 600)], fontSize: long ? 18 : 23, height: 1.45) case final st)
          verse ? Verse(text, style: st) : Text(text, style: st),
        if (by != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(by!, style: TextStyle(color: p.onNeel.withValues(alpha: .8), fontFamily: 'Mukta'))),
        if ((from ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(from!, style: TextStyle(color: p.haldi, fontFamily: 'Mukta', fontWeight: FontWeight.w600, fontSize: 17))),
        if (pics.any((w) => PhotoCredit.of(w.photo) != null)) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Photo: ${{for (final w in pics) ?PhotoCredit.of(w.photo)?.short}.join('; ')}', style: TextStyle(color: p.onNeel.withValues(alpha: .6), fontSize: 9))),
      ]),
    );
  }
}

/// Last look before sending. Editing is invited: own words count most.
class SendSheet extends StatefulWidget {
  final String text, kind;
  final String? by, hint;
  final J extra;
  const SendSheet({super.key, this.text = '', this.kind = 'note', this.by, this.hint, this.extra = const {}});
  @override
  State<SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<SendSheet> {
  // Own words are kept; a line from the list is there to be picked again.
  late final c = widget.text.isEmpty ? Draft(context.appNow, 'send-${widget.kind}') : TextEditingController(text: widget.text);
  final art = GlobalKey();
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

  Future<Uint8List> _picture() async {
    final b = art.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final i = await b.toImage(pixelRatio: 3);
    return (await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, sticker = widget.extra['s'] as String?, poem = widget.kind == 'poem' && widget.text.isNotEmpty || sticker != null, x = c.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      RepaintBoundary(key: art, child: LoveArt(sticker: sticker, wishes: List<String>.from(widget.extra['i'] ?? const []), text: x.isEmpty ? '…' : x, verse: widget.kind == 'poem', by: widget.by, from: a.name, label: widget.kind == 'coupon' ? a.tr('Love coupon', 'Love coupon') : null)),
      const SizedBox(height: 14),
      if (!poem) TextField(controller: c, autofocus: widget.text.isEmpty, maxLength: widget.kind == 'poem' ? 400 : 200, minLines: widget.kind == 'poem' ? 2 : 1, maxLines: 6, keyboardType: TextInputType.multiline, decoration: InputDecoration(labelText: a.tr('Apne shabdon me badal lo', 'Make it your own'), hintText: widget.hint)),
      if (x.isNotEmpty) ...[
        if (a.paired)
          Doing(a.tr('${a.partner} ko app me bhejo', 'Send to ${a.partner} in the app'), () async {
            final page = Navigator.of(context), root = page.context, re = a.replyTo.value;
            a.replyTo.value = null;
            await a.sendLove(widget.kind, x, by: widget.by, extra: {...widget.extra, 're': ?re});
            c.clear();
            // Back to the chat, where it can be seen going out.
            page.popUntil((r) => r.isFirst);
            a.showChat();
            if (a.auto) {
              a.syncNow().ignore();
            } else if (root.mounted) {
              await deliver(root);
            }
          }),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final (data, ext) = sticker == null ? (await _picture(), 'png') : ((await rootBundle.load(StickerArt.file(sticker, a.hindi))).buffer.asUint8List(), 'gif');
            await SharePlus.instance.share(ShareParams(files: [XFile.fromData(data, mimeType: 'image/$ext', name: 'humdono.$ext')], fileNameOverrides: ['humdono.$ext']));
          },
          icon: const Icon(Icons.image_outlined), label: Text(sticker == null ? a.tr('Card ki photo bhejo', 'Send as a picture card') : a.tr('GIF bhejo (WhatsApp)', 'Send the GIF (WhatsApp)')),
        ),
        TextButton.icon(
          onPressed: () => SharePlus.instance.share(ShareParams(text: widget.by == null ? x : '$x\n\n${widget.by}')),
          icon: const Icon(Icons.share_outlined), label: Text(a.tr('Likha hua bhejo (WhatsApp, SMS)', 'Send as text (WhatsApp, SMS)')),
        ),
      ],
    ]);
  }
}

class LovePage extends StatefulWidget {
  const LovePage({super.key});
  @override
  State<LovePage> createState() => _LovePageState();
}

class _LovePageState extends State<LovePage> {
  String mood = 'all';
  @override
  Widget build(BuildContext context) {
    // With all of them open, the ones for this hour come first.
    final a = context.app, hour = a.clockNow().hour, now = hour < 11 ? 'subah' : hour >= 21 ? 'raat' : 'pyar', order = [now, ...moods.keys.where((m) => m != now)];
    final lines = [for (final m in mood == 'all' ? order : [mood]) ...a.content.love.where((l) => l.mood == m)];
    final letters = a.list('love').where((x) => x['out'] == false && x['k'] == 'letter').length;
    return SubPage(a.tr('Pyar jatao', 'Show some love'), [
      Doing(a.tr('Apne shabd likho', 'Write your own words'), () => context.open(SendSheet(hint: a.tr('Mujhe tumhari ye baat pasand hai…', 'One thing I love about you is…')))),
      const SizedBox(height: 14),
      Rows([
        ListTile(leading: const Icon(Icons.gif_box_outlined), title: Text(a.tr('GIF stickers', 'GIF stickers')), subtitle: Text(a.tr('Bina likhe bhi baat ho jaati hai', 'Say it without typing')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const StickerPage())),
        ListTile(leading: const Icon(Icons.auto_stories_outlined), title: Text(a.tr('Shayari', 'Shayari')), subtitle: Text(a.tr('Ghalib, Mir, Dagh, Kabir, Rahim', 'Ghalib, Mir, Dagh, Kabir, Rahim')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const ShayariPage())),
        ListTile(leading: const Icon(Icons.confirmation_number_outlined), title: Text(a.tr('Love coupon', 'Love coupon')), subtitle: Text(a.tr('Bolo nahi, karke dikhao', 'Don\'t just say it, do it')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const CouponPage())),
        ListTile(leading: const Icon(Icons.mail_lock_outlined), title: Text(a.tr('Chitthi jo baad me khule', 'Letters to open later')), subtitle: letters == 0 ? null : Text(a.tr('$letters aapke liye rakhi hain', '$letters waiting for you')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const LettersPage())),
      ]),
      Heading(a.tr('Kya kehna hai?', 'What do you want to say?')),
      Chips<String>(options: {'all': a.tr('Sab', 'All'), ...say(a, moods)}, selected: {mood}, onTap: (k) => setState(() => mood = k)),
      const SizedBox(height: 14),
      if (lines.isNotEmpty) Rows([for (final l in lines) ListTile(title: Text(l.text.get(a.hindi)), trailing: const Icon(Icons.send_outlined, size: 20), onTap: () => context.sheet(SendSheet(text: l.text.get(a.hindi))))]),
    ]);
  }
}

class ShayariPage extends StatefulWidget {
  const ShayariPage({super.key});
  @override
  State<ShayariPage> createState() => _ShayariPageState();
}

class _ShayariPageState extends State<ShayariPage> {
  String? mood;
  bool saved = false;
  final find = TextEditingController();
  @override
  void initState() {
    super.initState();
    find.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, have = {for (final s in a.content.shayari) s.mood}, fav = List<String>.from(a.map('favs')['v'] ?? const []), q = find.text.trim().toLowerCase();
    bool has(Tx t) => t.hg.toLowerCase().contains(q) || t.hi.contains(q);
    final all = a.content.shayari.where((s) => (mood == null || s.mood == mood) && (!saved || fav.contains(s.id)) && (q.isEmpty || has(s.text) || has(s.poet) || has(s.meaning))).toList();
    // Another order each day, so that something new is on top.
    if (mood == null && q.isEmpty && !saved) all.shuffle(Random(a.today));
    if (all.isNotEmpty) {
      final k = a.today % all.length; // a different one on top each day
      all.addAll(all.sublist(0, k));
      all.removeRange(0, k);
    }
    return SubPage(a.tr('Shayari', 'Shayari'), [
      TextField(controller: find, decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search), hintText: a.tr('Shabd ya shayar: chaand, Ghalib…', 'A word or a poet: chaand, Ghalib…'))),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        FilterChip(avatar: const Icon(Icons.favorite, size: 18), label: Text(a.tr('Pasand ki hui', 'Saved')), selected: saved, onSelected: (v) => setState(() => saved = v)),
        TextButton.icon(onPressed: () => context.open(SendSheet(kind: 'poem', hint: a.tr('Apni shayari yahan likho…', 'Write your own verse here…'))), icon: const Icon(Icons.edit_outlined, size: 18), label: Text(a.tr('Apni likho', 'Write yours'))),
      ]),
      const SizedBox(height: 10),
      Chips<String>(options: {'all': a.tr('Sab', 'All'), for (final e in say(a, moods).entries) if (have.contains(e.key)) e.key: e.value}, selected: {mood ?? 'all'}, onTap: (k) => setState(() => mood = k == 'all' ? null : k)),
      const SizedBox(height: 14),
      for (final s in all)
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Verse(s.text.get(a.hindi), style: context.text.titleMedium!.copyWith(height: 1.5)),
          if (s.meaning.get(a.hindi).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.meaning.get(a.hindi))),
          Row(children: [
            Expanded(child: Text(_poet(a, s) ?? a.tr('Humdono ki apni', 'Written for Humdono'), style: context.text.bodySmall)),
            IconButton(tooltip: fav.contains(s.id) ? a.tr('Pasand se hatao', 'Remove from saved') : a.tr('Pasand me rakho', 'Save'), icon: Icon(fav.contains(s.id) ? Icons.favorite : Icons.favorite_border, color: context.pal.her), onPressed: () => a.put({'favs': {'v': fav.contains(s.id) ? (fav..remove(s.id)) : [s.id, ...fav]}})),
            TextButton.icon(onPressed: () => context.sheet(SendSheet(text: s.text.get(a.hindi), kind: 'poem', by: _poet(a, s))), icon: const Icon(Icons.send_outlined, size: 20), label: Text(a.tr('Bhejo', 'Send'))),
          ]),
        ])),
      Text(all.isEmpty ? a.tr('Kuch nahi mila.', 'Nothing found.') : a.tr('Jin par shayar ka naam hai, wo purane shayaron ki hain aur un par ab copyright nahi hai. Baaki Humdono ke liye likhi gayi hain.', 'Verses with a poet\'s name are by poets of the past and no longer under copyright. The rest were written for Humdono.'), style: context.text.bodySmall),
    ]);
  }
}

class CouponPage extends StatelessWidget {
  const CouponPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, mine = a.list('love').where((x) => x['k'] == 'coupon' && x['out'] == false && x['u'] == null).toList();
    return SubPage(a.tr('Love coupon', 'Love coupon'), [
      if (mine.isNotEmpty) ...[
        Heading(a.tr('Aapke paas', 'Yours to use')),
        Rows([for (final x in mine) ListTile(leading: Icon(Icons.confirmation_number, color: context.pal.haldi), title: Text(x['x']), trailing: const Icon(Icons.chevron_right), onTap: () => openLove(context, x))]),
      ],
      Heading(a.tr('${a.partner} ko do', 'Give ${a.partner} one'), sub: a.tr('Wahi do jo sach me kar sako', 'Only give what you will really do')),
      Rows([
        for (final l in a.content.love.where((l) => l.mood == 'coupon')) ListTile(title: Text(l.text.get(a.hindi)), trailing: const Icon(Icons.send_outlined, size: 20), onTap: () => context.sheet(SendSheet(text: l.text.get(a.hindi), kind: 'coupon'))),
        ListTile(leading: const Icon(Icons.add), title: Text(a.tr('Apna coupon likho', 'Write your own coupon')), onTap: () => context.sheet(const SendSheet(kind: 'coupon'))),
      ]),
    ]);
  }
}

class LettersPage extends StatefulWidget {
  const LettersPage({super.key});
  @override
  State<LettersPage> createState() => _LettersPageState();
}

class _LettersPageState extends State<LettersPage> {
  late final c = Draft(context.appNow, 'letter');
  String? mood = 'sad';
  int? day;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, all = a.list('love').where((x) => x['k'] == 'letter').toList(), got = all.where((x) => x['out'] == false).toList(), sent = all.where((x) => x['out'] == true).toList();
    String label(J x) => x['op'] != null ? a.tr('${shortDate(x['op'])} ko khulegi', 'Opens on ${shortDate(x['op'])}') : say(a, openWhen)[x['w']] ?? '';
    return SubPage(a.tr('Chitthiyan', 'Letters'), [
      if (got.isNotEmpty) ...[
        Heading(a.tr('Aapke liye', 'For you')),
        Rows([
          for (final x in got)
            ListTile(leading: Icon(a.sealed(x) ? Icons.lock_outline : x['seen'] == null ? Icons.mail : Icons.drafts_outlined), title: Text(a.sealed(x) || x['w'] != null ? label(x) : a.tr('Ab khul sakti hai', 'Ready to open')), enabled: !a.sealed(x), onTap: () => openLove(context, x)),
        ]),
      ],
      Heading(a.tr('Nayi chitthi', 'New letter')),
      Chips<String>(options: {...say(a, openWhen), 'day': day == null ? a.tr('Kisi khaas din', 'On a special day') : shortDate(day!)}, selected: {mood ?? 'day'}, onTap: (k) async {
        if (k != 'day') {
          return setState(() {
            mood = k;
            day = null;
          });
        }
        final t = dateOf(a.today), d = DateTime(t.year, t.month, t.day + 1);
        final x = await showDatePicker(context: context, initialDate: d, firstDate: d, lastDate: DateTime(t.year + 1, t.month, t.day));
        if (x != null && mounted) {
          setState(() {
            mood = null;
            day = dayOf(x);
          });
        }
      }),
      const SizedBox(height: 14),
      TextField(controller: c, maxLength: 600, minLines: 4, maxLines: 10, decoration: InputDecoration(hintText: a.tr('Jo us waqt unhe sunna achha lagega…', 'Something they would love to hear at that moment…'))),
      if (a.paired)
        Doing(a.tr('Band karke bhejo', 'Seal and send'), () async {
          if (c.text.trim().isEmpty) return;
          await a.sendLove('letter', c.text.trim(), when: mood, open: day);
          c.clear();
          if (context.mounted) await deliver(context);
        })
      else
        Text(a.tr('Chitthi bhejne ke liye pehle partner se judo.', 'Connect with your partner first to send a letter.')),
      if (sent.isNotEmpty) ...[
        Heading(a.tr('Aapne likhi', 'Written by you')),
        Rows([for (final x in sent) ListTile(title: Text(label(x)), subtitle: Text(x['x'], maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () => openLove(context, x))]),
      ],
    ]);
  }
}

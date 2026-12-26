import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';

/// Who took each photo. The licences ask for this wherever the photo goes.
class PhotoCredit {
  static final Map<String, PhotoCredit> all = {};
  static PhotoCredit? of(String photo) => all[photo];
  final String title, by, licence, url;
  PhotoCredit(Map j) : title = j['title'], by = j['by'], licence = j['licence'], url = j['url'];
  String get short => '$by, $licence';
  String get licenceUrl {
    final m = RegExp(r'^CC (BY(?:-SA)?) ([\d.]+)').firstMatch(licence);
    return m == null ? 'https://creativecommons.org/publicdomain/zero/1.0/' : 'https://creativecommons.org/licenses/${m[1]!.toLowerCase()}/${m[2]}/';
  }
  static Future<void> load() async {
    final List<dynamic> l = jsonDecode(await rootBundle.loadString('assets/dish/credits.json'));
    for (final j in l) {
      all[j['id']] = PhotoCredit(j);
    }
  }
}

class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('Photo kiski hain', 'Photo credits'), [
      Text(a.tr('Photo Wikimedia Commons se hain, chhoti aur crop ki hui.', 'Photos are from Wikimedia Commons, resized and cropped.')),
      const SizedBox(height: 14),
      Rows([for (final c in PhotoCredit.all.values) ListTile(title: Text(c.title), subtitle: SelectableText('${c.short}\n${c.licenceUrl}\n${c.url}'))]),
    ]);
  }
}

/// The dish's photo, or its emoji when there is none.
class WishPic extends StatelessWidget {
  final Wish w;
  const WishPic(this.w, {super.key});
  @override
  Widget build(BuildContext context) {
    final emoji = Container(color: context.pal.soft, alignment: Alignment.center, child: FittedBox(child: Padding(padding: const EdgeInsets.all(14), child: Text(w.emoji, style: const TextStyle(fontSize: 44)))));
    if (w.photo == 'none') return emoji;
    return Image.asset('assets/dish/${w.photo}.webp', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => emoji);
  }
}

const stickers = ['way', 'come', 'home', 'miss', 'hug', 'kiss', 'love', 'wow', 'thanks', 'sorry', 'chai', 'food', 'hungry', 'sweet', 'tired', 'strong', 'phone', 'party', 'morning', 'night'];
/// The words drawn in each GIF, for screen readers, the widget and old apps.
const _words = {
  'hug': ('Pyar wali jhappi', 'प्यार वाली झप्पी'), 'kiss': ('Ummaah!', 'उम्माह!'), 'love': ('Bas tum', 'बस तुम'), 'miss': ('Yaad aa rahi hai', 'याद आ रही है'), 'come': ('Jaldi aao na', 'जल्दी आओ ना'),
  'way': ('Bas pahunchte hain', 'बस पहुँचते हैं'), 'home': ('Ghar intezaar kar raha hai', 'घर इंतज़ार कर रहा है'), 'chai': ('Chai taiyaar hai', 'चाय तैयार है'), 'food': ('Khana taiyaar hai', 'खाना तैयार है'), 'hungry': ('Bhookh lagi hai!', 'भूख लगी है!'),
  'tired': ('Aaj thakaan hai', 'आज थकान है'), 'sorry': ('Maan jao na', 'मान जाओ ना'), 'thanks': ('Shukriya', 'शुक्रिया'), 'morning': ('Subah ho gayi', 'सुबह हो गई'), 'night': ('So jao ab', 'सो जाओ अब'), 'wow': ('Nazar na lage', 'नज़र न लगे'),
  'party': ('Aaj jashn hai', 'आज जश्न है'), 'strong': ('Main saath hoon', 'मैं साथ हूँ'), 'phone': ('Phone rakho, paas baitho', 'फ़ोन रखो, पास बैठो'), 'sweet': ('Meetha ho jaye?', 'मीठा हो जाए?'),
};
String stickerText(AppState a, String id) => a.hindi ? _words[id]!.$2 : _words[id]!.$1;

class StickerArt extends StatelessWidget {
  final String id, text;
  final double? size;
  const StickerArt(this.id, {super.key, required this.text, this.size});
  static String file(String id, bool hindi) => 'assets/gif/$id-${hindi ? 'hi' : 'hg'}.gif';
  @override
  Widget build(BuildContext context) => Image.asset(
        file(id, context.app.hindi), width: size, height: size, fit: BoxFit.cover, semanticLabel: text, gaplessPlayback: true,
        errorBuilder: (_, _, _) => Container(width: size, height: size, color: context.pal.neel, alignment: Alignment.center, padding: const EdgeInsets.all(12), child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.pal.onNeel))),
      );
}

class StickerPage extends StatelessWidget {
  const StickerPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('GIF stickers', 'GIF stickers'), [
      _Grid([
        for (final s in stickers)
          Semantics(button: true, child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => context.sheet(SendSheet(text: stickerText(a, s), kind: 'sticker', extra: {'s': s})), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: StickerArt(s, text: stickerText(a, s))))),
      ]),
    ]);
  }
}

class _Grid extends StatelessWidget {
  final List<Widget> children;
  const _Grid(this.children);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = (c.maxWidth / (110 * MediaQuery.textScalerOf(context).scale(1))).floor().clamp(2, 5), w = (c.maxWidth - (n - 1) * 10) / n;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final x in children) SizedBox(width: w, child: x)]);
      });
}

/// "Please make this" and "please bring this".
class WishPage extends StatefulWidget {
  final String type;
  const WishPage(this.type, {super.key});
  @override
  State<WishPage> createState() => _WishPageState();
}

class _WishPageState extends State<WishPage> {
  final own = TextEditingController();
  final Set<String> picked = {};
  String how = 'want';
  @override
  void initState() {
    super.initState();
    own.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    own.dispose();
    super.dispose();
  }

  /// What the partner reads, so in the content script.
  String _message(AppState a) {
    final names = [for (final w in a.content.wishes) if (picked.contains(w.id)) w.name.get(a.hindi), if (own.text.trim().isNotEmpty) own.text.trim()].join(', ');
    final (hg, hi) = widget.type == 'bring'
        ? ('Aate waqt ye le aana', 'आते वक़्त ये ले आना')
        : switch (how) {
            'me' => ('Aaj ye mere haath ka', 'आज ये मेरे हाथ का'),
            'tog' => ('Aaj ye saath me banayein?', 'आज ये साथ में बनाएँ?'),
            'ord' => ('Aaj ye bahar se mangwa lein?', 'आज ये बाहर से मँगवा लें?'),
            _ => ('Aaj ye khane ka mann hai', 'आज ये खाने का मन है'),
          };
    final s = a.hindi ? hi : hg;
    return s.endsWith('?') ? '$s $names' : '$s: $names';
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, bring = widget.type == 'bring', all = a.content.wishes.where((w) => w.type == widget.type).toList();
    return Scaffold(
      appBar: AppBar(title: Text(bring ? a.tr('Ye le aana', 'Please bring') : a.tr('Aaj kya khayein?', 'What shall we eat?'))),
      bottomNavigationBar: picked.isEmpty && own.text.trim().isEmpty
          ? null
          : SafeArea(minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: Doing(a.tr('Aage', 'Next'), () => context.open(SendSheet(text: _message(a), kind: widget.type, extra: {'i': picked.toList()})))),
      body: SafeArea(child: Body([
        if (!bring) ...[
          Chips<String>(
            options: {'want': a.tr('Mann hai', 'I\'m craving'), 'me': a.tr('Main banaun', 'I\'ll cook'), 'tog': a.tr('Saath banayein', 'Cook together'), 'ord': a.tr('Bahar se', 'Order in')},
            selected: {how}, onTap: (k) => setState(() => how = k),
          ),
          const SizedBox(height: 14),
        ],
        TextField(controller: own, maxLength: 60, decoration: InputDecoration(counterText: '', hintText: bring ? a.tr('Kuch aur? Yahan likho', 'Something else? Write it here') : a.tr('Kuch aur khana hai? Yahan likho', 'Another dish? Write it here'))),
        for (final g in groups.keys)
          if (all.any((w) => w.group == g)) ...[
            Heading(say(a, groups)[g]!),
            _Grid([for (final w in all.where((w) => w.group == g)) _Tile(w, picked.contains(w.id), () => setState(() => picked.contains(w.id) ? picked.remove(w.id) : picked.length < 6 ? picked.add(w.id) : null))]),
          ],
      ])),
    );
  }
}

class _Tile extends StatelessWidget {
  final Wish w;
  final bool on;
  final VoidCallback onTap;
  const _Tile(this.w, this.on, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true, selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(16), onTap: onTap,
        child: Container(
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? p.neel : p.soft, width: 2)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            AspectRatio(aspectRatio: 1.15, child: Stack(fit: StackFit.expand, children: [WishPic(w), if (on) Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.all(6), child: CircleAvatar(radius: 13, backgroundColor: p.neel, child: Icon(Icons.check, size: 18, color: p.onNeel))))])),
            Padding(padding: const EdgeInsets.all(8), child: Text(w.name.get(context.app.hindi), textAlign: TextAlign.center)),
          ]),
        ),
      ),
    );
  }
}

/// "I have left", with a rough time. Never a location.
class WayPage extends StatefulWidget {
  const WayPage({super.key});
  @override
  State<WayPage> createState() => _WayPageState();
}

class _WayPageState extends State<WayPage> {
  int mins = 30;
  bool ask = true;

  String _text(AppState a, String k, int? eta) {
    final h = a.hindi;
    return switch (k) {
      'left' => [
          h ? 'रास्ते में हूँ${eta == null ? '।' : ', लगभग ${clock(eta)} तक घर।'}' : 'Raaste me hoon${eta == null ? '.' : ', lagbhag ${clock(eta)} tak ghar.'}',
          if (ask) h ? 'कुछ लाना है?' : 'Kuch laana hai?',
        ].join(' '),
      'late' => h ? 'आज थोड़ी देर होगी। खाना खा लेना, इंतज़ार मत करना।' : 'Aaj thodi der hogi. Khana kha lena, intezaar mat karna.',
      'near' => h ? 'बस 5 मिनट, दरवाज़े पर मिलना।' : 'Bas 5 minute, darwaze par milna.',
      _ => h ? 'ठीक से पहुँच गए। चिंता मत करना।' : 'Theek se pahunch gaye. Chinta mat karna.',
    };
  }

  Future<void> _send(String k) async {
    final a = context.appNow, now = DateTime.now(), at = now.hour * 60 + now.minute + mins;
    final eta = k == 'left' && mins > 0 ? (at + 4) ~/ 5 * 5 % 1440 : null;
    await context.open(SendSheet(text: _text(a, k, eta), kind: 'way', extra: {'eta': ?eta}));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, w = say(a, ways);
    return SubPage(a.tr('Ghar aa rahe hain', 'Coming home'), [
      const ToBring(),
      Heading(a.tr('Kitni der me ghar?', 'How long till home?')),
      Chips<int>(options: {15: '15 min', 30: '30 min', 45: '45 min', 60: a.tr('1 ghanta', '1 hour'), 90: a.tr('Dedh ghanta', '1½ hours'), 0: a.tr('Pata nahi', 'Not sure')}, selected: {mins}, onTap: (m) => setState(() => mins = m)),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(a.tr('Saath me poochho: kuch laana hai?', 'Also ask if anything is needed')), value: ask, onChanged: (v) => setState(() => ask = v)),
      Doing(w['left']!, () => _send('left')),
      const SizedBox(height: 14),
      Rows([
        for (final (k, i) in const [('near', Icons.door_front_door_outlined), ('late', Icons.schedule), ('safe', Icons.verified_user_outlined)])
          ListTile(leading: Icon(i), title: Text(w[k]!), subtitle: Text(_text(a, k, null)), trailing: const Icon(Icons.send_outlined, size: 20), onTap: () => _send(k)),
      ]),
      Text(a.tr('Sirf aapka message jaata hai, location kabhi nahi.', 'Only your message is sent, never your location.'), style: context.text.bodySmall),
    ]);
  }
}

/// Things the partner is waiting for, until they are bought or a day passes.
class ToBring extends StatelessWidget {
  const ToBring({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = a.toBring.where((x) => x['seen'] != null).toList();
    if (l.isEmpty) return const SizedBox.shrink();
    return Rows([
      for (final x in l)
        ListTile(
          leading: Icon(Icons.shopping_bag_outlined, color: context.pal.haldi), title: Text(x['x']), onTap: () => openLove(context, x),
          trailing: TextButton(onPressed: () async {
            await a.reactLove(x['id'], 'got');
            if (context.mounted) await deliver(context);
          }, child: Text(a.tr('Le liya', 'Got it'))),
        ),
    ]);
  }
}

class HomeCard extends StatelessWidget {
  const HomeCard({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Ghar aur khana', 'Home and food'), style: context.text.titleMedium),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ActionChip(avatar: const Icon(Icons.directions_walk), label: Text(a.tr('Ghar aa rahe hain', 'Coming home')), onPressed: () => context.go(const WayPage())),
        ActionChip(avatar: const Icon(Icons.restaurant), label: Text(a.tr('Aaj kya khayein?', 'What shall we eat?')), onPressed: () => context.go(const WishPage('cook'))),
        ActionChip(avatar: const Icon(Icons.shopping_bag_outlined), label: Text(a.tr('Ye le aana', 'Please bring')), onPressed: () => context.go(const WishPage('bring'))),
      ]),
    ]));
  }
}

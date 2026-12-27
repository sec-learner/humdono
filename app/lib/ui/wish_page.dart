import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/content.dart';
import 'kit.dart';
import 'labels.dart';
import 'love_page.dart';
import 'trip.dart';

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

/// Every GIF, by when one would send it.
const Map<String, (String, String, List<String>)> stickerSets = {
  'pyar': ('Pyar', 'Love', ['hug', 'kiss', 'love', 'cute', 'dhadkan', 'forever', 'hold', 'mine', 'moon', 'teddy', 'blush', 'wow', 'marry']),
  'yaad': ('Yaad', 'Missing you', ['miss', 'come', 'wait', 'call', 'far', 'photo', 'phone']),
  'masti': ('Masti', 'Fun', ['lol', 'dance', 'cool', 'shock', 'think', 'smirk', 'monkey', 'ghost', 'boss', 'salary', 'lazy', 'drama']),
  'haal': ('Haal', 'How I am', ['yes', 'no', 'busy', 'tired', 'sick', 'cry', 'rain', 'cold', 'hot', 'strong', 'goodluck']),
  'manana': ('Manana', 'Make up', ['sorry', 'angry', 'peace', 'melt']),
  'khana': ('Khana', 'Food', ['chai', 'food', 'hungry', 'sweet', 'pizza', 'icecream', 'cookme', 'yummy']),
  'ghar': ('Ghar', 'Home', ['way', 'home', 'reached', 'water', 'medicine', 'walk', 'movie', 'morning', 'night']),
  'khaas': ('Khaas din', 'Special days', ['thanks', 'clap', 'proud', 'congrats', 'gift', 'party', 'bday', 'anniv', 'diwali', 'holi', 'newyear']),
};
const thankStickers = ['thanks', 'proud', 'clap', 'hug', 'boss', 'congrats'];
/// The words drawn in each GIF, for screen readers, the widget and old apps.
const _words = {
  'hug': ('Pyar wali jhappi', 'प्यार वाली झप्पी'), 'kiss': ('Ummaah!', 'उम्माह!'), 'love': ('Bas tum', 'बस तुम'), 'miss': ('Yaad aa rahi hai', 'याद आ रही है'), 'come': ('Jaldi aao na', 'जल्दी आओ ना'),
  'way': ('Bas pahunchte hain', 'बस पहुँचते हैं'), 'home': ('Ghar intezaar kar raha hai', 'घर इंतज़ार कर रहा है'), 'chai': ('Chai taiyaar hai', 'चाय तैयार है'), 'food': ('Khana taiyaar hai', 'खाना तैयार है'), 'hungry': ('Bhookh lagi hai!', 'भूख लगी है!'),
  'tired': ('Aaj thakaan hai', 'आज थकान है'), 'sorry': ('Maan jao na', 'मान जाओ ना'), 'thanks': ('Shukriya', 'शुक्रिया'), 'morning': ('Subah ho gayi', 'सुबह हो गई'), 'night': ('So jao ab', 'सो जाओ अब'), 'wow': ('Nazar na lage', 'नज़र न लगे'),
  'cute': ('Itne pyare kyun ho', 'इतने प्यारे क्यों हो'), 'dhadkan': ('Dil dhadak gaya', 'दिल धड़क गया'), 'forever': ('Hamesha saath', 'हमेशा साथ'), 'hold': ('Haath mat chhodna', 'हाथ मत छोड़ना'),
  'marry': ('Phir se shaadi karein?', 'फिर से शादी करें?'), 'blush': ('Sharma gaye', 'शरमा गए'), 'mine': ('Dil le gaye', 'दिल ले गए'), 'moon': ('Mera chaand', 'मेरा चाँद'),
  'teddy': ('Bhaalu wala hug', 'भालू वाला हग'), 'wait': ('Kab aaoge?', 'कब आओगे?'), 'call': ('Call karo na', 'कॉल करो ना'), 'far': ('Itni door kyun', 'इतनी दूर क्यों'),
  'photo': ('Ek photo bhejo', 'एक फ़ोटो भेजो'), 'lol': ('Pet dukh gaya', 'पेट दुख गया'), 'dance': ('Naacho!', 'नाचो!'), 'cool': ('Apna time aa gaya', 'अपना टाइम आ गया'),
  'shock': ('Kya baat kar rahe ho!', 'क्या बात कर रहे हो!'), 'think': ('Sochna padega', 'सोचना पड़ेगा'), 'smirk': ('Pata tha', 'पता था'), 'monkey': ('Kuch nahi dekha', 'कुछ नहीं देखा'),
  'ghost': ('Dar gaye na?', 'डर गए ना?'), 'boss': ('Ghar ke boss', 'घर के बॉस'), 'salary': ('Salary ud gayi', 'सैलरी उड़ गई'), 'lazy': ('Aaj kuch nahi karna', 'आज कुछ नहीं करना'),
  'drama': ('Drama shuru', 'ड्रामा शुरू'), 'yes': ('Haan ji', 'हाँ जी'), 'no': ('Na ji na', 'ना जी ना'), 'busy': ('Thoda busy', 'थोड़ा बिज़ी'),
  'sick': ('Tabiyat dheeli hai', 'तबीयत ढीली है'), 'rain': ('Baarish ho rahi hai', 'बारिश हो रही है'), 'cold': ('Thand lag rahi hai', 'ठंड लग रही है'), 'hot': ('Kitni garmi hai', 'कितनी गर्मी है'),
  'cry': ('Rona aa raha hai', 'रोना आ रहा है'), 'angry': ('Pehle manao', 'पहले मनाओ'), 'melt': ('Achha, maan gaye', 'अच्छा, मान गए'), 'peace': ('Sulah?', 'सुलह?'),
  'goodluck': ('Sab achha hoga', 'सब अच्छा होगा'), 'proud': ('Tum par naaz hai', 'तुम पर नाज़ है'), 'clap': ('Waah waah!', 'वाह वाह!'), 'pizza': ('Party kab?', 'पार्टी कब?'),
  'icecream': ('Thanda ho jaye?', 'ठंडा हो जाए?'), 'cookme': ('Aaj khana mera', 'आज खाना मेरा'), 'yummy': ('Maza aa gaya', 'मज़ा आ गया'), 'water': ('Paani piyo', 'पानी पियो'),
  'medicine': ('Dawai li?', 'दवाई ली?'), 'walk': ('Walk par chalein?', 'वॉक पर चलें?'), 'movie': ('Film chalein?', 'फ़िल्म चलें?'), 'reached': ('Pahunch gaye', 'पहुँच गए'),
  'bday': ('Janamdin mubarak', 'जन्मदिन मुबारक'), 'anniv': ('Saalgirah mubarak', 'सालगिरह मुबारक'), 'diwali': ('Shubh Diwali', 'शुभ दिवाली'), 'holi': ('Holi hai!', 'होली है!'),
  'newyear': ('Naya saal mubarak', 'नया साल मुबारक'), 'congrats': ('Kamaal kar diya', 'कमाल कर दिया'), 'gift': ('Surprise hai', 'सरप्राइज़ है'),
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

class StickerPage extends StatefulWidget {
  const StickerPage({super.key});
  @override
  State<StickerPage> createState() => _StickerPageState();
}

class _StickerPageState extends State<StickerPage> {
  String set = 'all';
  @override
  Widget build(BuildContext context) {
    final a = context.app, used = <String>[];
    for (final x in a.allLove.reversed) {
      if (x['out'] == true && x['k'] == 'sticker' && _words.containsKey(x['s']) && !used.contains(x['s'])) used.add(x['s']);
      if (used.length == 8) break;
    }
    return SubPage(a.tr('GIF stickers', 'GIF stickers'), [
      ChipLine<String>(options: {'all': a.tr('Sab', 'All'), if (used.length > 2) 'used': a.tr('Haal ke', 'Recent'), for (final e in stickerSets.entries) e.key: a.tr(e.value.$1, e.value.$2)}, selected: {set}, onTap: (k) => setState(() => set = k)),
      const SizedBox(height: 14),
      ...gridRows(context, [
        for (final s in set == 'used' ? used : set == 'all' ? {for (final e in stickerSets.values) ...e.$3} : stickerSets[set]!.$3)
          Semantics(key: ValueKey(s), button: true, child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => context.sheet(SendSheet(text: stickerText(a, s), kind: 'sticker', extra: {'s': s})), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: StickerArt(s, text: stickerText(a, s))))),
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

const Lab _meals = {'any': ('Kabhi bhi', 'Any time'), 'b': ('Nashte me', 'Breakfast'), 'l': ('Dopahar me', 'Lunch'), 's': ('Shaam ko', 'Evening'), 'd': ('Raat ko', 'Dinner'), 't': ('Kal', 'Tomorrow')};
const _mealWords = {'any': ('Aaj', 'आज'), 'b': ('Nashte me', 'नाश्ते में'), 'l': ('Dopahar me', 'दोपहर में'), 's': ('Shaam ko', 'शाम को'), 'd': ('Raat ko', 'रात को'), 't': ('Kal', 'कल')};
const Lab _whens = {'way': ('Aate waqt', 'On the way'), 'now': ('Aaj hi zaroori', 'Needed today'), 'free': ('Jab mauka mile', 'Whenever you can')};

class _WishPageState extends State<WishPage> {
  final own = TextEditingController();
  final Map<String, int> picked = {}; // how many of each
  String how = 'want', meal = 'any', when = 'way', group = 'all';
  bool get bring => widget.type == 'bring';
  int get most => bring ? 15 : how == 'vote' ? 4 : 6;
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

  void _pick(String id) {
    if (!picked.containsKey(id) && picked.length >= most) return context.say(context.appNow.tr('Ek baar me $most tak', 'Up to $most at a time'));
    setState(() => picked.containsKey(id) ? picked.remove(id) : picked[id] = 1);
  }

  List<String> _names(AppState a) => [
        for (final w in a.content.wishes) if (picked[w.id] case final int n) '${w.name.get(a.hindi)}${n > 1 ? ' ×$n' : ''}',
        for (final s in own.text.split(',')) if (s.trim().isNotEmpty) s.trim(),
      ];

  /// What the partner reads, so in the content script.
  String _message(AppState a) {
    final names = _names(a).join(', '), h = a.hindi, m = h ? _mealWords[meal]!.$2 : _mealWords[meal]!.$1;
    if (bring) {
      return '${switch (when) {
        'now' => h ? 'आज ही ये चाहिए' : 'Aaj hi ye chahiye',
        'free' => h ? 'जब मौक़ा मिले, ये ले आना' : 'Jab mauka mile, ye le aana',
        _ => h ? 'आते वक़्त ये ले आना' : 'Aate waqt ye le aana',
      }}: $names';
    }
    return switch (how) {
      'me' => h ? '$m ये मेरे हाथ का: $names' : '$m ye mere haath ka: $names',
      'tog' => h ? '$m ये साथ में बनाएँ? $names' : '$m ye saath me banayein? $names',
      'ord' => h ? '$m ये बाहर से मँगवा लें? $names' : '$m ye bahar se mangwa lein? $names',
      _ => h ? '$m ये खाने का मन है: $names' : '$m ye khane ka mann hai: $names',
    };
  }

  Future<void> _next(AppState a) async {
    final o = _names(a), ids = picked.keys.toList(), h = a.hindi, m = h ? _mealWords[meal]!.$2 : _mealWords[meal]!.$1;
    if (how == 'vote' && !bring) {
      if (o.length < 2) return context.say(a.tr('Kam se kam do cheezein chuno', 'Pick at least two'));
      return sendNow(context, 'choose', h ? '$m क्या खाएँ? तुम चुनो।' : '$m kya khayein? Tum chuno.', {'o': o.take(6).toList(), 'i': ids});
    }
    context.open(SendSheet(text: _message(a), kind: widget.type, extra: {'i': ids, if (bring) 'o': o}));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, meat = a.setting('nonveg', true), n = _names(a).length;
    final all = a.content.wishes.where((w) => w.type == widget.type && (bring || meat || w.group != 'nonveg')).toList();
    final have = [for (final g in groups.keys) if (all.any((w) => w.group == g)) g], often = [for (final id in a.oftenAsked(widget.type)) ...all.where((w) => w.id == id)];
    final q = own.text.split(',').last.trim().toLowerCase();
    final found = q.length < 2 ? const <Wish>[] : all.where((w) => !picked.containsKey(w.id) && (w.name.hg.toLowerCase().contains(q) || w.name.hi.contains(q))).take(6).toList();
    Widget grid(Iterable<Wish> l) => _Grid([for (final w in l) _Tile(w, picked[w.id], () => _pick(w.id), bring ? (d) => setState(() => picked[w.id] = (picked[w.id]! + d).clamp(1, 9)) : null)]);
    return Scaffold(
      appBar: AppBar(title: Text(bring ? a.tr('Ye le aana', 'Please bring') : a.tr('Aaj kya khayein?', 'What shall we eat?'))),
      bottomNavigationBar: n == 0
          ? null
          : SafeArea(minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: Doing(how == 'vote' && !bring ? a.tr('${a.partner} chunenge ($n)', 'Let ${a.partner} choose ($n)') : a.tr('Aage ($n)', 'Next ($n)'), a.paired || how != 'vote' ? () => _next(a) : () async => context.say(a.tr('Pehle partner se judo', 'Connect with your partner first')))),
      body: SafeArea(child: Body([
        if (bring) ChipLine<String>(options: say(a, _whens), selected: {when}, onTap: (k) => setState(() => when = k))
        else ...[
          ChipLine<String>(
            options: {'want': a.tr('Mann hai', 'I\'m craving'), 'vote': a.tr('Tum chuno', 'You choose'), 'me': a.tr('Main banaun', 'I\'ll cook'), 'tog': a.tr('Saath banayein', 'Cook together'), 'ord': a.tr('Bahar se', 'Order in')},
            selected: {how}, onTap: (k) => setState(() {
              how = k;
              while (picked.length > most) {
                picked.remove(picked.keys.last);
              }
            }),
          ),
          if (how == 'vote') Padding(padding: const EdgeInsets.only(top: 8), child: Text(a.tr('2 se 4 cheezein chuno. ${a.partner} unme se ek chunenge.', 'Pick 2 to 4 things. ${a.partner} chooses one of them.'))),
          const SizedBox(height: 4),
          ChipLine<String>(options: say(a, _meals), selected: {meal}, onTap: (k) => setState(() => meal = k)),
        ],
        const SizedBox(height: 10),
        Row(children: [Expanded(child: TextField(controller: own, maxLength: 120, decoration: InputDecoration(counterText: '', prefixIcon: const Icon(Icons.search), hintText: bring ? a.tr('Dhoondho ya likho: doodh, sui dhaaga', 'Search or write: milk, thread') : a.tr('Dhoondho ya apna likho', 'Search or write your own')))),
          if (!bring) Padding(padding: const EdgeInsets.only(left: 8), child: IconButton.filledTonal(tooltip: a.tr('Kismat se chuno', 'Leave it to luck'), icon: const Text('🎲', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 24)), onPressed: () async {
            final w = await context.sheet<Wish>(_Dice(group == 'all' ? all : all.where((w) => w.group == group).toList()));
            if (w != null && mounted && !picked.containsKey(w.id)) _pick(w.id);
          })),
        ]),
        if (found.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final w in found) ActionChip(avatar: Text(w.emoji), label: Text(w.name.get(a.hindi)), onPressed: () {
            final parts = own.text.split(',')..removeLast();
            own.text = parts.isEmpty ? '' : '${parts.join(',')}, ';
            _pick(w.id);
          }),
        ])),
        const SizedBox(height: 6),
        ChipLine<String>(options: {'all': a.tr('Sab', 'All'), if (!bring) 'veg': a.tr('🌱 Sirf veg', '🌱 Veg only'), for (final g in have) g: say(a, groups)[g]!}, selected: {group, if (!meat) 'veg'}, onTap: (k) {
          if (k != 'veg') return setState(() => group = k);
          for (final w in a.content.wishes) {
            if (meat && w.group == 'nonveg') picked.remove(w.id);
          }
          if (group == 'nonveg') group = 'all';
          a.set('nonveg', !meat);
        }),
        if (group == 'all' && often.length > 1) ...[Heading(a.tr('Aksar mangte ho', 'You ask for these often')), grid(often)],
        for (final g in have) if (group == 'all' || group == g) ...[Heading(say(a, groups)[g]!), grid(all.where((w) => w.group == g))],
      ])),
    );
  }
}

/// Runs through the dishes and stops at one.
class _Dice extends StatefulWidget {
  final List<Wish> all;
  const _Dice(this.all);
  @override
  State<_Dice> createState() => _DiceState();
}

class _DiceState extends State<_Dice> {
  final r = Random();
  late Wish w = widget.all[r.nextInt(widget.all.length)];
  int left = 0;
  Timer? t;
  @override
  void initState() {
    super.initState();
    _roll();
  }

  void _roll() {
    left = 16;
    void step() {
      if (!mounted) return;
      setState(() {
        w = widget.all[r.nextInt(widget.all.length)];
        left--;
      });
      if (left > 0) t = Timer(Duration(milliseconds: 60 + (16 - left) * 12), step);
    }

    t?.cancel();
    t = Timer(const Duration(milliseconds: 60), step);
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Column(children: [
      ClipRRect(borderRadius: BorderRadius.circular(20), child: SizedBox(width: 230, height: 190, child: WishPic(w))),
      const SizedBox(height: 12),
      Text(w.name.get(a.hindi), textAlign: TextAlign.center, style: context.text.headlineSmall),
      const SizedBox(height: 14),
      FilledButton(onPressed: left > 0 ? null : () => Navigator.pop(context, w), child: Text(a.tr('Yahi khayenge', 'This one'))),
      TextButton(onPressed: left > 0 ? null : () => setState(_roll), child: Text(a.tr('Phir se ghumao', 'Spin again'))),
    ]);
  }
}

class _Tile extends StatelessWidget {
  final Wish w;
  final int? n;
  final VoidCallback onTap;
  final void Function(int)? onMore;
  const _Tile(this.w, this.n, this.onTap, this.onMore);
  @override
  Widget build(BuildContext context) {
    final p = context.pal, on = n != null, a = context.app;
    Widget step(IconData i, String t, int d) => IconButton(tooltip: t, visualDensity: VisualDensity.compact, icon: Icon(i, size: 20), onPressed: () => onMore!(d));
    return Semantics(
      button: true, selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(16), onTap: onTap,
        child: Container(
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? p.neel : p.soft, width: 2)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            AspectRatio(aspectRatio: 1.15, child: Stack(fit: StackFit.expand, children: [WishPic(w), if (on) Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.all(6), child: CircleAvatar(radius: 13, backgroundColor: p.neel, child: Icon(Icons.check, size: 18, color: p.onNeel))))])),
            Padding(padding: const EdgeInsets.all(8), child: Text(w.name.get(a.hindi), textAlign: TextAlign.center)),
            if (on && onMore != null) FittedBox(child: Row(mainAxisSize: MainAxisSize.min, children: [step(Icons.remove, a.tr('Kam', 'Less'), -1), Text('$n', style: context.text.titleMedium), step(Icons.add, a.tr('Zyada', 'More'), 1)])),
          ]),
        ),
      ),
    );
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

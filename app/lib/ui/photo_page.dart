import 'dart:convert';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/dates.dart';
import '../core/marks.dart';
import '../core/movie.dart';
import '../core/photo.dart';
import '../services/files.dart';
import 'kit.dart';
import 'labels.dart';
import 'mark_page.dart';
import 'premium_page.dart';

const Lab lookNames = {
  'none': ('Asli', 'Original'), 'clear': ('Saaf', 'Clear'), 'soft': ('Naram', 'Soft'), 'portrait': ('Dhundhla peeche', 'Blur behind'), 'film': ('Film', 'Film'), 'golden': ('Sunehri shaam', 'Golden hour'), 'cinema': ('Cinema', 'Cinema'),
  'rose': ('Gulabi', 'Rose'), 'monsoon': ('Saawan', 'Monsoon'), 'moon': ('Chaandni', 'Moonlight'), 'leak': ('Dhoop jhalki', 'Light leak'), 'instant': ('Turant photo', 'Instant'), 'old': ('Purani yaad', 'Old memory'),
  'bw': ('Black & white', 'Black & white'), 'noir': ('Khidki ki roshni', 'Window light'), 'paint': ('Oil painting', 'Oil painting'), 'water': ('Watercolour', 'Watercolour'), 'sketch': ('Pencil', 'Pencil'), 'charcoal': ('Koyla', 'Charcoal'),
  'crayon': ('Rangeen pencil', 'Colour pencil'), 'cartoon': ('Cartoon', 'Cartoon'), 'glass': ('Rangeen kaanch', 'Stained glass'), 'pop': ('Poster', 'Poster'), 'neon': ('Neon', 'Neon'), 'pixel': ('Pixel', 'Pixel'),
};
const Lab motionNames = {
  'none': ('Nahi', 'None'), 'depth': ('Gehraai', '2.5D depth'), 'zoom': ('Dheere paas', 'Slow zoom'), 'hearts': ('Udte dil', 'Hearts'), 'petals': ('Phool barse', 'Rose petals'), 'leaves': ('Patte', 'Leaves'), 'bokeh': ('Roshni ke gole', 'Soft lights'),
  'rays': ('Dhoop', 'Sun rays'), 'candle': ('Candle light', 'Candle light'), 'fireflies': ('Jugnu', 'Fireflies'), 'rain': ('Baarish', 'Rain'), 'mist': ('Kohra', 'Mist'), 'snow': ('Barf', 'Snow'), 'water': ('Paani me', 'On water'),
  'bubbles': ('Bulbule', 'Bubbles'), 'sparkle': ('Chamak', 'Sparkle'), 'confetti': ('Party', 'Confetti'), 'fireworks': ('Aatishbazi', 'Fireworks'), 'beat': ('Dhadkan', 'Heartbeat'), 'rainbow': ('Rangoli', 'Rainbow foil'), 'film': ('Purani film', 'Old film'),
};
const Lab frameNames = {
  'none': ('Nahi', 'None'), 'polaroid': ('Polaroid', 'Polaroid'), 'hearts': ('Dil', 'Hearts'), 'roses': ('Gulab', 'Roses'), 'genda': ('Gende ki mala', 'Marigold'), 'velvet': ('Makhmali dil', 'Velvet heart'), 'wood': ('Lakdi', 'Wood'), 'gold': ('Sona', 'Gold'),
  'gallery': ('Gallery', 'Gallery'), 'scrap': ('Album', 'Scrapbook'), 'torn': ('Phata kaagaz', 'Torn paper'), 'lights': ('Jhilmil', 'Fairy lights'), 'neon': ('Neon', 'Neon'), 'filmstrip': ('Film reel', 'Film strip'), 'stamp': ('Daak ticket', 'Stamp'),
};

/// Where the photo comes from. Opened from the chat.
class PhotoSheet extends StatelessWidget {
  const PhotoSheet({super.key});
  static Future<void> start(BuildContext context) async {
    final a = context.appNow;
    if (!a.auto) {
      if (!a.premium) return context.go(const PremiumPage());
      return context.say(a.tr('Photo ke liye pehle “apne aap bhejna” chalu karo.', 'Turn on automatic sending first to share photos.'));
    }
    await context.open(const PhotoSheet());
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    ListTile way(IconData i, String t, String sub, Future<List<XFile?>> Function() pick) => ListTile(contentPadding: EdgeInsets.zero, leading: Icon(i, size: 28), title: Text(t), subtitle: Text(sub), onTap: () async {
          final nav = Navigator.of(context), root = nav.context;
          nav.pop();
          try {
            final all = [for (final f in (await pick()).take(6)) ?await f?.readAsBytes()];
            if (all.isNotEmpty) await nav.push(MaterialPageRoute<void>(builder: (_) => StudioPage(all)));
          } catch (_) {
            if (root.mounted) root.say(a.tr('Photo nahi khul paayi. Phone ki Settings me app ko ijazat do.', 'The photo could not be opened. Allow it for the app in phone Settings.'));
          }
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('Photo bhejo', 'Send a photo'), style: context.text.titleLarge),
      const SizedBox(height: 6),
      way(Icons.photo_library_outlined, a.tr('Gallery se', 'From the gallery'), a.tr('Cartoon, pencil, GIF, jo chaho banao', 'Turn it into a cartoon, a sketch or a GIF'), () async => [await ImagePicker().pickImage(source: ImageSource.gallery)]),
      way(Icons.photo_camera_outlined, a.tr('Camera se', 'With the camera'), a.tr('Abhi khincho', 'Take one now'), () async => [await ImagePicker().pickImage(source: ImageSource.camera)]),
      way(Icons.movie_filter_outlined, a.tr('Kai photo se chalti photo', 'One moving photo from several'), a.tr('2 se 6 photo chuno', 'Choose 2 to 6 photos'), () => ImagePicker().pickMultiImage(limit: 6)),
      Text(a.tr('Sab kuch aapke phone par hi banta hai. Photo lock ho kar jaati hai.', 'It is all made on your phone, and the photo is locked before it leaves.'), style: context.text.bodySmall),
    ]);
  }
}

class StudioPage extends StatefulWidget {
  final List<Uint8List> files;
  const StudioPage(this.files, {super.key});
  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  final caption = TextEditingController();
  List<Raster>? all;
  bool bad = false, sending = false;
  String look = 'none', motion = 'none', frame = 'none';
  int part = 0, _turn = 0;
  Made? seen;
  final small = <String, Uint8List>{};
  final marks = <Stroke>[];
  bool get many => widget.files.length > 1;
  @override
  void initState() {
    super.initState();
    _open().ignore();
  }

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final l = [for (final f in widget.files) await readPhoto(f, many ? 700 : 1440)];
      if (!mounted) return;
      setState(() => all = l);
      await _show();
      if (many) return;
      await _tiny();
    } catch (_) {
      if (mounted) setState(() => bad = true);
    }
  }

  /// Fills the strip that is open now with this very photo, one after another.
  Future<void> _tiny() async {
    final now = part, r = shrink(all!.first, now == 0 ? 200 : 130);
    for (final k in [looks, motions, frames][now]) {
      if (small['$now$k'] != null) continue;
      final m = await switch (now) { 0 => makePhoto(r, look: k), 1 => makePhoto(r, motion: k), _ => makePhoto(r, frame: k) };
      if (!mounted) return;
      setState(() => small['$now$k'] = m.data);
      if (part != now) return;
    }
  }

  /// The preview is smaller, so that it comes at once.
  Future<Made> _made({bool full = false}) async {
    if (many) return makeShow(all!);
    final r = full ? all!.first : shrink(all!.first, 720);
    return makePhoto(r, look: look, motion: motion, frame: frame, side: full ? 620 : 380, ink: await inkOf(marks, r.w, r.h));
  }

  Future<void> _draw() async {
    final nav = Navigator.of(context), m = await makePhoto(shrink(all!.first, 1080), look: look);
    if (!mounted) return;
    await nav.push(MaterialPageRoute<void>(builder: (_) => MarkPage(m, marks)));
    if (mounted) _set(() {});
  }

  Future<void> _show() async {
    final me = ++_turn, m = await _made();
    if (mounted && me == _turn) setState(() => seen = m);
  }

  Future<void> _send() async {
    final a = context.appNow, page = Navigator.of(context), re = a.replyTo.value;
    setState(() => sending = true);
    final m = many ? seen ?? await _made() : await _made(full: true);
    a.replyTo.value = null;
    await a.sendPhoto(m.data, type: m.type, w: m.w, h: m.h, thumb: m.thumb, caption: caption.text.trim(), re: re);
    a.syncNow().ignore();
    if (!mounted) return;
    page.popUntil((r) => r.isFirst);
    a.showChat();
  }

  void _set(VoidCallback f) {
    setState(f);
    _show().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal, m = seen;
    Widget strip(Lab l, String now, ValueChanged<String> f) => SizedBox(height: 66 + 26 * MediaQuery.textScalerOf(context).scale(1), child: ListView(key: ValueKey(part), scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          for (final e in say(a, l).entries)
            Semantics(button: true, selected: now == e.key, child: GestureDetector(onTap: () => f(e.key), child: Container(
              width: 82, margin: const EdgeInsets.only(right: 8),
              child: Column(children: [
                Container(
                  width: 72, height: 62, clipBehavior: Clip.antiAlias, foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(width: now == e.key ? 3 : 1, color: now == e.key ? p.haldi : p.line)), decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
                  child: small['$part${e.key}'] == null ? null : Image(image: picOf(small['$part${e.key}']!), fit: part == 2 ? BoxFit.contain : BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true),
                ),
                Flexible(child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
              ]),
            ))),
        ]));
    return Scaffold(
      appBar: AppBar(title: Text(many ? a.tr('Chalti photo', 'Moving photo') : a.tr('Photo sajao', 'Dress up the photo'))),
      body: SafeArea(child: bad
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(a.tr('Ye photo nahi khul paayi. Doosri chuno.', 'This photo could not be opened. Try another one.'), textAlign: TextAlign.center)))
          : Column(children: [
              Expanded(child: Padding(padding: const EdgeInsets.all(12), child: Center(child: m == null
                  ? const CircularProgressIndicator()
                  : Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: softShadow(context)), clipBehavior: Clip.antiAlias, child: Image(image: picOf(m.data), gaplessPlayback: true, fit: BoxFit.contain, filterQuality: FilterQuality.medium, semanticLabel: a.tr('Aapki photo', 'Your photo')))))),
              if (!many) ...[
                FilledButton.tonalIcon(onPressed: all == null || sending ? null : () => _draw().ignore(), icon: const Icon(Icons.draw_outlined), label: Text(marks.isEmpty ? a.tr('Pencil se likho ya nishaan lagao', 'Draw or mark with a pencil') : a.tr('Nishaan badlo', 'Change the marks'))),
                SizedBox(height: 40, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (final (i, t) in [a.tr('Roop', 'Look'), a.tr('Hilta hua', 'Motion'), a.tr('Frame', 'Frame')].indexed)
                    TextButton(onPressed: () {
                      setState(() => part = i);
                      if (all != null) _tiny().ignore();
                    }, child: Text(t, style: TextStyle(fontWeight: part == i ? FontWeight.w700 : null, decoration: part == i ? TextDecoration.underline : null))),
                ])),
                strip(const [lookNames, motionNames, frameNames][part], [look, motion, frame][part], (k) => _set(() => part == 0 ? look = k : part == 1 ? motion = k : frame = k)),
              ],
              Padding(padding: const EdgeInsets.fromLTRB(12, 6, 8, 10), child: Row(children: [
                Expanded(child: TextField(controller: caption, maxLength: 200, minLines: 1, maxLines: 3, decoration: InputDecoration(isDense: true, counterText: '', hintText: a.tr('Kuch likhna hai?', 'Add a few words')))),
                const SizedBox(width: 6),
                IconButton.filled(tooltip: a.tr('Bhejo', 'Send'), iconSize: 26, onPressed: m == null || sending ? null : _send, icon: sending ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.send)),
              ])),
            ])),
    );
  }
}

/// A photo of the chat, wherever it is shown. Until it is here, its blur.
class PicBox extends StatefulWidget {
  final J x;
  final BoxFit fit;
  final int? sharp; // dots across; small pictures need little memory
  const PicBox(this.x, {super.key, this.fit = BoxFit.cover, this.sharp});
  @override
  State<PicBox> createState() => _PicBoxState();
}

class _PicBoxState extends State<PicBox> {
  Future<Uint8List?>? f;
  late final Uint8List? blur = () {
    try {
      return base64.decode(widget.x['p']['t'] as String);
    } catch (_) {
      return null;
    }
  }();
  @override
  Widget build(BuildContext context) {
    final a = context.app, x = widget.x, here = a.hasPic(x);
    if (here) f ??= a.pic(x);
    Widget none(bool lost) => Stack(fit: StackFit.expand, children: [
          if (blur != null) Image.memory(blur!, fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => ColoredBox(color: context.pal.soft), excludeFromSemantics: true) else ColoredBox(color: context.pal.soft),
          Center(child: lost
              ? Container(padding: const EdgeInsets.all(10), margin: const EdgeInsets.all(12), decoration: BoxDecoration(color: context.pal.card, borderRadius: BorderRadius.circular(12)), child: Text(a.tr('Photo ab nahi hai. Dobara bhejne ko kaho.', 'This photo is gone. Ask for it again.'), textAlign: TextAlign.center, style: context.text.bodySmall))
              : const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))),
        ]);
    if (!here) return none(x['lost'] == true);
    return FutureBuilder(future: f, builder: (_, s) => s.data == null ? none(s.connectionState == ConnectionState.done) : Image(image: picOf(s.data!, sharp: widget.sharp), fit: widget.fit, filterQuality: FilterQuality.medium, gaplessPlayback: true, semanticLabel: a.tr('Photo', 'Photo'), errorBuilder: (_, _, _) => none(true)));
  }
}

/// One photo, large. A swipe shows the next one.
class PhotoPage extends StatefulWidget {
  final String id;
  const PhotoPage(this.id, {super.key});
  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  late final List<J> all = context.appNow.album;
  late int at = all.indexWhere((x) => x['id'] == widget.id).clamp(0, all.isEmpty ? 0 : all.length - 1);
  late final page = PageController(initialPage: at);
  @override
  void dispose() {
    page.dispose();
    super.dispose();
  }

  String get ext => all[at]['p']['m'] == 'jpg' ? 'jpg' : 'gif';
  String get mime => ext == 'gif' ? 'image/gif' : 'image/jpeg';
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    if (all.isEmpty) return Scaffold(appBar: AppBar(), body: Center(child: Text(a.tr('Photo nahi mili', 'No photo here'))));
    final x = all[at], text = x['x'] == '📷' ? '' : x['x'] as String;
    Future<void> with_(Future<void> Function(Uint8List d) f, {bool keep = false}) async {
      final d = await a.pic(x);
      if (d != null) await f(keep || !Movie.looksLike(d) ? d : await toGif(d));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text('${x['out'] == true ? a.tr('Aap', 'You') : a.partner}, ${shortDate(x['d'])}', style: const TextStyle(color: Colors.white, fontSize: 18)), actions: [
        if (Files.can) IconButton(tooltip: a.tr('Gallery me save karo', 'Save to the gallery'), icon: const Icon(Icons.download_outlined), onPressed: () => with_((d) async {
          final ok = await Files.gallery(d, 'humdono-${x['id']}.$ext', mime).catchError((_) => false);
          if (context.mounted) context.say(ok ? a.tr('Gallery me save ho gayi.', 'Saved to the gallery.') : a.tr('Save nahi ho paayi.', 'It could not be saved.'));
        })),
        IconButton(tooltip: a.tr('Share karo', 'Share'), icon: const Icon(Icons.share_outlined), onPressed: () => with_((d) async => SharePlus.instance.share(ShareParams(files: [XFile.fromData(d, mimeType: mime)], fileNameOverrides: ['humdono.$ext'])).ignore())),
        IconButton(tooltip: a.tr('Isse kuch banao', 'Make something of it'), icon: const Icon(Icons.auto_fix_high), onPressed: () => with_((d) async => context.go(StudioPage([d])).ignore(), keep: true)),
      ]),
      body: Stack(children: [
        PageView.builder(controller: page, itemCount: all.length, onPageChanged: (i) => setState(() => at = i), itemBuilder: (_, i) => InteractiveViewer(maxScale: 5, child: Center(child: PicBox(all[i], fit: BoxFit.contain)))),
        if (text.isNotEmpty) Positioned(left: 0, right: 0, bottom: 0, child: Container(color: Colors.black54, padding: EdgeInsets.fromLTRB(20, 12, 20, 14 + MediaQuery.paddingOf(context).bottom), child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)))),
      ]),
    );
  }
}

class AlbumPage extends StatelessWidget {
  const AlbumPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, l = a.album.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(a.tr('Hamari photos', 'Our photos'))),
      body: SafeArea(child: l.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(a.tr('Chat me photo bhejo, sab yahan jama hoti rahengi.', 'Send a photo in the chat and it will be kept here.'), textAlign: TextAlign.center)))
          : GridView.builder(
              padding: const EdgeInsets.all(8), gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, mainAxisSpacing: 6, crossAxisSpacing: 6), itemCount: l.length,
              itemBuilder: (context, i) => GestureDetector(onTap: () => context.go(PhotoPage(l[i]['id'])), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: PicBox(l[i], key: ValueKey(l[i]['id']), sharp: 300))),
            )),
    );
  }
}

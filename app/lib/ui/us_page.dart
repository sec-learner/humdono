import 'package:material_ui/material_ui.dart';
import '../core/content.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'backup_page.dart';
import 'fun_page.dart';
import 'ideas_page.dart';
import 'info_page.dart';
import 'love_page.dart';
import 'month_page.dart';
import 'pair_page.dart';
import 'photo_page.dart';
import 'premium_page.dart';
import 'question.dart';

class UsPage extends StatelessWidget {
  const UsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, thanks = a.list('thanks').reversed.take(5).toList();
    final lessons = a.content.lessons.where((l) => forMode(l.mode, a.mode)).toList();
    return Body([
      const SizedBox(height: 8),
      Text(a.tr('Hum dono', 'Us'), style: context.text.headlineMedium),
      const SizedBox(height: 12),
      const LoveCard(),
      Rows([
        ListTile(leading: const Icon(Icons.link), title: Text(a.paired ? a.tr('${a.partner} se jude ho', 'Connected with ${a.partner}') : a.tr('${a.partner} ko jodo', 'Connect ${a.partner}')), subtitle: Text(a.paired ? a.tr('Kya dikhe, ye aap chuno', 'You choose what they see') : a.tr('Ek link bhejo, bas', 'Just send one link')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(a.paired ? const SharePage() : const PairPage())),
        ListTile(leading: const Icon(Icons.timeline), title: Text(a.tr('Hamari kahani', 'Our story')), subtitle: Text(a.tr('Khaas din, ek ke baad ek', 'The days that matter, in order')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const StoryPage())),
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(a.tr('Hamari photos', 'Our photos')), subtitle: Text(a.tr('Chat me bheji hui sab', 'Everything sent in the chat')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const AlbumPage())),
        ListTile(leading: const Icon(Icons.shield_outlined), title: const Text('Backup'), subtitle: Text(a.hasVault ? a.tr('Chalu hai', 'It is on') : a.tr('Chat aur photo kabhi na khoye', 'Never lose your chats and photos')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const BackupPage())),
        ListTile(leading: const Icon(Icons.bookmark_outline), title: Text(a.tr('${a.partner} ki pasand', 'What ${a.partner} likes')), subtitle: Text(a.tr('${a.list('likes').length} baatein likhi hain', '${a.list('likes').length} things written down')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const LikesPage())),
        ListTile(leading: const Icon(Icons.lightbulb_outline), title: Text(a.tr('Date aur gift planner', 'Date and gift planner')), trailing: Icon(a.premium ? Icons.chevron_right : Icons.lock_outline), onTap: () => context.go(a.premium ? const IdeasPage() : const PremiumPage())),
        ListTile(leading: const Icon(Icons.forum_outlined), title: Text(a.tr('Purane sawaal jawab', 'Past questions')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const AnswersPage())),
        ListTile(leading: const Icon(Icons.bar_chart), title: Text(a.tr('Mahine ka hisaab', 'Your month')), trailing: Icon(a.premium ? Icons.chevron_right : Icons.lock_outline), onTap: () => context.go(a.premium ? const MonthPage() : const PremiumPage())),
        ListTile(leading: const Icon(Icons.medical_information_outlined), title: Text(a.tr('Zaroori jaankari card', 'Important info card')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const InfoPage())),
        ListTile(leading: const Icon(Icons.air), title: Text(a.tr('1 minute saans', '1 minute to breathe')), subtitle: Text(a.tr('Jab din bhaari lage', 'For when the day feels heavy')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const BreathPage())),
        ListTile(leading: const Icon(Icons.workspace_premium_outlined), title: const Text('Premium'), subtitle: Text(a.content.premiumOpen ? a.tr('Abhi sabke liye khula hai', 'Open to everyone right now') : a.premium ? a.tr('Dono ke liye chalu hai', 'On for both of you') : a.tr('Ek payment, dono ke liye', 'One payment, for both of you')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const PremiumPage())),
      ]),
      if (thanks.isNotEmpty) ...[
        Heading(a.tr('Thank you', 'Thank you')),
        Rows([for (final t in thanks) ListTile(leading: Icon(Icons.favorite, color: (t['out'] == true) == a.wife ? context.pal.her : context.pal.him), title: Text(t['x']), subtitle: Text('${t['out'] == true ? a.tr('Aapne kaha', 'You said') : a.tr('${a.partner} ne kaha', '${a.partner} said')}, ${shortDate(t['d'])}'))]),
      ],
      Heading(a.tr('Do minute ki seekh', 'Two minute lessons')),
      Rows([
        for (final l in lessons)
          ListTile(title: Text(l.title.get(a.hindi)), trailing: Icon(l.premium && !a.premium ? Icons.lock_outline : Icons.chevron_right), onTap: () => context.go(l.premium && !a.premium ? const PremiumPage() : TextPage(l.title, l.body, health: true))),
      ]),
    ]);
  }
}

class TextPage extends StatelessWidget {
  final Tx title, body;
  final bool health;
  const TextPage(this.title, this.body, {super.key, this.health = false});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(title.get(a.hindi), [
      for (final p in body.get(a.hindi).split('\n\n')) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(p, style: context.text.bodyLarge)),
      if (health) Text(a.tr('Ye aam jaankari hai, doctor ki salah nahi.', 'This is general information, not medical advice.'), style: context.text.bodySmall),
    ]);
  }
}

class LikesPage extends StatefulWidget {
  const LikesPage({super.key});
  @override
  State<LikesPage> createState() => _LikesPageState();
}

class _LikesPageState extends State<LikesPage> {
  final c = TextEditingController();
  bool like = true;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, all = a.list('likes');
    return SubPage(a.tr('${a.partner} ki pasand', 'What ${a.partner} likes'), [
      Text(a.tr('Chhoti baatein likho: chai kaisi, kaun si mithai, kis baat se chidh. Ye sirf aapke phone par rehti hain.', 'Write down small things: how they take their tea, which sweet, what annoys them. This stays on your phone only.')),
      const SizedBox(height: 14),
      Chips<bool>(options: {true: a.tr('Pasand', 'Likes'), false: a.tr('Naapasand', 'Dislikes')}, selected: {like}, onTap: (v) => setState(() => like = v)),
      const SizedBox(height: 10),
      TextField(controller: c, maxLength: 80, decoration: InputDecoration(hintText: like ? a.tr('jaise: adrak wali chai, kam cheeni', 'e.g. ginger tea, less sugar') : a.tr('jaise: subah subah phone call', 'e.g. phone calls early in the morning'))),
      Doing(a.tr('Jodo', 'Add'), () async {
        if (c.text.trim().isEmpty) return;
        await a.put({'likes': [...all, {'id': hex(randomBytes(6)), 'x': c.text.trim(), 'like': like}]});
        c.clear();
      }),
      const SizedBox(height: 14),
      for (final l in [true, false])
        if (all.any((x) => x['like'] == l)) ...[
          Heading(l ? a.tr('Pasand', 'Likes') : a.tr('Naapasand', 'Dislikes')),
          Rows([for (final x in all.where((x) => x['like'] == l)) ListTile(title: Text(x['x']), trailing: IconButton(tooltip: a.tr('Hatao', 'Remove'), icon: const Icon(Icons.close), onPressed: () => a.put({'likes': all.where((y) => y['id'] != x['id']).toList()})))]),
        ],
    ]);
  }
}

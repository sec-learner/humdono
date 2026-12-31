import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import 'home.dart';
import 'gift.dart';
import 'kit.dart';
import 'labels.dart';
import 'premium_page.dart';
import 'setup.dart';

String linkError(AppState a, Object e) => switch (e is LinkProblem ? e.code : '') {
      'self' => a.tr('Ye aapka apna QR hai. Ise partner ke phone se scan karo.', 'This is your own QR. Scan it from your partner\'s phone.'),
      'old' => a.tr('Ye update purana hai ya pehle khul chuka hai.', 'This update is old or was already opened.'),
      'nopair' => a.tr('Pehle partner se judo, phir unka update khulega.', 'Connect with your partner first, then their update will open.'),
      'used' when a.paired => a.tr('Aap ${a.partner} se jud chuke ho.', 'You are already connected with ${a.partner}.'),
      'used' => a.tr('Ye link istemal ho chuka hai ya purana hai. Partner se naya link maango.', 'This link was already used or is too old. Ask your partner for a new one.'),
      'offline' => a.tr('Internet nahi mila. Thodi der me phir koshish karo.', 'No internet. Try again in a moment.'),
      'premium' => a.tr('Link se judna premium me hai.', 'Connecting by link is part of premium.'),
      _ => a.tr('Ye link nahi khula. Poora message copy hua hai? Nahi to partner se dobara bhejne ko kaho.', 'This link did not open. Did you copy the whole message? If not, ask your partner to send it again.'),
    };

/// Opens a scanned, pasted or tapped link. Joining a partner always asks
/// first, so a stray link cannot replace the partner someone already has.
Future<void> handleLink(BuildContext context, String text) async {
  final a = context.appNow;
  if (text.trim() == 'humdono://chat') {
    Navigator.of(context).popUntil((r) => r.isFirst);
    return a.showChat();
  }
  try {
    if (AppState.inviteIn(text) case final secret?) {
      final them = await a.readInvite(secret);
      if (!context.mounted) return;
      final who = (them['n'] as String? ?? '').isEmpty ? a.partner : them['n'];
      if (!await context.sure(a.tr('$who se judein?', 'Connect with $who?'), a.paired ? a.tr('Abhi wala jod toot jayega aur unki jaankari is phone se hat jayegi.', 'Your current connection will end and their information will be removed from this phone.') : a.tr('Sirf tab judo jab ye link aapke partner ne khud bheja ho.', 'Connect only if your partner sent you this link themselves.'), a.tr('Judo', 'Connect'))) return;
      return await a.acceptInvite(secret); // the home screen shows what follows
    }
    if (text.contains('humdono://p?')) {
      final ok = await context.sure(a.tr('Is partner se judein?', 'Connect with this partner?'), a.paired ? a.tr('Abhi wala jod toot jayega aur unki jaankari is phone se hat jayegi.', 'Your current connection will end and their information will be removed from this phone.') : a.tr('Sirf tab judo jab ye QR ya link aapke partner ne khud diya ho.', 'Connect only if your partner gave you this QR or link themselves.'), a.tr('Judo', 'Connect'));
      if (!ok) return;
    }
    final kind = await a.openLink(text);
    if (!context.mounted) return;
    if (kind == 'pair') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      context.go(const SharePage(fresh: true));
    } else {
      context.say(a.tr('${a.partner} ka naya update aa gaya.', 'New update from ${a.partner}.'));
    }
  } catch (e) {
    if (context.mounted) context.say(linkError(a, e));
  }
}

Future<void> pasteLink(BuildContext context) async {
  final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (context.mounted) await handleLink(context, t);
}

class PairPage extends StatefulWidget {
  const PairPage({super.key});
  @override
  State<PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<PairPage> {
  String? link;
  bool scan = false, busy = false;
  @override
  void initState() {
    super.initState();
    if (context.appNow.inviting) WidgetsBinding.instance.addPostFrameCallback((_) => _make().ignore());
  }

  /// With a server the link does everything. Without one, the two phones have
  /// to be side by side.
  Future<bool> _make({bool fresh = false}) async {
    final a = context.appNow;
    try {
      final l = a.server.on ? await a.inviteLink(fresh: fresh) : await a.pairingLink();
      if (mounted) setState(() => link = l);
      return true;
    } catch (e) {
      if (mounted) context.say(linkError(a, e));
      return false;
    }
  }

  Future<void> _share() async {
    final a = context.appNow;
    if (link == null && !await _make()) return;
    await SharePlus.instance.share(ShareParams(text: '${a.tr('${a.name.isEmpty ? 'Mere' : '${a.name} ke'} saath Humdono par judo. Is link ko dabao:', '${a.name.isEmpty ? 'I am' : '${a.name} is'} inviting you to connect on Humdono. Tap this link:')}\n$link'));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, on = a.server.on;
    Widget qr() => Center(child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: QrImageView(data: link!, size: 210, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF27306B)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF27306B)))));
    final others = [
      Rows([
        ListTile(leading: const Icon(Icons.qr_code_scanner), title: Text(a.tr('Unka QR scan karo', 'Scan their QR')), subtitle: Text(a.tr('Jab aap dono paas ho', 'When you are together')), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => scan = true)),
        ListTile(leading: const Icon(Icons.content_paste), title: Text(a.tr('Unka link paste karo', 'Paste their link')), subtitle: Text(a.tr('Agar dabane se link na khule', 'If tapping the link did not work')), trailing: const Icon(Icons.chevron_right), onTap: () => pasteLink(context)),
      ]),
    ];
    return SubPage(a.tr('${a.partner} ko jodo', 'Connect ${a.partner}'), [
      if (scan) ...[
        Text(a.tr('Camera partner ke phone ke QR par rakho.', 'Point the camera at the QR on your partner\'s phone.')),
        const SizedBox(height: 14),
        ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 340, child: MobileScanner(
          errorBuilder: (c, e) => Container(color: c.pal.soft, alignment: Alignment.center, padding: const EdgeInsets.all(24), child: Text(a.tr('Camera nahi khula. Phone ki settings me permission do, ya link se judo.', 'The camera did not open. Allow it in your phone settings, or connect with a link.'), textAlign: TextAlign.center)),
          onDetect: (c) async {
            final v = c.barcodes.firstOrNull?.rawValue;
            if (v == null || busy) return;
            busy = true;
            await handleLink(context, v);
            await Future<void>.delayed(const Duration(seconds: 2));
            busy = false;
          },
        ))),
        TextButton(onPressed: () => setState(() => scan = false), child: Text(a.tr('Wapas', 'Back'))),
      ] else if (link != null && on) ...[
        Text(a.tr('${a.partner} ke link kholne ka intezaar', 'Waiting for ${a.partner} to open the link'), style: context.text.titleLarge),
        const SizedBox(height: 6),
        Text(a.tr('App band kar sakte ho. Judte hi aapko bata denge.', 'You can close the app. We will tell you when they join.')),
        const SizedBox(height: 18),
        Doing(a.tr('Link bhejo', 'Send the link'), _share),
        const SizedBox(height: 22),
        Text(a.tr('Paas ho? Unse ye scan karwao, unke Humdono ya phone ke camera se.', 'Together? Let them scan this with Humdono or their phone camera.'), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        qr(),
        const SizedBox(height: 14),
        Text(a.tr('Ye link ek hi baar chalta hai. Partner ke alawa kisi ko mat bhejo.', 'This link works only once. Send it to nobody but your partner.'), textAlign: TextAlign.center, style: context.text.bodySmall),
        Center(child: TextButton(onPressed: () => _make(fresh: true), child: Text(a.tr('Naya link banao', 'Make a new link')))),
        ...others,
      ] else if (link != null) ...[
        qr(),
        const SizedBox(height: 14),
        Text(a.tr('${a.partner} apne Humdono app me “Unka QR scan karo” dabaye aur ise scan kare.', 'Ask ${a.partner} to tap “Scan their QR” in their Humdono app and scan this.'), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        Doing(a.tr('Unhone scan kar liya, aage badho', 'They have scanned it, continue'), () async {
          Navigator.pop(context);
          await context.go(const SharePage(fresh: true));
        }),
      ] else ...[
        const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Mark(size: 96))),
        if (on) ...[
          Text(a.tr('Ek link bhejo. Wo use dabayenge, aur aap dono jud jaoge. Door ho to bhi.', 'Send one link. They tap it, and you are connected. Even from far away.'), textAlign: TextAlign.center, style: context.text.bodyLarge),
          const SizedBox(height: 22),
          Doing(a.tr('${a.partner} ko link bhejo', 'Send ${a.partner} a link'), _share),
          const SizedBox(height: 10),
          Doing(a.tr('Paas hain, QR dikhao', 'We are together, show a QR'), quiet: true, () => _make()),
        ] else
          Doing(a.tr('Mera QR dikhao', 'Show my QR'), () => _make()),
        const SizedBox(height: 18),
        ...others,
        Text(a.tr('Judne ke baad message apne aap jaate hain, taala lag kar. Aapka cycle, mood ya kaam ka waqt tabhi dikhega jab aap chaho.', 'Once connected, messages go by themselves, locked. Your cycle, mood or work hours show only if you choose to.'), textAlign: TextAlign.center, style: context.text.bodySmall),
      ],
    ]);
  }
}

/// The moment both phones know each other.
class JoinedPage extends StatefulWidget {
  const JoinedPage({super.key});
  @override
  State<JoinedPage> createState() => _JoinedPageState();
}

class _JoinedPageState extends State<JoinedPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.appNow.paired) petals(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    if (!a.paired) return const PairPage();
    return SubPage('', [
      Padding(padding: const EdgeInsets.only(bottom: 20), child: ClipRRect(borderRadius: BorderRadius.circular(24), child: const AspectRatio(aspectRatio: 1.15, child: GiftScene('heart')))),
      Text(a.tr('Aap aur ${a.partner} jud gaye', 'You and ${a.partner} are connected'), textAlign: TextAlign.center, style: context.text.headlineMedium),
      const SizedBox(height: 22),
      Doing(a.tr('Pehla message bhejo', 'Send the first message'), () async {
        Navigator.of(context).popUntil((r) => r.isFirst);
        a.showChat();
      }),
      const SizedBox(height: 10),
      Doing(a.tr('Chuno ki unhe kya dikhe', 'Choose what they can see'), quiet: true, () async => context.go(const SharePage()).ignore()),
      const SizedBox(height: 22),
      Heading(a.tr('Message turant aane ke liye', 'So that messages arrive at once')),
      const SetupList(),
      const SafetyCode(),
    ]);
  }
}

class SafetyCode extends StatelessWidget {
  const SafetyCode({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app, code = a.map('pair')['code'] as String?;
    if (code == null) return const SizedBox.shrink();
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(Icons.verified_user_outlined, color: context.pal.him), const SizedBox(width: 10), Expanded(child: Text(a.tr('Suraksha number', 'Safety number'), style: context.text.titleMedium))]),
      const SizedBox(height: 4),
      Text(code, style: context.text.headlineMedium!.copyWith(letterSpacing: 2)),
      Text(a.tr('Dono phone par yahi number ho to beech me koi nahi hai. Phone par bol kar mila lo. Alag ho to jod hata kar dobara judo.', 'If both phones show this number, nobody is in between. Compare it over a call. If it differs, disconnect and connect again.'), style: context.text.bodySmall),
    ]));
  }
}

class SharePage extends StatelessWidget {
  final bool fresh;
  const SharePage({super.key, this.fresh = false});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    final keys = [for (final k in shareKeys) if (switch (k) { 'phase' || 'range' || 'history' || 'symptoms' => a.periodOn, 'preg' => a.due != null, 'need' => a.wife, 'day' => !a.wife, _ => true }) k];
    if (!a.paired) return const PairPage();
    return SubPage(fresh ? a.tr('Jud gaye! Kya dikhana hai?', 'Connected! What do you want to show?') : a.tr('Kya dikhana hai', 'What to show'), [
      Text(a.tr('Jo on karoge, sirf wahi ${a.partner} ko dikhega. Kabhi bhi band kar sakte ho.', '${a.partner} sees only what you turn on. You can turn it off any time.')),
      const SizedBox(height: 14),
      if (!keys.every(a.shares)) Doing(a.tr('Sab kuch dikhao', 'Show everything'), quiet: true, () async {
        if (await context.sure(a.tr('Sab dikhayein?', 'Show everything?'), a.tr('Neeche ki saari cheezein ${a.partner} ko dikhengi. Jo nahi dikhana, wo baad me band kar do.', '${a.partner} will see everything in the list below. You can turn off single things afterwards.'), a.tr('Dikhao', 'Show'))) await a.put({'share': {...a.map('share'), for (final k in keys) k: true}});
      }),
      const SizedBox(height: 12),
      Rows([for (final k in keys) SwitchListTile(title: Text(say(a, shareLabels)[k]!), subtitle: shareNotes[k] == null ? null : Text(say(a, shareNotes)[k]!), value: a.shares(k), onChanged: (v) => a.share(k, v))]),
      Text(a.tr('Band karne ka asar unke phone par agle update ke saath hoga.', 'Turning something off reaches their phone with your next update.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      if (a.server.on)
        Rows([
          SwitchListTile(
            title: Text(a.tr('Message apne aap bhejo', 'Send messages by themselves')),
            subtitle: Text(a.tr('Locked update hamare server se guzarta hai. Hum use padh nahi sakte, aur pahunchte hi wo mit jaata hai (ya 7 din me). ', 'Your locked update passes through our server. We cannot read it, and it is deleted as soon as it arrives (or after 7 days).')),
            value: a.setting('autoSync', false),
            onChanged: (v) async {
              if (v && !a.premium) return context.go(const PremiumPage()).ignore();
              await a.set('autoSync', v);
            },
          ),
          if (a.auto) SwitchListTile(
            title: Text(a.tr('Turant notification', 'Instant notifications')),
            subtitle: Text(a.tr('App band ho tab bhi. Google sirf phone ko jagata hai, message nahi dekhta. Band karoge to 15 minute ya zyada lag sakte hain.', 'Even when the app is closed. Google only wakes the phone and never sees the message. If off, it can take 15 minutes or more.')),
            value: a.setting('instant', true), onChanged: (v) => a.set('instant', v),
          ),
        ]),
      if (a.auto) const SetupList(),
      if (a.syncError == 'offline') Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.tr('Abhi server tak nahi pahunche. Internet aane par apne aap jayega.', 'Could not reach the server yet. It will go by itself when you are online.'))),
      if (a.syncError == 'premium') Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.tr('Premium khatam ho gaya hai. Update WhatsApp se bhej sakte ho.', 'Premium has ended. You can still send updates on WhatsApp.'))),
      if (!a.auto) ...[Doing(a.tr('Update abhi bhejo', 'Send update now'), () => sendUpdate(a)),
      const SizedBox(height: 10),
      Doing(a.tr('Unka update paste karo', 'Paste their update'), quiet: true, () => pasteLink(context))],
      const SafetyCode(),
      const SizedBox(height: 20),
      Center(child: TextButton(style: TextButton.styleFrom(foregroundColor: context.pal.bad), onPressed: () async {
        if (await context.sure(a.tr('Jod hata dein?', 'Disconnect?'), a.tr('Aap dono ko ek dusre ke naye update nahi milenge. Aapka apna data yahin rahega. Jo jaankari unke phone par pahunch chuki hai, wo auto-sync na ho to wahan rah sakti hai.', 'You will stop getting each other\'s updates. Your own data stays here. What already reached their phone may stay there if auto-sync is off.'), a.tr('Hatao', 'Remove'), danger: true)) {
          await a.unpair();
          if (context.mounted) Navigator.pop(context);
        }
      }, child: Text(a.tr('Partner se jod hatao', 'Disconnect partner')))),
    ]);
  }
}

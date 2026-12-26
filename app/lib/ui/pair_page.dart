import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import 'home.dart';
import 'kit.dart';
import 'labels.dart';
import 'premium_page.dart';

String linkError(AppState a, Object e) => switch (e is LinkProblem ? e.code : '') {
      'self' => a.tr('Ye aapka apna QR hai. Ise partner ke phone se scan karo.', 'This is your own QR. Scan it from your partner\'s phone.'),
      'old' => a.tr('Ye update purana hai ya pehle khul chuka hai.', 'This update is old or was already opened.'),
      'nopair' => a.tr('Pehle partner se judo, phir unka update khulega.', 'Connect with your partner first, then their update will open.'),
      _ => a.tr('Ye link nahi khula. Poora message copy hua hai? Nahi to partner se dobara bhejne ko kaho.', 'This link did not open. Did you copy the whole message? If not, ask your partner to send it again.'),
    };

/// Opens a scanned, pasted or tapped link. Joining a partner always asks
/// first, so a stray link cannot replace the partner someone already has.
Future<void> handleLink(BuildContext context, String text) async {
  final a = context.appNow;
  try {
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
  Future<void> _show() async {
    final l = await context.appNow.pairingLink();
    if (mounted) setState(() => link = l);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('${a.partner} ko jodo', 'Connect ${a.partner}'), [
      if (scan) ...[
        Text(a.tr('Partner ke phone par “Mera QR dikhao” dabao aur camera us par rakho.', 'On your partner\'s phone tap “Show my QR” and point the camera at it.')),
        const SizedBox(height: 14),
        ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 340, child: MobileScanner(
          errorBuilder: (c, e) => Container(color: c.pal.soft, alignment: Alignment.center, padding: const EdgeInsets.all(24), child: Text(a.tr('Camera nahi khula. Phone ki settings me permission do, ya neeche link se judo.', 'The camera did not open. Allow it in your phone settings, or connect with a link below.'), textAlign: TextAlign.center)),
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
      ] else if (link != null) ...[
        Center(child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: QrImageView(data: link!, size: 250, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF27306B)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF27306B))))),
        const SizedBox(height: 14),
        Text(a.tr('${a.partner} apne Humdono app me “Unka QR scan karo” dabaye aur ise scan kare.', 'Ask ${a.partner} to tap “Scan their QR” in their Humdono app and scan this.'), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        Doing(a.tr('Unhone scan kar liya, aage badho', 'They have scanned it, continue'), () async {
          Navigator.pop(context);
          await context.go(const SharePage(fresh: true));
        }),
        const SizedBox(height: 10),
        Doing(a.tr('Door ho? Link WhatsApp par bhejo', 'Far apart? Send a link on WhatsApp'), quiet: true, () => SharePlus.instance.share(ShareParams(text: '${a.tr('Humdono app me “Partner ka link paste karo” dabao aur ye poora message daalo:', 'In the Humdono app tap “Paste partner\'s link” and paste this whole message:')}\n$link'))),
        const SizedBox(height: 8),
        Text(a.tr('Ye link chaabi jaisa hai. Partner ke alawa kisi ko mat bhejo.', 'This link is like a key. Send it to nobody but your partner.'), style: context.text.bodySmall),
      ] else ...[
        Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Mark(size: 96))),
        Text(a.tr('Dono phone me Humdono ho. Ek QR dikhaye, doosra scan kare. Internet nahi chahiye.', 'Both phones need Humdono. One shows a QR, the other scans it. No internet needed.'), textAlign: TextAlign.center, style: context.text.bodyLarge),
        const SizedBox(height: 22),
        Doing(a.tr('Mera QR dikhao', 'Show my QR'), _show),
        const SizedBox(height: 10),
        Doing(a.tr('Unka QR scan karo', 'Scan their QR'), quiet: true, () async => setState(() => scan = true)),
        Center(child: TextButton(onPressed: () => pasteLink(context), child: Text(a.tr('Partner ka link paste karo', 'Paste partner\'s link')))),
        const SizedBox(height: 10),
        Text(a.tr('Judne se kuch bhi apne aap share nahi hota. Agle page par aap chunoge.', 'Connecting shares nothing by itself. You choose on the next page.'), textAlign: TextAlign.center, style: context.text.bodySmall),
      ],
    ]);
  }
}

class SharePage extends StatelessWidget {
  final bool fresh;
  const SharePage({super.key, this.fresh = false});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    final keys = [for (final k in shareKeys) if (switch (k) { 'phase' || 'range' || 'symptoms' => a.periodOn, 'preg' => a.due != null, 'need' => a.wife, 'day' => !a.wife, _ => true }) k];
    if (!a.paired) return const PairPage();
    return SubPage(fresh ? a.tr('Jud gaye! Kya dikhana hai?', 'Connected! What do you want to show?') : a.tr('Kya dikhana hai', 'What to show'), [
      Text(a.tr('Jo on karoge, sirf wahi ${a.partner} ko dikhega. Kabhi bhi band kar sakte ho.', '${a.partner} sees only what you turn on. You can turn it off any time.')),
      const SizedBox(height: 14),
      Rows([for (final k in keys) SwitchListTile(title: Text(say(a, shareLabels)[k]!), subtitle: shareNotes[k] == null ? null : Text(say(a, shareNotes)[k]!), value: a.shares(k), onChanged: (v) => a.share(k, v))]),
      Text(a.tr('Band karne ka asar unke phone par agle update ke saath hoga.', 'Turning something off reaches their phone with your next update.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      if (a.server.on)
        Rows([
          SwitchListTile(
            title: Text(a.tr('Apne aap bhejo (premium)', 'Send by itself (premium)')),
            subtitle: Text(a.tr('Locked update hamare server se guzarta hai. Hum use padh nahi sakte, aur pahunchte hi wo mit jaata hai (ya 7 din me). App band ho tab bhi naye update ki soochna aati hai.', 'Your locked update passes through our server. We cannot read it, and it is deleted as soon as it arrives (or after 7 days). You also get told about new updates when the app is closed.')),
            value: a.setting('autoSync', false),
            onChanged: (v) async {
              if (v && !a.premium) return context.go(const PremiumPage()).ignore();
              await a.set('autoSync', v);
            },
          ),
        ]),
      if (a.syncError == 'offline') Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.tr('Abhi server tak nahi pahunche. Internet aane par apne aap jayega.', 'Could not reach the server yet. It will go by itself when you are online.'))),
      if (a.syncError == 'premium') Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.tr('Premium khatam ho gaya hai. Update WhatsApp se bhej sakte ho.', 'Premium has ended. You can still send updates on WhatsApp.'))),
      Doing(a.tr('Update abhi bhejo', 'Send update now'), () => sendUpdate(a)),
      const SizedBox(height: 10),
      Doing(a.tr('Unka update paste karo', 'Paste their update'), quiet: true, () => pasteLink(context)),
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

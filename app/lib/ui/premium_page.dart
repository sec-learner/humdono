import 'package:material_ui/material_ui.dart';
import '../core/dates.dart';
import '../services/server.dart';
import 'kit.dart';

String serverError(BuildContext context, ServerError e) => e.offline ? context.appNow.tr('Internet nahi mila. Thodi der baad koshish karo.', 'No internet. Try again in a while.') : (e.message.isEmpty ? context.appNow.tr('Server me dikkat hai. Thodi der baad koshish karo.', 'The server has a problem. Try again in a while.') : e.message);

class PremiumPage extends StatefulWidget {
  const PremiumPage({super.key});
  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  final c = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    final has = a.premiumUntil > a.clockNow().millisecondsSinceEpoch;
    final feats = [
      if (a.server.on) a.tr('Locked cloud backup, naye phone par wapas', 'Locked cloud backup, ready for a new phone'),
      if (a.server.on) a.tr('Update apne aap partner tak', 'Updates reach your partner by themselves'),
      a.tr('Date aur gift planner', 'Date and gift planner'),
      a.tr('Mahine ka hisaab aur app ke rang', 'Your month in review, and app colours'),
      a.tr('Doctor ke liye PDF report', 'PDF report for your doctor'),
      a.tr('Poore guides: job stress, pregnancy, naye maa-baap', 'Full guides: job stress, pregnancy, new parents'),
    ];
    return SubPage('Premium', [
      Text(a.content.premiumOpen ? a.tr('Abhi sab kuch free hai', 'Everything is free right now') : has ? a.tr('Premium chalu hai', 'Premium is on') : a.tr('Ek payment, dono ke liye', 'One payment, for both of you'), style: context.text.headlineMedium),
      const SizedBox(height: 6),
      if (a.content.premiumOpen)
        Text(a.tr('Testing chal rahi hai, isliye premium ki cheezein sabke liye khuli hain.', 'We are still testing, so premium is open to everyone.'))
      else if (has)
        Text(a.tr('${shortDate(dayOf(DateTime.fromMillisecondsSinceEpoch(a.premiumUntil)))} tak, aap dono ke liye.', 'Until ${shortDate(dayOf(DateTime.fromMillisecondsSinceEpoch(a.premiumUntil)))}, for both of you.'))
      else
        Text(a.tr('₹${a.content.priceMonth} mahina ya ₹${a.content.priceYear} saal. Play Store se payment jald aayega. Abhi code se chalu kar sakte ho.', '₹${a.content.priceMonth} a month or ₹${a.content.priceYear} a year. Play Store payment is coming soon. For now you can use a code.')),
      const SizedBox(height: 16),
      Rows([for (final f in feats) ListTile(leading: Icon(Icons.check, color: context.pal.him), title: Text(f))]),
      Text(a.tr('Period log, reminders, partner se judna, roz ka kaam aur phone me backup hamesha free rahenge.', 'Period log, reminders, connecting with your partner, the daily idea and backup on your phone will always be free.'), style: context.text.bodySmall),
      if (a.server.on && !has) ...[
        const SizedBox(height: 18),
        TextField(controller: c, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: a.tr('Premium code', 'Premium code'))),
        const SizedBox(height: 10),
        Doing(a.tr('Code chalao', 'Use code'), () async {
          try {
            await a.redeem(c.text);
          } on ServerError catch (e) {
            if (context.mounted) context.say(serverError(context, e));
          }
        }),
      ],
    ]);
  }
}

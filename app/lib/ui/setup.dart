import 'package:material_ui/material_ui.dart';
import '../services/watch.dart';
import 'kit.dart';

/// What the phone still needs to allow so that messages arrive on time.
/// Looks again every time the owner comes back from the phone's settings.
abstract class _Setup<T extends StatefulWidget> extends State<T> with WidgetsBindingObserver {
  bool notes = true, battery = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (!mounted) return;
    final n = await context.appNow.notify.allowed(), b = await Watch.batteryFree();
    if (mounted && (n != notes || b != battery)) {
      setState(() {
        notes = n;
        battery = b;
      });
    }
  }

  Future<void> askNotes() async {
    final a = context.appNow;
    if (!await a.notify.ask() && mounted) context.say(a.tr('Phone ki Settings > Apps > Humdono > Notifications se on karo.', 'Turn it on in phone Settings > Apps > Humdono > Notifications.'));
    await check();
  }
}

/// One line over the chat, only while something is missing.
class SetupStrip extends StatefulWidget {
  const SetupStrip({super.key});
  @override
  State<SetupStrip> createState() => _SetupStripState();
}

class _SetupStripState extends _Setup<SetupStrip> {
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    if (notes && battery || a.setting('skipSetup', false)) return const SizedBox.shrink();
    return Container(
      color: context.pal.soft, padding: const EdgeInsets.fromLTRB(16, 4, 0, 4),
      child: Row(children: [
        Expanded(child: Text(!notes ? a.tr('Notification band hain. Naya message aane par pata nahi chalega.', 'Notifications are off. You will not hear about new messages.') : a.tr('Battery saver message rok sakta hai.', 'Battery saver may hold messages back.'))),
        TextButton(onPressed: () => notes ? Watch.askBattery() : askNotes(), child: Text(a.tr('Theek karo', 'Fix'))),
        IconButton(tooltip: a.tr('Chhupao', 'Hide'), onPressed: () => a.set('skipSetup', true), icon: const Icon(Icons.close, size: 20)),
      ]),
    );
  }
}

/// The same as a short checklist, right after connecting and in settings.
class SetupList extends StatefulWidget {
  const SetupList({super.key});
  @override
  State<SetupList> createState() => _SetupListState();
}

class _SetupListState extends _Setup<SetupList> {
  @override
  Widget build(BuildContext context) {
    final a = context.app, p = context.pal;
    ListTile step(bool ok, String t, String why, VoidCallback f) => ListTile(
          leading: Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, color: ok ? p.him : p.mut), title: Text(t), subtitle: ok ? null : Text(why),
          trailing: ok ? null : const Icon(Icons.chevron_right), onTap: ok ? null : f,
        );
    return Rows([
      step(notes, a.tr('Notification on karo', 'Turn on notifications'), a.tr('Warna naye message ka pata nahi chalega', 'Otherwise you will not hear about new messages'), askNotes),
      step(battery, a.tr('Battery ki rok hatao', 'Allow it to run in the background'), a.tr('Warna phone so jaane par message der se aate hain', 'Otherwise messages come late while the phone sleeps'), Watch.askBattery),
      ListTile(leading: Icon(Icons.info_outline, color: p.mut), title: Text(a.tr('Xiaomi, Vivo, Oppo, Realme?', 'Xiaomi, Vivo, Oppo or Realme?')), subtitle: Text(a.tr('Phone Settings > Apps > Humdono me Autostart bhi on karo.', 'Also turn on Autostart in phone Settings > Apps > Humdono.'))),
    ]);
  }
}

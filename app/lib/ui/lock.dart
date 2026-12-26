import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/crypto.dart';
import 'kit.dart';

const _secure = MethodChannel('humdono/secure');
Future<void> setSecure(bool on) async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) await _secure.invokeMethod('set', on);
}

/// Covers the whole app until the PIN or fingerprint is given, at start and
/// after 30 seconds in the background.
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late bool locked;
  DateTime? left;
  String pin = '';
  bool wrong = false, asking = false;
  AppState get a => context.appNow;
  bool get on => a.map('lock').isNotEmpty;
  @override
  void initState() {
    super.initState();
    locked = on;
    a.covered.value = locked;
    WidgetsBinding.instance.addObserver(this);
    setSecure(on).ignore();
    if (locked) WidgetsBinding.instance.addPostFrameCallback((_) => _finger());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) left = DateTime.now();
    if (s == AppLifecycleState.resumed && on && !locked && left != null && DateTime.now().difference(left!).inSeconds >= 30) {
      setState(() => locked = true);
      a.covered.value = true;
      _finger();
    }
  }

  Future<void> _finger() async {
    if (kIsWeb || asking || a.map('lock')['bio'] != true) return;
    asking = true;
    try {
      final ok = await LocalAuthentication().authenticate(localizedReason: a.tr('Humdono kholne ke liye', 'To open Humdono'), biometricOnly: true, persistAcrossBackgrounding: true);
      if (ok && mounted) {
        setState(() => locked = false);
        a.covered.value = false;
      }
    } catch (_) {/* the PIN is always there */} finally {
      asking = false;
    }
  }

  Future<void> _key(String k) async {
    if (pin.length >= 4) return;
    setState(() {
      wrong = false;
      pin += k;
    });
    if (pin.length < 4) return;
    final l = a.map('lock'), fails = l['fails'] as int? ?? 0, until = l['until'] as int? ?? 0, now = DateTime.now().millisecondsSinceEpoch;
    if (now < until) {
      context.say(a.tr('${((until - now) / 1000).ceil()} second ruko.', 'Wait ${((until - now) / 1000).ceil()} seconds.'));
      setState(() => pin = '');
      return;
    }
    final ok = await hashPin(pin, l['salt']) == l['hash'];
    await a.put({'lock': {...l, 'fails': ok ? 0 : fails + 1, 'until': ok || fails < 4 ? 0 : now + 30000 * (fails - 3)}});
    if (mounted) {
      setState(() {
        pin = '';
        wrong = !ok;
        locked = !ok;
      });
      a.covered.value = locked;
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return Stack(children: [
      ExcludeSemantics(excluding: locked, child: Offstage(offstage: locked, child: widget.child)),
      if (locked)
        // The lock sits above the navigator, so tooltips need their own overlay.
        Overlay.wrap(child: Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(child: Column(children: [
          const Mark(size: 64),
          const SizedBox(height: 20),
          Text(wrong ? a.tr('PIN galat hai', 'Wrong PIN') : a.tr('PIN daalo', 'Enter PIN'), style: context.text.titleLarge),
          const SizedBox(height: 14),
          Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 4; i++) Container(margin: const EdgeInsets.all(7), width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: i < pin.length ? context.pal.ink : context.pal.line))]),
          const SizedBox(height: 14),
          for (final row in ['123', '456', '789', 'f0x'])
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (final k in row.split(''))
                SizedBox(width: 88, height: 68, child: switch (k) {
                  'f' => a.map('lock')['bio'] == true ? IconButton(tooltip: a.tr('Fingerprint', 'Fingerprint'), onPressed: _finger, icon: const Icon(Icons.fingerprint, size: 30)) : null,
                  'x' => IconButton(tooltip: a.tr('Mitao', 'Delete'), onPressed: () => setState(() => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1)), icon: const Icon(Icons.backspace_outlined)),
                  _ => TextButton(onPressed: () => _key(k), child: Text(k, style: context.text.headlineMedium)),
                }),
            ]),
        ])))))),
    ]);
  }
}

class PinSheet extends StatefulWidget {
  const PinSheet({super.key});
  @override
  State<PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<PinSheet> {
  final p1 = TextEditingController(), p2 = TextEditingController();
  @override
  void dispose() {
    p1.dispose();
    p2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    Widget f(TextEditingController c, String l) => TextField(controller: c, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: l));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.tr('4 number ka PIN', '4 digit PIN'), style: context.text.titleLarge),
      const SizedBox(height: 12),
      f(p1, 'PIN'), f(p2, a.tr('Dobara likho', 'Type it again')),
      Text(a.tr('PIN bhool gaye to app dobara install karke backup se data lana padega.', 'If you forget the PIN, you will have to reinstall the app and restore a backup.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      ListenableBuilder(listenable: Listenable.merge([p1, p2]), builder: (c, _) => Doing(a.tr('Lock lagao', 'Set lock'), p1.text.length == 4 && p1.text == p2.text ? () async {
        final salt = b64u(randomBytes(16));
        await a.put({'lock': {'salt': salt, 'hash': await hashPin(p1.text, salt), 'bio': false}});
        await setSecure(true);
        if (c.mounted) Navigator.pop(c);
      } : null)),
    ]);
  }
}

import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'app_state.dart';
import 'services/notify.dart';
import 'services/server.dart';
import 'services/store_native.dart' if (dart.library.js_interop) 'services/store_web.dart';
import 'ui/home.dart';
import 'ui/kit.dart';
import 'ui/lock.dart';
import 'ui/onboarding.dart';
import 'ui/pair_page.dart';
import 'ui/wish_page.dart' show PhotoCredit;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The phone's own photo picker: the app sees only what is chosen.
  if (ImagePickerPlatform.instance case final ImagePickerAndroid p) p.useAndroidPhotoPicker = true;
  await PhotoCredit.load();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['Noto Color Emoji'], 'The GIF stickers show emoji from Noto Color Emoji, Copyright Google Inc., SIL Open Font License 1.1.');
    yield LicenseEntryWithLineBreaks(const ['emojibase'], await rootBundle.loadString('assets/emojibase-LICENSE.txt'));
    for (final f in ['Mukta', 'Baloo2']) {
      yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
    }
  });
  final notify = Notify();
  final app = AppState(store: await openStore(), notify: notify, server: Server(serverUrl), build: int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 1);
  await app.load(await rootBundle.loadString('assets/content.json'));
  notify.onTap = app.tapped;
  runApp(AppScope(app: app, child: const HumdonoApp()));
  try {
    await notify.init();
  } catch (e) {
    notify.failed = true;
    debugPrint('notifications unavailable: $e');
  }
  await app.reschedule();
}

class HumdonoApp extends StatefulWidget {
  const HumdonoApp({super.key});
  @override
  State<HumdonoApp> createState() => _HumdonoAppState();
}

class _HumdonoAppState extends State<HumdonoApp> {
  final nav = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      AppLinks().uriLinkStream.listen((u) {
        // A link that starts the app can arrive before the first screen exists.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = nav.currentContext;
          if (c == null || !c.mounted) return;
          // Somebody new often arrives by their partner's link. Keep it until
          // the app is set up; the home screen picks it up from there.
          c.appNow.onboarded ? handleLink(c, u.toString()) : c.appNow.put({'link': {'x': u.toString()}});
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, tone = a.premium ? a.setting('tone', 'neel') : 'neel';
    return MaterialApp(
      title: 'Humdono', debugShowCheckedModeBanner: false, navigatorKey: nav,
      theme: themeOf(Brightness.light, tone), darkTheme: themeOf(Brightness.dark, tone),
      themeMode: switch (a.setting('look', 'auto')) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
      builder: (c, child) => LockGate(child: child!),
      home: a.build < a.content.minBuild ? const _Update() : a.onboarded ? const Home() : const Onboarding(),
    );
  }
}

class _Update extends StatelessWidget {
  const _Update();
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(context.app.tr('Ye version purana ho gaya hai. humdono.equzex.com se naya version purane ke upar hi install karo. Aapka data waisa hi rahega.', 'This version is too old. Get the new one from humdono.equzex.com and install it over this one. Your data will stay as it is.'), textAlign: TextAlign.center, style: context.text.titleLarge)))));
}

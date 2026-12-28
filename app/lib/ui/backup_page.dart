import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import '../services/files.dart';
import '../services/server.dart';
import '../app_state.dart';
import 'kit.dart';
import 'premium_page.dart';
import 'settings_page.dart' show badEmail;

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final pw = TextEditingController(), pw2 = TextEditingController();
  bool local = false;
  @override
  void dispose() {
    pw.dispose();
    pw2.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final a = context.appNow;
    if (pw.text.length < 8) return context.say(a.tr('Password kam se kam 8 akshar ka rakho.', 'Use at least 8 characters.'));
    if (pw.text != pw2.text) return context.say(a.tr('Dono password alag hain.', 'The two passwords don\'t match.'));
    final code = await a.makeVault(pw.text);
    pw.clear();
    pw2.clear();
    if (mounted) await context.go(RecoveryPage(code));
  }

  Future<void> _online(Future<void> Function() f, String ok) async {
    try {
      await f();
      if (mounted) context.say(ok);
    } on ServerError catch (e) {
      if (mounted) context.say(serverError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, cloud = a.map('cloud'), last = a.map('ui')['backup'] as int?;
    return SubPage(a.tr('Backup', 'Backup'), [
      if (a.server.on) ...[
        if (a.loginEmail.isNotEmpty)
          Rows([
            ListTile(leading: const Icon(Icons.verified_user_outlined), title: Text(a.loginEmail), subtitle: Text(a.tr('Naye phone par isi email aur password se login karo.', 'Log in with this email and your password on a new phone.'))),
            ListTile(title: Text(a.tr('Email, password ya recovery code badlo', 'Change email, password or recovery code')), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(const MakeLoginPage())),
          ])
        else
          Panel(color: context.pal.soft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.tr('Email aur password se login banao', 'Make a login with email and password'), style: context.text.titleLarge),
            const SizedBox(height: 6),
            Text(a.tr('Phone kho jaye ya badle, to login karte hi chat aur photo wapas. Koi Backup ID yaad nahi rakhni.', 'If you lose or change your phone, log in and your chats and photos come back. No Backup ID to remember.')),
            const SizedBox(height: 12),
            Doing(a.tr('Login banao', 'Make a login'), () async => context.go(const MakeLoginPage()).ignore()),
          ])),
        const SizedBox(height: 14),
      ],
      if (!a.hasVault && a.server.on && !local)
        Center(child: TextButton(onPressed: () => setState(() => local = true), child: Text(a.tr('Bina login, sirf phone par backup', 'Back up on this phone only, without a login'))))
      else if (!a.hasVault) ...[
        Text(a.tr('Phone kho jaye to chat, photo aur baaki sab bhi chala jaata hai. Ek password banao, isse backup lock hoga.', 'If you lose your phone, your chats, photos and everything else go with it. Set a password and your backup will be locked with it.')),
        const SizedBox(height: 14),
        TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: a.tr('Backup password', 'Backup password'))),
        const SizedBox(height: 10),
        TextField(controller: pw2, obscureText: true, decoration: InputDecoration(labelText: a.tr('Dobara likho', 'Type it again'))),
        const SizedBox(height: 14),
        Doing(a.tr('Backup chalu karo', 'Turn on backup'), _create),
      ] else ...[
        Text(last == null ? a.tr('Abhi tak koi backup nahi bana.', 'No backup yet.') : a.tr('Pichhla backup: ${shortDate(last)}', 'Last backup: ${shortDate(last)}')),
        const SizedBox(height: 14),
        Text(a.tr('Isme sab hai: ${a.allLove.length} message, ${a.album.length} photo, aur baaki saara data. Purane message apne aap kabhi nahi mitte.', 'It holds everything: ${a.allLove.length} messages, ${a.album.length} photos and all your other data. Old messages are never deleted by themselves.')),
        const SizedBox(height: 14),
        Doing(a.tr('Phone me backup save karo', 'Save a backup on this phone'), () async {
          final String? uri;
          try {
            uri = await Files.passing<String?>(fileName(a), (path) async {
              await a.writeBackup(path);
              return Files.can ? await Files.saveAs(path) : (await FilePicker.saveFile(fileName: fileName(a), bytes: await XFile(path).readAsBytes()))?.toString();
            });
          } catch (_) {
            if (context.mounted) context.say(a.tr('Save nahi ho paaya. Phone me jagah dekho.', 'It could not be saved. Check the free space on your phone.'));
            return;
          }
          if (uri != null && context.mounted) context.say(a.tr('Backup save ho gaya. Ise Google Drive ya kisi aur phone me bhi rakh lo.', 'Backup saved. Keep a copy in Google Drive or on another phone too.'));
        }),
        if (Files.can) ...[
          const SizedBox(height: 14),
          Rows([SwitchListTile(
            title: Text(a.tr('Har hafte apne aap', 'Every week by itself')),
            subtitle: Text(a.setting('folderErr', false) ? a.tr('Folder me save nahi hua. Dobara chuno.', 'Saving to the folder failed. Choose it again.') : a.tr('Ek folder chuno, naya backup wahin rakha jayega', 'Choose a folder once, and new backups are kept there')),
            value: a.setting('folder', '').isNotEmpty,
            onChanged: (v) async {
              final uri = v ? await Files.folder().catchError((_) => null) : '';
              if (uri == null) return;
              await a.put({'settings': {...a.map('settings'), 'folder': uri, 'folderErr': false, 'folderAt': 0}});
              if (v) {
                await folderBackup(a, force: true);
                if (context.mounted && !a.setting('folderErr', false)) context.say(a.tr('Pehla backup folder me rakh diya.', 'The first backup is in the folder.'));
              }
            },
          )]),
        ],
        if (a.server.on) ...[
          Heading(a.tr('Cloud backup (premium)', 'Cloud backup (premium)')),
          Rows([
            SwitchListTile(
              title: Text(a.tr('Roz apne aap backup', 'Back up daily by itself')),
              subtitle: Text(a.tr('Chat aur photo bhi. Phone par hi lock hokar jaata hai, hum nahi khol sakte.', 'Chats and photos too. Locked on your phone first, so we cannot open it.')),
              value: a.setting('autoBackup', false),
              onChanged: (v) async {
                if (v && !a.premium) return context.go(const PremiumPage()).ignore();
                await a.set('autoBackup', v);
                if (v) await _online(a.cloudBackup, a.tr('Cloud backup ho gaya.', 'Cloud backup done.'));
              },
            ),
            if (cloud['at'] != null || cloud['err'] != null) ListTile(
              leading: Icon(cloud['err'] == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined),
              title: Text(cloud['err'] == 'full' ? a.tr('Photo ki jagah bhar gayi. Message sab safe hain.', 'No room for more photos. All messages are safe.') : cloud['err'] == '402' ? a.tr('Premium khatam, naya backup nahi ja raha', 'Premium has ended, so new backups are not going up') : cloud['err'] != null ? a.tr('Pichhla backup nahi ja paaya', 'The last backup did not go through') : a.tr('Server par safe hai', 'Safe on the server')),
              subtitle: cloud['at'] == null ? null : Text(a.tr('Pichhla: ${_when(cloud['at'])}', 'Last: ${_when(cloud['at'])}')),
              trailing: IconButton(tooltip: a.tr('Abhi backup karo', 'Back up now'), icon: const Icon(Icons.sync), onPressed: () => _online(a.cloudBackup, a.tr('Cloud backup ho gaya.', 'Cloud backup done.'))),
            ),
            if (cloud.isNotEmpty) ...[
              if (a.loginEmail.isEmpty) ListTile(title: Text(groupCode(cloud['id'])), subtitle: Text(a.tr('Backup ID. Naye phone par iski zaroorat hogi, likh lo.', 'Backup ID. You will need this on a new phone, so write it down.')), trailing: const Icon(Icons.copy), onTap: () => Clipboard.setData(ClipboardData(text: groupCode(cloud['id'])))),
              ListTile(title: Text(a.tr('Cloud backup mitao', 'Delete cloud backup'), style: TextStyle(color: context.pal.bad)), onTap: () async {
                if (await context.sure(a.tr('Cloud backup mita dein?', 'Delete the cloud backup?'), a.loginEmail.isEmpty ? a.tr('Server se turant mit jayega. Phone ka data waisa hi rahega.', 'It is removed from the server right away. Data on this phone stays.') : a.tr('Backup aur aapka login dono server se turant mit jayenge. Phone ka data waisa hi rahega.', 'The backup and your login are both removed from the server right away. Data on this phone stays.'), a.tr('Mitao', 'Delete'), danger: true)) await _online(a.cloudDelete, a.tr('Mita diya.', 'Deleted.'));
              }),
            ],
          ]),
        ],
        if (a.loginEmail.isEmpty) Center(child: TextButton(onPressed: () async {
          if (!await context.sure(a.tr('Naya password banayein?', 'Set a new password?'), a.tr('Purani backup files purane password se hi khulengi.', 'Older backup files will still need the old password.'), a.tr('Haan', 'Yes'))) return;
          await a.put({'vault': null});
          if (mounted) setState(() => local = true);
        }, child: Text(a.tr('Password ya recovery code badlo', 'Change password or recovery code')))),
      ],
      const SizedBox(height: 10),
      Doing(a.server.on ? a.tr('Login karke wapas lao', 'Log in and restore') : a.tr('Backup wapas lao', 'Restore a backup'), quiet: true, () async => context.go(a.server.on ? const LoginPage() : const RestorePage()).ignore()),
    ]);
  }
}

String _when(int at) {
  final t = DateTime.fromMillisecondsSinceEpoch(at);
  return '${shortDate(dayOf(t))}, ${clock(t.hour * 60 + t.minute)}';
}

String fileName(AppState a) => 'humdono-${dateOf(a.today).toIso8601String().substring(0, 10)}.backup';

/// Once a week into the folder the person chose. The last two are kept.
Future<void> folderBackup(AppState a, {bool force = false}) async {
  final tree = a.setting('folder', '');
  if (tree.isEmpty || !a.hasVault || !Files.can || (!force && a.today - a.setting('folderAt', 0) < 7)) return;
  try {
    final had = List<String>.from(a.map('settings')['folderHas'] ?? const []);
    final uri = await Files.passing(fileName(a), (path) async {
      await a.writeBackup(path);
      return Files.intoFolder(tree, path, old: had.skip(1).toList());
    });
    await a.put({'settings': {...a.map('settings'), 'folderHas': [uri, ...had.take(1)], 'folderAt': a.today, 'folderErr': false}});
  } catch (_) {
    await a.set('folderErr', true);
  }
}

/// Email and password, the same for a first login and for a change.
class MakeLoginPage extends StatefulWidget {
  const MakeLoginPage({super.key});
  @override
  State<MakeLoginPage> createState() => _MakeLoginPageState();
}

class _MakeLoginPageState extends State<MakeLoginPage> {
  late final mail = TextEditingController(text: context.appNow.loginEmail.isNotEmpty ? context.appNow.loginEmail : context.appNow.email);
  final pw = TextEditingController(), pw2 = TextEditingController();
  late bool help = context.appNow.loginEmail.isEmpty || context.appNow.email.isNotEmpty;
  @override
  void dispose() {
    mail.dispose();
    pw.dispose();
    pw2.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final a = context.appNow, m = mail.text.trim();
    if (!AppState.goodEmail(m)) return context.say(badEmail(a));
    if (pw.text.length < 8) return context.say(a.tr('Password kam se kam 8 akshar ka rakho.', 'Use at least 8 characters.'));
    if (pw.text != pw2.text) return context.say(a.tr('Dono password alag hain.', 'The two passwords don\'t match.'));
    if (!a.premium) return context.go(const PremiumPage()).ignore();
    try {
      final code = await a.makeLogin(m, pw.text);
      if (help && a.email != m) await a.setEmail(m, later: true).then((_) => a.greet());
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RecoveryPage(code)));
    } on ServerError catch (e) {
      if (mounted) context.say(e.status == 409 ? a.tr('Is email se login pehle se hai. Usi se login karo, ya doosra email do.', 'This email already has a login. Log in with it, or use another email.') : serverError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, change = a.loginEmail.isNotEmpty;
    return SubPage(change ? a.tr('Login badlo', 'Change login') : a.tr('Login banao', 'Make a login'), [
      Text(change
          ? a.tr('Naya password daalo. Naya recovery code bhi milega, purana band ho jayega.', 'Enter a new password. You also get a new recovery code, and the old one stops working.')
          : a.tr('Chat aur photo phone par hi lock hokar roz server par save honge. Password hum tak nahi aata, isliye hum unhe khol nahi sakte.', 'Your chats and photos are saved to the server every day, locked on your phone first. We never receive your password, so we cannot open them.')),
      const SizedBox(height: 16),
      AutofillGroup(child: Column(children: [
        TextField(controller: mail, keyboardType: TextInputType.emailAddress, autocorrect: false, autofillHints: const [AutofillHints.email], decoration: InputDecoration(labelText: a.tr('Email', 'Email'))),
        const SizedBox(height: 10),
        TextField(controller: pw, obscureText: true, autofillHints: const [AutofillHints.newPassword], decoration: InputDecoration(labelText: a.tr('Password (8 ya zyada akshar)', 'Password (8 or more characters)'))),
        const SizedBox(height: 10),
        TextField(controller: pw2, obscureText: true, decoration: InputDecoration(labelText: a.tr('Dobara likho', 'Type it again'))),
      ])),
      CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: help, onChanged: (v) => setState(() => help = v!), title: Text(a.tr('Dikkat aane par team meri madad kar sake', 'Let the team help me if something goes wrong')), subtitle: Text(a.tr('Unhe email, app version, phone ka model aur aakhri baar kab khola dikhega. Chat ya photo kabhi nahi.', 'They see your email, app version, phone model and when you last opened the app. Never chats or photos.'))),
      const SizedBox(height: 14),
      Doing(change ? a.tr('Badlo', 'Change') : a.tr('Login banao', 'Make a login'), _make),
      const SizedBox(height: 10),
      Text(a.tr('Aapka partner apna alag login banayega.', 'Your partner makes their own login.'), style: context.text.bodySmall),
    ]);
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final mail = TextEditingController(), secret = TextEditingController();
  @override
  void dispose() {
    mail.dispose();
    secret.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final a = context.appNow, m = mail.text.trim();
    if (secret.text.isEmpty) return context.say(a.tr('Password ya recovery code daalo.', 'Enter your password or recovery code.'));
    if (m.isEmpty ? cleanCode(secret.text).length != 20 : !AppState.goodEmail(m)) return context.say(badEmail(a));
    if (a.onboarded && !await _replace(context)) return;
    try {
      await a.login(m, secret.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on WrongPassword {
      if (mounted) context.say(a.tr('Email, password ya recovery code galat hai.', 'Wrong email, password or recovery code.'));
    } on ServerError catch (e) {
      if (mounted) context.say(e.status == 404 ? a.tr('Login sahi hai, par server par backup nahi mila.', 'The login is right, but there is no backup on the server.') : serverError(context, e));
    } catch (_) {
      if (mounted) context.say(a.tr('Backup khul nahi paaya. Dobara koshish karo.', 'The backup could not be opened. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('Login karo', 'Log in'), [
      Text(a.tr('Login karte hi chat, photo aur baaki sab wapas aa jayega.', 'Log in and your chats, photos and everything else come back.')),
      const SizedBox(height: 16),
      AutofillGroup(child: Column(children: [
        TextField(controller: mail, keyboardType: TextInputType.emailAddress, autocorrect: false, autofillHints: const [AutofillHints.email], decoration: InputDecoration(labelText: a.tr('Email', 'Email'))),
        const SizedBox(height: 10),
        TextField(controller: secret, obscureText: true, autofillHints: const [AutofillHints.password], decoration: InputDecoration(labelText: a.tr('Password ya recovery code', 'Password or recovery code'))),
      ])),
      const SizedBox(height: 16),
      Doing(a.tr('Login karo', 'Log in'), _login),
      const SizedBox(height: 14),
      Text(a.tr('Password bhool gaye? Uski jagah recovery code daalo. Tab email ki bhi zaroorat nahi.', 'Forgot your password? Enter your recovery code instead. Then you do not need the email either.'), style: context.text.bodySmall),
      Center(child: TextButton(onPressed: () => context.go(const RestorePage()), child: Text(a.tr('Mere paas backup file ya Backup ID hai', 'I have a backup file or Backup ID')))),
    ]);
  }
}

Future<bool> _replace(BuildContext context) {
  final a = context.appNow;
  return context.sure(a.tr('Is phone ka data badal dein?', 'Replace the data on this phone?'), a.tr('Abhi is phone par jo hai wo hat kar backup wala aa jayega.', 'What is on this phone now will be replaced by the backup.'), a.tr('Badlo', 'Replace'), danger: true);
}

class RecoveryPage extends StatefulWidget {
  final String code;
  const RecoveryPage(this.code, {super.key});
  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  bool wrote = false;
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return PopScope(
      canPop: wrote,
      child: SubPage(a.tr('Recovery code', 'Recovery code'), [
        Text(a.tr('Ise kaagaz par likh lo. Ye sirf ek baar dikhta hai.', 'Write this on paper. It is shown only once.'), style: context.text.titleLarge),
        const SizedBox(height: 16),
        Panel(color: context.pal.soft, child: SelectableText(groupCode(widget.code), textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1.5))),
        Text(a.tr('Password bhool gaye to isi code se backup khulega. Dono kho gaye to backup koi nahi khol sakta, hum bhi nahi.', 'If you forget your password, this code opens the backup. If you lose both, nobody can open it, not even us.')),
        if (a.loginEmail.isEmpty && a.map('cloud')['id'] != null) ...[
          const SizedBox(height: 14),
          Text(a.tr('Naye phone par server se wapas laane ke liye ye Backup ID bhi likho:', 'To restore from the server on a new phone, also write down this Backup ID:')),
          SelectableText(groupCode(a.map('cloud')['id']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        ],
        CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: wrote, onChanged: (v) => setState(() => wrote = v!), title: Text(a.tr('Maine likh liya', 'I have written it down'))),
        Doing(a.tr('Aage', 'Next'), wrote ? () async => Navigator.pop(context) : null),
      ]),
    );
  }
}

class RestorePage extends StatefulWidget {
  const RestorePage({super.key});
  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  final secret = TextEditingController(), id = TextEditingController();
  String? file;
  @override
  void dispose() {
    secret.dispose();
    id.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final a = context.appNow;
    try {
      final f = file, cloud = f == null && a.server.on && id.text.trim().isNotEmpty;
      if (f == null && !cloud) {
        if (mounted) context.say(a.tr('Pehle backup file chuno.', 'Choose the backup file first.'));
        return;
      }
      if (!mounted) return;
      if (a.onboarded && !await _replace(context)) return;
      cloud ? await a.restoreCloud(cleanCode(id.text), secret.text) : await a.readBackup(f!, secret.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ServerError catch (e) {
      if (mounted) context.say(serverError(context, e));
    } on WrongPassword {
      if (mounted) context.say(a.tr('Password ya recovery code galat hai.', 'Wrong password or recovery code.'));
    } catch (_) {
      if (mounted) context.say(a.tr('Ye Humdono ki backup file nahi hai, ya kharab ho gayi hai.', 'This is not a Humdono backup file, or it is damaged.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app;
    return SubPage(a.tr('Backup wapas lao', 'Restore a backup'), [
      Doing(file == null ? a.tr('Backup file chuno', 'Choose backup file') : a.tr('File chun li. Doosri chuno?', 'File chosen. Pick another?'), quiet: true, () async {
        final f = await FilePicker.pickFile();
        if (f == null) return;
        setState(() => file = (f as XFile).path);
      }),
      if (a.server.on) ...[
        const SizedBox(height: 12),
        TextField(controller: id, enabled: file == null, decoration: InputDecoration(labelText: a.tr('Ya cloud Backup ID', 'Or cloud Backup ID'))),
      ],
      const SizedBox(height: 12),
      TextField(controller: secret, obscureText: true, decoration: InputDecoration(labelText: a.tr('Password ya recovery code', 'Password or recovery code'))),
      const SizedBox(height: 16),
      Doing(a.tr('Wapas lao', 'Restore'), _restore),
    ]);
  }
}

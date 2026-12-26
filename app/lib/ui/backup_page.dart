import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../core/crypto.dart';
import '../core/dates.dart';
import '../services/server.dart';
import 'kit.dart';
import 'premium_page.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final pw = TextEditingController(), pw2 = TextEditingController();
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
      if (!a.hasVault) ...[
        Text(a.tr('Phone kho jaye to data bhi chala jaata hai. Ek password banao, isse backup lock hoga.', 'If you lose your phone, you lose your data. Set a password and your backup will be locked with it.')),
        const SizedBox(height: 14),
        TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: a.tr('Backup password', 'Backup password'))),
        const SizedBox(height: 10),
        TextField(controller: pw2, obscureText: true, decoration: InputDecoration(labelText: a.tr('Dobara likho', 'Type it again'))),
        const SizedBox(height: 14),
        Doing(a.tr('Backup chalu karo', 'Turn on backup'), _create),
      ] else ...[
        Text(last == null ? a.tr('Abhi tak koi backup nahi bana.', 'No backup yet.') : a.tr('Pichhla backup: ${shortDate(last)}', 'Last backup: ${shortDate(last)}')),
        const SizedBox(height: 14),
        Doing(a.tr('File me backup save karo', 'Save backup to a file'), () async {
          final uri = await FilePicker.saveFile(fileName: 'humdono-${dateOf(a.today).toIso8601String().substring(0, 10)}.backup', bytes: await a.backupFile());
          if (uri != null && context.mounted) context.say(a.tr('Backup save ho gaya. Ise Google Drive ya kisi aur phone me bhi rakh lo.', 'Backup saved. Keep a copy in Google Drive or on another phone too.'));
        }),
        if (a.server.on) ...[
          Heading(a.tr('Cloud backup (premium)', 'Cloud backup (premium)')),
          Rows([
            SwitchListTile(
              title: Text(a.tr('Roz apne aap backup', 'Back up daily by itself')),
              subtitle: Text(a.tr('Phone par hi lock hokar jaata hai', 'Locked on your phone before it leaves')),
              value: a.setting('autoBackup', false),
              onChanged: (v) async {
                if (v && !a.premium) return context.go(const PremiumPage()).ignore();
                await a.set('autoBackup', v);
                if (v) await _online(a.cloudBackup, a.tr('Cloud backup ho gaya.', 'Cloud backup done.'));
              },
            ),
            if (cloud.isNotEmpty) ...[
              ListTile(title: Text(groupCode(cloud['id'])), subtitle: Text(a.tr('Backup ID. Naye phone par iski zaroorat hogi, likh lo.', 'Backup ID. You will need this on a new phone, so write it down.')), trailing: const Icon(Icons.copy), onTap: () => Clipboard.setData(ClipboardData(text: groupCode(cloud['id'])))),
              ListTile(title: Text(a.tr('Cloud backup mitao', 'Delete cloud backup'), style: TextStyle(color: context.pal.bad)), onTap: () async {
                if (await context.sure(a.tr('Cloud backup mita dein?', 'Delete the cloud backup?'), a.tr('Server se turant mit jayega. Phone ka data waisa hi rahega.', 'It is removed from the server right away. Data on this phone stays.'), a.tr('Mitao', 'Delete'), danger: true)) await _online(a.cloudDelete, a.tr('Mita diya.', 'Deleted.'));
              }),
            ],
          ]),
        ],
        Center(child: TextButton(onPressed: () async {
          if (!await context.sure(a.tr('Naya password banayein?', 'Set a new password?'), a.tr('Purani backup files purane password se hi khulengi.', 'Older backup files will still need the old password.'), a.tr('Haan', 'Yes'))) return;
          await a.put({'vault': null});
        }, child: Text(a.tr('Password ya recovery code badlo', 'Change password or recovery code')))),
      ],
      const SizedBox(height: 10),
      Doing(a.tr('Backup wapas lao', 'Restore a backup'), quiet: true, () async => context.go(const RestorePage()).ignore()),
    ]);
  }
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
  Uint8List? file;
  @override
  void dispose() {
    secret.dispose();
    id.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final a = context.appNow;
    try {
      var f = file;
      if (f == null && a.server.on && id.text.trim().isNotEmpty) f = await a.server.getBackup(cleanCode(id.text));
      if (f == null) {
        if (mounted) context.say(a.tr('Pehle backup file chuno.', 'Choose the backup file first.'));
        return;
      }
      if (!mounted) return;
      if (a.onboarded && !await context.sure(a.tr('Is phone ka data badal dein?', 'Replace the data on this phone?'), a.tr('Abhi is phone par jo hai wo hat kar backup wala aa jayega.', 'What is on this phone now will be replaced by the backup.'), a.tr('Badlo', 'Replace'), danger: true)) return;
      await a.restore(f, secret.text);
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
        final b = await (f as XFile).readAsBytes();
        setState(() => file = b);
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

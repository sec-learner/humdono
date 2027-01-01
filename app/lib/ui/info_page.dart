import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'kit.dart';
import 'labels.dart';

class InfoPage extends StatefulWidget {
  const InfoPage({super.key});
  @override
  State<InfoPage> createState() => _InfoPageState();
}

class _InfoPageState extends State<InfoPage> {
  late final f = {for (final k in infoFields.keys) k: TextEditingController(text: context.appNow.formOf('info')[k] ?? '')};
  late final app = context.appNow;
  Map<String, dynamic> get _filled => {for (final e in f.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()};
  @override
  void initState() {
    super.initState();
    f;
    app;
  }

  @override
  void dispose() {
    app.leaveForm('info', {for (final e in f.entries) e.key: e.value.text.trim()});
    for (final c in f.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, l = say(a, infoFields), theirs = (a.peer['info'] as Map?)?.cast<String, dynamic>();
    return SubPage(a.tr('Zaroori jaankari', 'Important info'), [
      Text(a.tr('Hospital me ye cheezein yaad nahi aati. Yahan likh do, phone par locked rehti hain.', 'These are hard to remember in a hospital. Write them here. They stay locked on your phone.')),
      if (theirs != null) ...[
        Heading(a.tr('${a.partner} ki jaankari', '${a.partner}\'s info'), sub: a.tr('Tap karke copy karo', 'Tap to copy')),
        Rows([for (final k in infoFields.keys) if ((theirs[k] as String? ?? '').isNotEmpty) ListTile(title: Text(theirs[k]), subtitle: Text(l[k]!), trailing: const Icon(Icons.copy, size: 20), onTap: () {
          Clipboard.setData(ClipboardData(text: theirs[k]));
          context.say(a.tr('Copy ho gaya.', 'Copied.'));
        })]),
      ],
      Heading(a.tr('Meri jaankari', 'My info')),
      for (final k in infoFields.keys) TextField(controller: f[k], maxLength: 100, decoration: InputDecoration(labelText: l[k])),
      if (a.paired) Rows([SwitchListTile(title: Text(a.tr('${a.partner} ko dikhao', 'Show ${a.partner}')), value: a.shares('info'), onChanged: (v) => a.share('info', v))]),
      Doing(a.tr('Save karo', 'Save'), () async {
        final v = _filled;
        await a.put({'info': v.isEmpty ? null : v});
        a.leaveForm('info', v);
        if (context.mounted) context.say(a.tr('Save ho gaya.', 'Saved.'));
      }),
    ]);
  }
}

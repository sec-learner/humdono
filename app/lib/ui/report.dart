import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/cycle.dart';
import '../core/dates.dart';
import 'kit.dart';
import 'labels.dart';
import 'premium_page.dart';

/// In English, because that is what most doctors' notes are kept in.
/// Private notes are left out.
Future<Uint8List> buildReport(AppState a) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Mukta-Regular.ttf')), bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Mukta-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: bold));
  String day(int x) => '${dateOf(x).day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][dateOf(x).month - 1]} ${dateOf(x).year}';
  final ps = a.periods, since = a.today - 365, gaps = cycleGaps(ps);
  final counts = <String, int>{};
  for (final e in a.dayLogs.where((e) => e.key >= since)) {
    for (final s in e.value['sym'] as List? ?? const []) {
      counts[s] = (counts[s] ?? 0) + 1;
    }
  }
  final top = counts.entries.toList()..sort((x, y) => y.value - x.value);
  doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, build: (_) => [
    pw.Text('Cycle report', style: pw.TextStyle(font: bold, fontSize: 24)),
    pw.Text('Made on ${day(a.today)}. Self-reported by the user in the Humdono app. Not a diagnosis.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
    pw.SizedBox(height: 16),
    pw.Text(gaps.isEmpty ? 'Not enough entries for an average yet.' : 'Cycle length: average ${(gaps.reduce((x, y) => x + y) / gaps.length).toStringAsFixed(1)} days, shortest ${gaps.reduce((x, y) => x < y ? x : y)}, longest ${gaps.reduce((x, y) => x > y ? x : y)} (${gaps.length} cycles between 15 and 60 days)'),
    pw.SizedBox(height: 16),
    pw.TableHelper.fromTextArray(headerStyle: pw.TextStyle(font: bold), cellAlignment: pw.Alignment.centerLeft, headers: ['Period started', 'Ended', 'Bleeding days', 'Days since previous start'], data: [
      for (var i = 0; i < ps.length && i < 24; i++) [day(ps[i].start), ps[i].end == null ? 'not logged' : day(ps[i].end!), ps[i].end == null ? '-' : '${ps[i].end! - ps[i].start + 1}', i + 1 < ps.length ? '${ps[i].start - ps[i + 1].start}' : '-'],
    ]),
    if (top.isNotEmpty) ...[
      pw.SizedBox(height: 16),
      pw.Text('Symptoms logged in the last 12 months', style: pw.TextStyle(font: bold, fontSize: 14)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(headerStyle: pw.TextStyle(font: bold), cellAlignment: pw.Alignment.centerLeft, headers: ['Symptom', 'Days logged'], data: [for (final e in top) [symptomsEn[e.key] ?? e.key, '${e.value}']]),
    ],
  ]));
  return doc.save();
}

class ReportPage extends StatelessWidget {
  const ReportPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app;
    if (!a.premium) return const PremiumPage();
    return SubPage(a.tr('Doctor report', 'Doctor report'), [
      Text(a.tr('Ek PDF banegi jisme period ki dates, cycle ki lambai aur symptoms ki ginti hogi. Niji notes isme nahi hote. Report English me hoti hai.', 'This makes a PDF with period dates, cycle lengths and symptom counts. Private notes are never included. The report is in English.')),
      const SizedBox(height: 8),
      Text(a.tr('PDF locked nahi hoti. Sirf use bhejo jise dikhana ho.', 'The PDF is not locked. Send it only to someone you want to see it.'), style: context.text.bodySmall),
      const SizedBox(height: 20),
      Doing(a.tr('PDF banao', 'Make PDF'), () async {
        final bytes = await buildReport(a);
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/pdf')], fileNameOverrides: ['cycle-report.pdf']));
      }),
    ]);
  }
}

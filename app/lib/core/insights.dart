import 'cycle.dart';

/// How often each symptom was logged in the days around a period. Only plain
/// counts of what the user wrote; nothing here is a diagnosis.
class Insights {
  final int cycles; // period starts that had any log near them
  final Map<String, int> before, during; // symptom -> number of periods
  const Insights(this.cycles, this.before, this.during);
}

Insights insights(List<Period> periods, Map<int, List<String>> symptoms) {
  final before = <String, int>{}, during = <String, int>{};
  var seen = 0;
  void tally(Map<String, int> m, int from, int to) {
    final s = {for (var d = from; d <= to; d++) ...?symptoms[d]};
    for (final x in s) {
      m[x] = (m[x] ?? 0) + 1;
    }
  }

  for (final p in periods) {
    final end = p.end ?? p.start + 4;
    if (!symptoms.entries.any((e) => e.value.isNotEmpty && e.key >= p.start - 5 && e.key <= end)) continue;
    seen++;
    tally(before, p.start - 5, p.start - 1);
    tally(during, p.start, end);
  }
  return Insights(seen, before, during);
}

/// Pregnancy week by the usual 40 week count back from the due date.
({int week, int day, int left}) pregnancy(int due, int today) {
  final n = (280 - (due - today)).clamp(0, 300);
  return (week: n ~/ 7, day: n % 7, left: due - today);
}

import 'dart:math';

class Period {
  final int start;
  final int? end;
  const Period(this.start, [this.end]);
  Map<String, dynamic> toJson() => {'s': start, if (end != null) 'e': end};
  factory Period.fromJson(Map j) => Period(j['s'] as int, j['e'] as int?);
}

/// An estimate, always a 3 to 5 day range and never a single date.
/// Phases are described only by how the days may feel. Fertility is
/// deliberately never computed, so nobody can lean on this as contraception.
class CycleInfo {
  final int lastStart, from, to, length, day;
  final String? phase; // period | light | open | slow, null when overdue
  final bool sure, late, bleeding;
  const CycleInfo({required this.lastStart, required this.from, required this.to, required this.length, required this.day, required this.phase, required this.sure, required this.late, required this.bleeding});
}

List<int> cycleGaps(List<Period> periods) {
  final s = periods.map((p) => p.start).toList()..sort();
  return [for (var i = 1; i < s.length; i++) s[i] - s[i - 1]].where((g) => g >= 15 && g <= 60).toList();
}

int _median(List<int> v) {
  final s = [...v]..sort();
  return s.length.isOdd ? s[s.length ~/ 2] : ((s[s.length ~/ 2 - 1] + s[s.length ~/ 2]) / 2).round();
}

CycleInfo? cycleInfo(List<Period> periods, int today, {int usualLength = 28}) {
  final past = periods.where((p) => p.start <= today).toList()..sort((a, b) => a.start - b.start);
  if (past.isEmpty) return null;
  final all = cycleGaps(past);
  final gaps = all.sublist(max(0, all.length - 6));
  final length = gaps.isEmpty ? usualLength : _median(gaps);
  final spread = gaps.isEmpty ? 99 : gaps.reduce(max) - gaps.reduce(min);
  final half = gaps.length >= 3 && spread <= 3 ? 1 : 2;
  final last = past.last, next = last.start + length;
  final lens = past.where((p) => p.end != null).map((p) => p.end! - p.start + 1).where((n) => n >= 1 && n <= 12).toList();
  final bleedEnd = last.end ?? last.start + (lens.isEmpty ? 5 : _median(lens)) - 1;
  final from = next - half, to = next + half, bleeding = today <= bleedEnd, late = today > to && !bleeding;
  final phase = late
      ? null
      : bleeding
          ? 'period'
          : today >= from - 5
              ? 'slow'
              : today >= next - 17
                  ? 'open'
                  : 'light';
  return CycleInfo(lastStart: last.start, from: from, to: to, length: length, day: today - last.start + 1, phase: phase, sure: gaps.length >= 3 && spread <= 7, late: late, bleeding: bleeding);
}

/// Why a start date cannot be logged, or null when it is fine.
String? periodClash(List<Period> periods, int start, int today) {
  if (start > today) return 'future';
  if (periods.any((p) => (p.start - start).abs() < 10)) return 'near';
  return null;
}

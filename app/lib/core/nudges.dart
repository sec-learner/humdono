import 'content.dart';
import 'dates.dart';

class PlannedNudge {
  final int day;
  final String id, title, body;
  const PlannedNudge(this.day, this.id, this.title, this.body);
}

String fillText(String s, {required String partner, required String name, required int count, required int week}) =>
    s.replaceAll('{partner}', partner).replaceAll('{name}', name).replaceAll('{count}', '$count').replaceAll('{week}', '$week');

/// Which days get a reminder if the app is not opened again, as
/// (days from today, trigger). Opening the app throws the plan away and makes
/// a new one. The gaps widen on purpose: someone who has stopped answering is
/// asked less often, not more, and after day 30 the app goes quiet.
List<(int, String)> nudgeLadder(int everyDays) => everyDays == 1
    ? const [(1, 'daily'), (2, 'daily'), (3, 'miss'), (5, 'miss'), (8, 'comeback'), (14, 'comeback'), (30, 'comeback')]
    : const [(2, 'daily'), (4, 'miss'), (8, 'comeback'), (14, 'comeback'), (30, 'comeback')];

Nudge? pickNudge(List<Nudge> all, String trigger, String mode, int day, {List<String> used = const [], int count = 0}) {
  final fit = all.where((n) => n.trigger == trigger && forMode(n.mode, mode) && (count > 0 || !'${n.title.hg}${n.body.hg}${n.title.hi}${n.body.hi}'.contains('{count}'))).toList();
  if (fit.isEmpty) return null;
  // Least recently used first; ones not seen lately are shuffled by the day.
  int age(Nudge n) => used.lastIndexOf(n.id);
  fit.sort((a, b) => age(a) != age(b) ? age(a) - age(b) : mix('$day|${a.id}') - mix('$day|${b.id}'));
  return fit.first;
}

List<PlannedNudge> planNudges({
  required List<Nudge> nudges, required String mode, required int today, required bool timeLeftToday, required bool doneToday,
  required int everyDays, required String partner, required String name, required int count, required int week, required bool hindi,
  List<String> recent = const [],
}) {
  final out = <PlannedNudge>[];
  final used = [...recent];
  void add(int day, String trigger) {
    final t = trigger == 'daily' && weekdayOf(day) == DateTime.monday ? 'fresh_start' : trigger;
    final n = pickNudge(nudges, t, mode, day, used: used, count: count) ?? pickNudge(nudges, trigger, mode, day, used: used, count: count);
    if (n == null) return;
    used.add(n.id);
    String f(Tx t) => fillText(t.get(hindi), partner: partner, name: name, count: count, week: week);
    out.add(PlannedNudge(day, n.id, f(n.title), f(n.body)));
  }
  if (timeLeftToday && !doneToday && (everyDays == 1 || today.isEven)) add(today, 'daily');
  for (final (gap, trigger) in nudgeLadder(everyDays)) {
    add(today + gap, trigger);
  }
  return out;
}

const milestones = [3, 7, 21, 50, 100, 200, 365];

/// The one in-app popup to show now, or null. At most one per day.
String? popupTrigger({required int today, required int? lastOpen, required int? lastPopup, required bool newThanks, required int count, required int shownMilestone, required bool doneYesterday, required bool hadTaskYesterday, required int week, bool newMonth = false}) {
  if (newThanks) return 'popup_thanks';
  if (milestones.any((m) => m <= count && m > shownMilestone)) return 'popup_milestone';
  if (lastPopup == today) return null;
  if (newMonth) return 'popup_month';
  if (lastOpen != null && today - lastOpen >= 3) return 'popup_welcome';
  if (weekdayOf(today) == DateTime.sunday && week > 0) return 'popup_week';
  if (hadTaskYesterday && !doneYesterday) return 'popup_missed';
  return null;
}

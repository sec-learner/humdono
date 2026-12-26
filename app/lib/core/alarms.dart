import 'content.dart' show mix;
import 'dates.dart';

enum Repeat { none, daily, weekly, yearly, monthly }

class Alarm {
  final int id;
  final String title, body, payload;
  final DateTime at; // phone's local wall clock
  final Repeat repeat;
  Alarm(String key, this.at, this.title, this.body, {this.repeat = Repeat.none, this.payload = ''}) : id = mix(key);
}

DateTime atTime(int day, int minutes) {
  final d = dateOf(day);
  return DateTime(d.year, d.month, d.day, minutes ~/ 60, minutes % 60);
}

/// Next time [month]/[dom] comes round, on or after [today]. 29 Feb falls on
/// 28 Feb in other years.
int nextYearly(int today, int month, int dom) {
  for (var y = dateOf(today).year;; y++) {
    final last = DateTime.utc(y, month + 1, 0).day;
    final d = DateTime.utc(y, month, dom > last ? last : dom).millisecondsSinceEpoch ~/ 86400000;
    if (d >= today) return d;
  }
}

int nextMonthly(int today, int dom) {
  var d = dateOf(today);
  final c = dom > 28 ? 28 : dom;
  if (d.day > c) d = DateTime.utc(d.year, d.month + 1, 1);
  return DateTime.utc(d.year, d.month, c).millisecondsSinceEpoch ~/ 86400000;
}

const privateTypes = {'medicine', 'checkup'};
const dateTypes = {'birthday', 'anniversary'};

/// Everything one saved reminder needs scheduled.
List<Alarm> reminderAlarms(Map r, DateTime now, {required bool hidePrivate, required bool en}) {
  if (r['on'] != true) return const [];
  String tr(String a, String b) => en ? b : a;
  final today = dayOf(now), id = r['id'], t = r['t'] as int, title = r['title'] as String;
  final hide = hidePrivate && privateTypes.contains(r['type']);
  final head = hide ? tr('Ek care reminder hai', 'You have a care reminder') : title;
  final body = hide ? tr('App khol kar dekho.', 'Open the app to see it.') : tr('Yaad dilane ke liye.', 'A little reminder.');
  Alarm mk(String k, DateTime at, Repeat rep, [String? b]) => Alarm('r|$id|$k', at, head, b ?? body, repeat: rep, payload: 'reminder');
  int from(int day) => atTime(day, t).isAfter(now) ? day : day + 1;
  if (dateTypes.contains(r['type'])) {
    final d = dateOf(r['day'] as int);
    return [
      for (final (gap, text) in [(7, tr('7 din baaki. Kuch soch lo.', '7 days to go. Think of something.')), (1, tr('Kal hai. Tayyari ho gayi?', 'It\'s tomorrow. All set?')), (0, tr('Aaj hai!', 'It\'s today!'))])
        () {
          var day = nextYearly(today, d.month, d.day) - gap;
          if (!atTime(day, t).isAfter(now)) day = nextYearly(day + gap + 1, d.month, d.day) - gap;
          return mk('d$gap', atTime(day, t), Repeat.yearly, text);
        }(),
    ];
  }
  switch (r['rep']) {
    case 'daily':
      return [mk('x', atTime(from(today), t), Repeat.daily)];
    case 'weekly':
      return [
        for (final w in List<int>.from(r['wds'])) mk('w$w', atTime(nextWeekday(from(today), w), t), Repeat.weekly),
      ];
    case 'monthly':
      return [mk('x', atTime(nextMonthly(from(today), dateOf(r['day'] as int).day), t), Repeat.monthly)];
    default:
      final at = atTime(r['day'] as int, t);
      return at.isAfter(now) ? [mk('x', at, Repeat.none)] : const [];
  }
}

/// Whether a saved reminder falls on [day]. Used for today's medicine ticks.
bool dueOn(Map r, int day) {
  if (r['on'] != true || dateTypes.contains(r['type'])) return false;
  return switch (r['rep']) {
    'daily' => true,
    'weekly' => (r['wds'] as List).contains(weekdayOf(day)),
    'monthly' => nextMonthly(day, dateOf(r['day'] as int).day) == day,
    _ => r['day'] == day,
  };
}

int nextWeekday(int from, int weekday) => from + (weekday - weekdayOf(from)) % 7;

/// "Time to leave" alarms, one per working weekday. A day marked as off is
/// skipped by starting that weekday a week later.
List<Alarm> leaveAlarms(Map work, DateTime now, {required String key, required String title, required String body}) {
  final off = List<int>.from(work['off'] ?? const []);
  final t = (work['leave'] as int) - (work['before'] as int? ?? 15);
  if (t < 0) return const [];
  return [
    for (final w in List<int>.from(work['days']))
      () {
        var day = nextWeekday(atTime(dayOf(now), t).isAfter(now) ? dayOf(now) : dayOf(now) + 1, w);
        while (off.contains(day)) {
          day += 7;
        }
        return Alarm('$key|$w', atTime(day, t), title, body, repeat: Repeat.weekly, payload: 'reminder');
      }(),
  ];
}

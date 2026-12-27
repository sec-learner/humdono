/// A calendar day as whole days since 1970. Plain ints cannot drift with time
/// zones or daylight saving the way DateTime arithmetic can.
int dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
DateTime dateOf(int day) => DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);
int weekdayOf(int day) => dateOf(day).weekday;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _wEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _wHg = ['Som', 'Mangal', 'Budh', 'Guru', 'Shukra', 'Shani', 'Ravi'];
String shortDate(int day) => '${dateOf(day).day} ${_months[dateOf(day).month - 1]}';
String weekdayName(int wd, bool en) => (en ? _wEn : _wHg)[wd - 1];
String rangeText(int a, int b, bool en) =>
    '${dateOf(a).month == dateOf(b).month ? dateOf(a).day : shortDate(a)} ${en ? 'to' : 'se'} ${shortDate(b)}';
/// The space cannot break, so that "2:05" and "am" stay on one line.
String clock(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return '${h % 12 == 0 ? 12 : h % 12}:${m.toString().padLeft(2, '0')}\u00a0${h < 12 ? 'am' : 'pm'}';
}

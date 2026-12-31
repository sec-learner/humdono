class Tx {
  final String hg, hi;
  const Tx(this.hg, this.hi);
  factory Tx.of(dynamic j) => Tx(j['hg'] as String, j['hi'] as String);
  String get(bool hindi) => hindi ? hi : hg;
}

class CareTask {
  final String id, mode;
  final List<String> when;
  final int minutes;
  final Tx title, why;
  CareTask(Map j) : id = j['id'], mode = j['mode'], when = List<String>.from(j['when']), minutes = j['minutes'], title = Tx.of(j['title']), why = Tx.of(j['why']);
}

class Nudge {
  final String id, trigger, mode;
  final Tx title, body;
  Nudge(Map j) : id = j['id'], trigger = j['trigger'], mode = j['mode'], title = Tx.of(j['title']), body = Tx.of(j['body']);
}

class Lesson {
  final String id, mode;
  final int order;
  final bool premium;
  final Tx title, body;
  Lesson(Map j) : id = j['id'], mode = j['mode'], order = j['order'], premium = j['premium'], title = Tx.of(j['title']), body = Tx.of(j['body']);
}

class PhaseText {
  final Tx name, her, him;
  PhaseText(Map j) : name = Tx.of(j['name']), her = Tx.of(j['her']), him = Tx.of(j['him']);
}

class Question {
  final String id;
  final Tx text;
  Question(Map j) : id = j['id'], text = Tx.of(j['text']);
}

class Idea {
  final String id, kind, cost, place;
  final Tx title, body;
  Idea(Map j) : id = j['id'], kind = j['kind'], cost = j['cost'], place = j['place'], title = Tx.of(j['title']), body = Tx.of(j['body']);
}

class Festival {
  final String id;
  final DateTime date;
  final bool yearly;
  final Tx title, body;
  /// The dates of later years, for days that go by the moon or the sun.
  final List<DateTime> more;
  final String group, emoji, look;
  /// [big] ones remind everybody. [moon] ones may turn out a day off.
  final bool big, moon;
  final List<Tx> wishes, tips;
  Festival(Map j)
      : id = j['id'], date = DateTime.parse('${j['date']}T00:00:00Z'), yearly = j['yearly'], title = Tx.of(j['title']), body = Tx.of(j['body']),
        more = [for (final m in RegExp(r'\d{4}-\d\d-\d\d').allMatches('${j['dates'] ?? ''}')) DateTime.parse('${m[0]}T00:00:00Z')],
        group = j['group'] ?? 'desh', emoji = j['emoji'] ?? '🎉', look = j['look'] ?? 'rang', big = j['big'] ?? true, moon = j['moon'] ?? false,
        wishes = _lines(j['wish']), tips = _lines(j['tips']);
  static List<Tx> _lines(dynamic j) {
    List<String> cut(String k) => [for (final s in '${(j as Map?)?[k] ?? ''}'.split('\n')) if (s.trim().isNotEmpty) s.trim()];
    final hg = cut('hg'), hi = cut('hi');
    return [for (var i = 0; i < hg.length && i < hi.length; i++) Tx(hg[i], hi[i])];
  }
}

class LoveLine {
  final String id, mood;
  final Tx text;
  LoveLine(Map j) : id = j['id'], mood = j['mood'], text = Tx.of(j['text']);
}

/// A dish to ask for, or something to bring home.
class Wish {
  final String id, type, group, emoji, photo;
  final Tx name;
  Wish(Map j) : id = j['id'], type = j['type'], group = j['group'], emoji = j['emoji'], photo = j['photo'], name = Tx.of(j['name']);
}

/// Only poets whose copyright has ended; the admin panel refuses others.
class Shayari {
  final String id, mood;
  final Tx text, meaning, poet, source;
  final int died;
  Shayari(Map j) : id = j['id'], mood = j['mood'], text = Tx.of(j['text']), meaning = Tx.of(j['meaning']), poet = Tx.of(j['poet']), source = Tx.of(j['source']), died = j['died'];
}

/// Two answers to a light question; both partners pick one.
class Pair2 {
  final String id, group;
  final Tx text, a, b;
  Pair2(Map j) : id = j['id'], group = j['group'] ?? 'pasand', text = Tx.of(j['text']), a = Tx.of(j['a']), b = Tx.of(j['b']);
}

class AppPage {
  final Tx title, body;
  AppPage(Map j) : title = Tx.of(j['title']), body = Tx.of(j['body']);
}

/// The content the admin panel publishes. Parsing throws on anything odd, and
/// the caller then keeps the last good copy.
class Content {
  final int version, priceMonth, priceYear, minBuild;
  final bool premiumOpen;
  final Tx? announcement;
  final List<CareTask> tasks;
  final List<Nudge> nudges;
  final List<Lesson> lessons;
  final List<Question> questions; // same order on both phones
  final List<Idea> ideas;
  final List<Festival> events;
  final List<LoveLine> love;
  final List<Shayari> shayari;
  final List<Wish> wishes;
  List<Pair2> games;
  final Map<String, PhaseText> phases;
  final Map<String, AppPage> pages;
  Content(Map j)
      : version = j['version'],
        premiumOpen = j['config']['premiumOpen'],
        priceMonth = j['config']['priceMonth'],
        priceYear = j['config']['priceYear'],
        minBuild = j['config']['minBuild'],
        announcement = j['config']['announcement']['on'] == true ? Tx.of(j['config']['announcement']['text']) : null,
        tasks = [for (final x in j['task']) CareTask(x)],
        nudges = [for (final x in j['nudge']) Nudge(x)],
        lessons = [for (final x in j['lesson']) Lesson(x)]..sort((a, b) => a.order - b.order),
        questions = [for (final x in j['question'] ?? const []) Question(x)]..sort((a, b) => mix(a.id) != mix(b.id) ? mix(a.id) - mix(b.id) : a.id.compareTo(b.id)),
        ideas = [for (final x in j['idea'] ?? const []) Idea(x)],
        events = [for (final x in j['event'] ?? const []) Festival(x)],
        love = [for (final x in j['love'] ?? const []) LoveLine(x)],
        shayari = [for (final x in j['shayari'] ?? const []) Shayari(x)],
        wishes = [for (final x in j['wish'] ?? const []) Wish(x)],
        games = [for (final x in j['game'] ?? const []) Pair2(x)],
        phases = {for (final x in j['phase']) x['id'] as String: PhaseText(x)},
        pages = {for (final x in j['page']) x['id'] as String: AppPage(x)} {
    if (tasks.isEmpty || nudges.isEmpty || !['period', 'light', 'open', 'slow'].every(phases.containsKey) || !pages.containsKey('privacy')) {
      throw const FormatException('incomplete content');
    }
  }

  /// The day alone picks the question, so both partners see the same one.
  Question? questionFor(int day) => questions.isEmpty ? null : questions[day % questions.length];
}

bool forMode(String itemMode, String mode) => itemMode == 'both' || itemMode == mode;

/// Stable across app restarts and Dart versions, unlike Object.hash.
int mix(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  h ^= h >> 13;
  return (h * 0x5bd1e995) & 0x7fffffff;
}

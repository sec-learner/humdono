import 'content.dart';

/// Tags that describe the partner's day, e.g. {'need:chai', 'phase:slow', 'work'}.
/// Something the partner asked for outranks something they reported, which
/// outranks what the calendar suggests.
int _match(CareTask t, Set<String> tags) {
  var best = t.when.contains('any') ? 0 : -1;
  for (final w in t.when) {
    if (!tags.contains(w)) continue;
    final s = w.startsWith('need:') ? 6 : w.startsWith('day:') ? 4 : 2;
    if (s > best) best = s;
  }
  return best;
}

/// Every task that fits today, best first. The same day gives the same order,
/// so the card does not change each time the app is opened.
List<CareTask> rankTasks(List<CareTask> all, String mode, Set<String> tags, int day, {Set<String> recent = const {}, bool easy = false}) {
  final scored = <(double, CareTask)>[];
  for (final t in all) {
    if (!forMode(t.mode, mode)) continue;
    final m = _match(t, tags);
    if (m < 0) continue;
    final jitter = (mix('$day|${t.id}') % 1000) / 1000 * 3;
    scored.add((m + jitter - (recent.contains(t.id) ? 4 : 0) + (easy && t.minutes <= 2 ? 20 : 0), t));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final s in scored) s.$2];
}

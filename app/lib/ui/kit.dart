import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';

/// Her is gulaal, him is teal, together is haldi. The same person has the
/// same colour on every screen of both phones.
class Pal extends ThemeExtension<Pal> {
  final Color bg, card, ink, mut, line, neel, onNeel, her, him, haldi, soft, bad;
  const Pal(this.bg, this.card, this.ink, this.mut, this.line, this.neel, this.onNeel, this.her, this.him, this.haldi, this.soft, this.bad);
  static const light = Pal(Color(0xFFF4F5FB), Color(0xFFFFFFFF), Color(0xFF1F2547), Color(0xFF5C6389), Color(0xFFDDE0EF), Color(0xFF27306B), Color(0xFFFFFFFF), Color(0xFFB9345A), Color(0xFF0B7271), Color(0xFFE5A11B), Color(0xFFE9EBF8), Color(0xFFB3261E));
  static const dark = Pal(Color(0xFF12152A), Color(0xFF1B1F3B), Color(0xFFE9EBFA), Color(0xFFA4ABD3), Color(0xFF333A66), Color(0xFF2F3A85), Color(0xFFFFFFFF), Color(0xFFFF8FAB), Color(0xFF5CC9C5), Color(0xFFF2BB4B), Color(0xFF272D55), Color(0xFFFFB4AB));
  Pal tint(Color neel, Color soft) => Pal(bg, card, ink, mut, line, neel, onNeel, her, him, haldi, soft, bad);
  @override
  Pal copyWith() => this;
  @override
  Pal lerp(Pal? other, double t) => t < .5 ? this : other ?? this;
}

/// Only the shared colour changes. Her, him and together stay the same.
const tones = {
  'neel': (Color(0xFF27306B), Color(0xFF2F3A85), Color(0xFFE9EBF8), Color(0xFFB9C1FF)),
  'jamun': (Color(0xFF56245F), Color(0xFF6B2F76), Color(0xFFF3E8F5), Color(0xFFE9B8F2)),
  'mehndi': (Color(0xFF35502B), Color(0xFF456838), Color(0xFFE9F0E4), Color(0xFFBFDDAF)),
};

ThemeData themeOf(Brightness b, [String tone = 'neel']) {
  final light = b == Brightness.light, base0 = light ? Pal.light : Pal.dark, t = tones[tone] ?? tones['neel']!;
  final p = tone == 'neel' ? base0 : base0.tint(light ? t.$1 : t.$2, light ? t.$3 : base0.soft);
  final accent = b == Brightness.light ? p.neel : t.$4;
  final cs = ColorScheme.fromSeed(seedColor: const Color(0xFF27306B), brightness: b).copyWith(primary: accent, onPrimary: b == Brightness.light ? Colors.white : p.bg, surface: p.bg, onSurface: p.ink, error: p.bad, outline: p.line);
  final base = ThemeData(colorScheme: cs, scaffoldBackgroundColor: p.bg, fontFamily: 'Mukta', extensions: [p]);
  TextStyle h(double s) => TextStyle(fontFamily: 'Baloo', fontVariations: const [FontVariation('wght', 700)], fontWeight: FontWeight.w700, fontSize: s, height: 1.2, color: p.ink);
  return base.copyWith(
    textTheme: base.textTheme.copyWith(headlineMedium: h(28), titleLarge: h(22), titleMedium: h(18), bodyLarge: TextStyle(fontFamily: 'Mukta', fontSize: 17, height: 1.45, color: p.ink), bodyMedium: TextStyle(fontFamily: 'Mukta', fontSize: 16, height: 1.45, color: p.ink), bodySmall: TextStyle(fontFamily: 'Mukta', fontSize: 14, height: 1.4, color: p.mut)),
    appBarTheme: AppBarTheme(backgroundColor: p.bg, foregroundColor: p.ink, elevation: 0, scrolledUnderElevation: 0, titleTextStyle: h(22)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 50), textStyle: const TextStyle(fontFamily: 'Mukta', fontSize: 17, fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 50), side: BorderSide(color: p.line), textStyle: const TextStyle(fontFamily: 'Mukta', fontSize: 17, fontWeight: FontWeight.w600), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: const TextStyle(fontFamily: 'Mukta', fontSize: 16, fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: p.card, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line))),
    chipTheme: ChipThemeData(backgroundColor: p.card, selectedColor: p.soft, side: BorderSide(color: p.line), labelStyle: TextStyle(fontFamily: 'Mukta', fontSize: 16, color: p.ink), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: p.card, indicatorColor: p.soft, labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Mukta', fontSize: 13, fontWeight: FontWeight.w600, color: p.ink))),
    listTileTheme: ListTileThemeData(titleTextStyle: TextStyle(fontFamily: 'Mukta', fontSize: 17, color: p.ink), subtitleTextStyle: TextStyle(fontFamily: 'Mukta', fontSize: 14, color: p.mut)),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: p.ink, contentTextStyle: TextStyle(fontFamily: 'Mukta', fontSize: 16, color: p.bg)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.bg, showDragHandle: true),
    dialogTheme: DialogThemeData(backgroundColor: p.card),
  );
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState app, required super.child}) : super(notifier: app);
}

extension Ctx on BuildContext {
  /// Rebuilds the caller whenever anything in the app changes.
  AppState get app => dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  AppState get appNow => getInheritedWidgetOfExactType<AppScope>()!.notifier!;
  Pal get pal => Theme.of(this).extension<Pal>()!;
  TextTheme get text => Theme.of(this).textTheme;
  Future<T?> go<T>(Widget page) => Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));
  void say(String m) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
  /// Opens a sheet without keeping the button that opened it busy.
  Future<void> open(Widget child) async => sheet<void>(child).ignore();
  Future<T?> sheet<T>(Widget child) => showModalBottomSheet<T>(
      context: this, isScrollControlled: true, useSafeArea: true,
      builder: (c) => Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom), child: SingleChildScrollView(child: child)));
  Future<bool> sure(String title, String body, String yes, {bool danger = false}) async =>
      await showDialog<bool>(
          context: this,
          builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.appNow.tr('Rehne do', 'Cancel'))),
                FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: c.pal.bad, foregroundColor: c.pal.card) : null, onPressed: () => Navigator.pop(c, true), child: Text(yes)),
              ])) ??
      false;
}

/// A page that scrolls and never grows wider than a phone.
class Body extends StatelessWidget {
  final List<Widget> children;
  const Body(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: children),
        ),
      );
}

/// A field that keeps what was typed when its page goes away, until it is
/// sent: a wrong tap on another tab must not cost anybody their words.
class Draft extends TextEditingController {
  final AppState app;
  final String id;
  Draft(this.app, this.id) : super(text: app.drafts[id]) {
    addListener(() => text.isEmpty ? app.drafts.remove(id) : app.drafts[id] = text);
  }

  @override
  void dispose() {
    app.saveDrafts().ignore();
    super.dispose();
  }
}

class SubPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SubPage(this.title, this.children, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: Body(children)));
}

class Panel extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  final Gradient? light;
  const Panel({super.key, required this.child, this.color, this.light, this.padding = const EdgeInsets.all(18)});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14), clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: color ?? context.pal.card, gradient: light, boxShadow: softShadow(context), borderRadius: BorderRadius.circular(18), border: color == null ? Border.all(color: context.pal.line) : null),
        child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child))),
      );
}

class Rows extends StatelessWidget {
  final List<Widget> children;
  const Rows(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Panel(padding: EdgeInsets.zero, child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(), children[i]],
      ]));
}

class Heading extends StatelessWidget {
  final String text;
  final String? sub;
  final Widget? action;
  const Heading(this.text, {super.key, this.sub, this.action});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text, style: context.text.titleMedium), if (sub != null) Text(sub!, style: context.text.bodySmall)])),
          ?action,
        ]),
      );
}

/// A poem. Each line of it stands by itself: it shrinks a little if it must,
/// and if that is not enough the rest of it goes below, set in, so that it can
/// never be read as part of the next line.
class Verse extends StatelessWidget {
  final String text;
  final TextStyle style;
  const Verse(this.text, {super.key, required this.style});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final lines = [for (final l in text.split('\n')) l.trim()], scaler = MediaQuery.textScalerOf(context), full = DefaultTextStyle.of(context).style.merge(style), size = full.fontSize ?? 16;
        double wide(String s, double k) {
          final p = TextPainter(text: TextSpan(text: s, style: full.copyWith(fontSize: size * k)), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
          final w = p.width;
          p.dispose();
          return w;
        }

        const inset = 18.0;
        final room = c.maxWidth - 1, need = lines.map((l) => wide(l, 1)).fold(0.0, max), whole = need <= room ? 1.0 : room / need, fits = whole >= .82, k = fits ? whole : .92;
        // The parts of one line, cut near its middle and best after a comma.
        List<String> cut(String l, double w) {
          if (wide(l, k) <= w) return [l];
          final all = l.split(' ');
          var best = 0;
          var worst = double.infinity;
          for (var i = 1; i < all.length; i++) {
            final a = wide(all.take(i).join(' '), k), b = wide(all.skip(i).join(' '), k), bad = (a - b).abs() - (RegExp(r'[,:।]$').hasMatch(all[i - 1]) ? w * .3 : 0);
            if (a <= w && b <= room - inset && bad < worst) (best, worst) = (i, bad);
          }
          return best == 0 ? [l] : [all.take(best).join(' '), all.skip(best).join(' ')];
        }

        final st = style.copyWith(fontSize: size * k * .999);
        return Semantics(label: text, excludeSemantics: true, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (n, l) in lines.indexed)
            if (l.isEmpty) const SizedBox(height: 8)
            else Padding(padding: EdgeInsets.only(top: n == 0 ? 0 : fits ? 2 : 7), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, part) in (fits ? [l] : cut(l, room)).indexed)
                Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : inset), child: Text(part, style: i == 0 ? st : st.copyWith(height: 1.2))),
            ])),
        ]));
      });
}

/// Chips for picking one or many of a few labelled choices.
class Chips<T> extends StatelessWidget {
  final Map<T, String> options;
  final Set<T> selected;
  final void Function(T) onTap;
  const Chips({super.key, required this.options, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in options.entries)
          FilterChip(label: Text(e.value), selected: selected.contains(e.key), onSelected: (_) => onTap(e.key), checkmarkColor: context.pal.ink),
      ]);
}

/// Pictures side by side, row by row, so that only the rows on screen are drawn.
List<Widget> gridRows(BuildContext context, List<Widget> all) {
  final w = min(560.0, MediaQuery.sizeOf(context).width) - 40, n = (w / (110 * MediaQuery.textScalerOf(context).scale(1))).floor().clamp(2, 5);
  return [
    for (var i = 0; i < all.length; i += n)
      Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var j = i; j < i + n; j++) ...[if (j > i) const SizedBox(width: 10), Expanded(child: j < all.length ? all[j] : const SizedBox.shrink())],
      ])),
  ];
}

/// The same on one line that slides, for long lists of choices.
class ChipLine<T> extends StatelessWidget {
  final Map<T, String> options;
  final Set<T> selected;
  final void Function(T) onTap;
  const ChipLine({super.key, required this.options, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: Row(children: [
        for (final e in options.entries)
          Padding(padding: const EdgeInsets.only(right: 8), child: FilterChip(label: Text(e.value), selected: selected.contains(e.key), onSelected: (_) => onTap(e.key), checkmarkColor: context.pal.ink)),
      ]));
}

class TimeRow extends StatelessWidget {
  final String label;
  final int minutes;
  final void Function(int) onChanged;
  const TimeRow({super.key, required this.label, required this.minutes, required this.onChanged});
  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: Text('${minutes ~/ 60 % 12 == 0 ? 12 : minutes ~/ 60 % 12}:${(minutes % 60).toString().padLeft(2, '0')} ${minutes < 720 ? 'am' : 'pm'}', style: context.text.titleMedium),
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
          if (t != null) onChanged(t.hour * 60 + t.minute);
        },
      );
}

/// A button that shows progress and turns failures into words.
class Doing extends StatefulWidget {
  final String label;
  final Future<void> Function()? onTap;
  final bool quiet;
  const Doing(this.label, this.onTap, {super.key, this.quiet = false});
  @override
  State<Doing> createState() => _DoingState();
}

class _DoingState extends State<Doing> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final f = widget.onTap == null || busy
        ? null
        : () async {
            setState(() => busy = true);
            try {
              await widget.onTap!();
            } finally {
              if (mounted) setState(() => busy = false);
            }
          };
    final child = busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(widget.label, textAlign: TextAlign.center);
    return SizedBox(width: double.infinity, child: widget.quiet ? OutlinedButton(onPressed: f, child: child) : FilledButton(onPressed: f, child: child));
  }
}

/// A day as two halves: mine on the left, partner's on the right.
class HalfDot extends StatelessWidget {
  final bool left, right, today;
  final Color leftColor, rightColor;
  const HalfDot({super.key, required this.left, required this.right, required this.today, required this.leftColor, required this.rightColor});
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(34, 34), painter: _Half(left ? leftColor : null, right ? rightColor : null, context.pal.soft, context.pal.card, today ? context.pal.haldi : null));
}

class _Half extends CustomPainter {
  final Color? l, r, ring;
  final Color empty, gap;
  _Half(this.l, this.r, this.empty, this.gap, this.ring);
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), rect = Rect.fromCircle(center: o, radius: 13);
    c.drawArc(rect, 1.5708, 3.1416, true, Paint()..color = l ?? empty);
    c.drawArc(rect, -1.5708, 3.1416, true, Paint()..color = r ?? empty);
    c.drawLine(Offset(o.dx, 3), Offset(o.dx, s.height - 3), Paint()..color = gap..strokeWidth = 2);
    if (ring != null) c.drawCircle(o, 16, Paint()..color = ring!..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_Half o) => o.l != l || o.r != r || o.ring != ring || o.empty != empty;
}

class Mark extends StatelessWidget {
  final double size;
  const Mark({super.key, this.size = 72});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size * 1.55, size), painter: _Mark(context.pal));
}

class _Mark extends CustomPainter {
  final Pal p;
  _Mark(this.p);
  @override
  void paint(Canvas c, Size s) {
    final r = s.height / 2;
    final a = Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final b = Path()..addOval(Rect.fromCircle(center: Offset(s.width - r, r), radius: r));
    c.drawPath(a, Paint()..color = p.her);
    c.drawPath(b, Paint()..color = p.him);
    c.drawPath(Path.combine(PathOperation.intersect, a, b), Paint()..color = p.haldi);
  }

  @override
  bool shouldRepaint(_Mark o) => o.p != p;
}

/// A soft shadow in the ink colour. Dark screens have nothing to cast it on.
List<BoxShadow> softShadow(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const []
    : const [BoxShadow(color: Color(0x0F1F2547), blurRadius: 18, offset: Offset(0, 6)), BoxShadow(color: Color(0x0A1F2547), blurRadius: 3, offset: Offset(0, 1))];

/// The main card follows the light outside: teal in the morning, warm in the
/// evening, plain at noon and at night. White text stays readable on all.
LinearGradient dayLight(Color base, int hour) {
  final glow = switch (hour) {
    >= 5 && < 11 => Pal.light.him,
    >= 16 && < 21 => Pal.light.her,
    _ => base,
  };
  return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, stops: const [.35, 1], colors: [base, Color.lerp(base, glow, .45)!]);
}

/// A short shower of petals in the couple's three colours, for the few moments
/// worth it. Not shown to people who asked their phone for less motion.
void petals(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final o = Overlay.maybeOf(context, rootOverlay: true);
  if (o == null) return;
  final p = context.pal;
  late final OverlayEntry e;
  e = OverlayEntry(builder: (_) => Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: Petals([p.her, p.him, p.haldi], onEnd: () => e.remove())))));
  o.insert(e);
}

class Petals extends StatefulWidget {
  final List<Color> colors;
  final VoidCallback onEnd;
  const Petals(this.colors, {super.key, required this.onEnd});
  @override
  State<Petals> createState() => _PetalsState();
}

class _PetalsState extends State<Petals> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onEnd();
    })
    ..forward();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: _PetalPainter(c, widget.colors), size: Size.infinite));
}

class _PetalPainter extends CustomPainter {
  final Animation<double> t;
  final List<Color> colors;
  _PetalPainter(this.t, this.colors) : super(repaint: t);
  static final _all = () {
    final r = Random(7);
    return [for (var i = 0; i < 36; i++) (x: r.nextDouble(), late: r.nextDouble() * .3, sway: r.nextDouble() * 2 - 1, size: 7 + r.nextDouble() * 7, spin: r.nextDouble() * 6 - 3, far: .55 + r.nextDouble() * .45)];
  }();
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint();
    for (var i = 0; i < _all.length; i++) {
      final q = _all[i], v = ((t.value - q.late) / (1 - q.late)).clamp(0.0, 1.0);
      if (v == 0 || v == 1) continue;
      paint.color = colors[i % colors.length].withValues(alpha: v < .7 ? .9 : .9 * (1 - v) / .3);
      canvas
        ..save()
        ..translate(q.x * s.width + sin(v * 5 + i) * 18 * q.sway, -20 + v * s.height * q.far)
        ..rotate(q.spin * v + i)
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: q.size * 1.5, height: q.size), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_PetalPainter old) => false;
}

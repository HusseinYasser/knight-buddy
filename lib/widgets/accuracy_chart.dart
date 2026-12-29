import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../learning/summary_stats.dart';
import '../theme.dart';
import 'motion.dart';
import '../look.dart';

/// Where the chart puts things: the plot area inside [size], the value range
/// of the vertical axis, and the position of every game. Shared by the painter
/// and the tests, so what is drawn can be checked.
class AccuracyChartGeometry {
  AccuracyChartGeometry(this.size, this.points)
    : _lo = _rangeLow(points),
      _times = [for (final p in points) p.time];

  /// Room for the axis labels on the left, and for the date labels below.
  static const left = 34.0;
  static const right = 10.0;
  static const top = 10.0;
  static const bottom = 24.0;

  final Size size;
  final List<AccuracyPoint> points;
  final double _lo;
  final List<int> _times;

  /// The top of the axis is always 100; the bottom drops to fit the lowest
  /// game (a multiple of 10, and never closer than 40 points to the top).
  static double _rangeLow(List<AccuracyPoint> points) {
    if (points.isEmpty) return 0;
    final min = points.map((p) => p.accuracy).reduce(math.min);
    final lo = (((min - 5) / 10).floor() * 10).clamp(0, 60).toDouble();
    return lo;
  }

  double get low => _lo;
  double get high => 100;

  Rect get plot => Rect.fromLTRB(
    left,
    top,
    math.max(left + 1, size.width - right),
    math.max(top + 1, size.height - bottom),
  );

  /// Horizontal position of game [i]: spread by the time between games when
  /// there are several days in it, so a gap shows as a gap.
  double x(int i) {
    if (points.length == 1) return plot.center.dx;
    final first = _times.first;
    final span = _times.last - first;
    final t = span <= 0 ? i / (points.length - 1) : (_times[i] - first) / span;
    // Evenly spread, blended with the real time so that games played within
    // minutes of each other do not sit on top of each other.
    final even = i / (points.length - 1);
    return plot.left + plot.width * (0.5 * t + 0.5 * even);
  }

  double y(double accuracy) {
    final t = (accuracy.clamp(_lo, 100) - _lo) / (100 - _lo);
    return plot.bottom - plot.height * t;
  }

  Offset at(int i, [double? value]) =>
      Offset(x(i), y(value ?? points[i].accuracy));

  /// The tick values of the vertical axis.
  List<double> get ticks {
    final step = (100 - _lo) > 60 ? 25.0 : 20.0;
    final out = <double>[];
    for (var v = 100.0; v >= _lo - 0.001; v -= step) {
      out.add(v);
    }
    if (out.last > _lo + 0.001) out.add(_lo);
    return out;
  }

  /// The index of the game closest to horizontal position [dx].
  int nearest(double dx) {
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = (x(i) - dx).abs();
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    return best;
  }
}

/// The accuracy of each analysed game over time: a thin line through every
/// game, a thicker moving average on top, a dot per game. Touch or drag to
/// pick a game ([onSelect]); the line draws itself in unless motion is
/// reduced. Drawn here with no chart package.
class AccuracyChart extends StatefulWidget {
  const AccuracyChart({
    super.key,
    required this.points,
    required this.selected,
    required this.onSelect,
    this.height = 190,
    this.window = 5,
  });

  final List<AccuracyPoint> points;
  final int? selected;
  final ValueChanged<int> onSelect;
  final double height;

  /// How many games the moving average spans.
  final int window;

  @override
  State<AccuracyChart> createState() => _AccuracyChartState();
}

class _AccuracyChartState extends State<AccuracyChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (motionReduced(context)) {
      _draw.value = 1;
    } else {
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  List<double> get _average => AccuracySummary(
    points: widget.points,
    average: null,
    best: null,
    worst: null,
  ).movingAverage(window: widget.window);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, widget.height);
        final geometry = AccuracyChartGeometry(size, widget.points);
        void pick(Offset local) => widget.onSelect(geometry.nearest(local.dx));
        return Semantics(
          label:
              'Accuracy of your last ${widget.points.length} analyzed games. '
              'Touch the chart to pick a game.',
          child: GestureDetector(
            key: const Key('accuracy-chart'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => pick(d.localPosition),
            onHorizontalDragStart: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: AnimatedBuilder(
                animation: _draw,
                builder: (context, _) => CustomPaint(
                  painter: AccuracyChartPainter(
                    geometry: geometry,
                    average: _average,
                    selected: widget.selected,
                    progress: Curves.easeOutCubic.transform(_draw.value),
                    textStyle: Theme.of(context).textTheme.labelSmall!
                        .copyWith(color: Palette.textMuted),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AccuracyChartPainter extends CustomPainter {
  AccuracyChartPainter({
    required this.geometry,
    required this.average,
    required this.selected,
    required this.progress,
    required this.textStyle,
  });

  final AccuracyChartGeometry geometry;
  final List<double> average;
  final int? selected;

  /// How much of the lines is drawn, 0..1.
  final double progress;
  final TextStyle textStyle;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String dateLabel(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${_months[d.month - 1]} ${d.day}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final plot = g.plot;
    final points = g.points;
    if (points.isEmpty) return;

    // Grid and the labels of the vertical axis.
    final grid = Paint()
      ..color = look.text.withValues(alpha: 0.13)
      ..strokeWidth = 1;
    for (final tick in g.ticks) {
      final y = g.y(tick);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(
        canvas,
        tick.round().toString(),
        Offset(plot.left - 6, y),
        anchor: _Anchor.right,
      );
    }

    // Dates under the first, the middle and the last game.
    final dateIndexes = <int>{0, points.length - 1, (points.length - 1) ~/ 2}
      ..removeWhere((i) => i < 0);
    for (final i in dateIndexes) {
      _text(
        canvas,
        dateLabel(points[i].time),
        Offset(
          i == 0
              ? plot.left
              : i == points.length - 1
              ? plot.right
              : g.x(i),
          plot.bottom + 6,
        ),
        anchor: i == 0
            ? _Anchor.left
            : i == points.length - 1
            ? _Anchor.right
            : _Anchor.center,
        below: true,
      );
    }

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        0,
        0,
        plot.left + (size.width - plot.left) * progress,
        size.height,
      ),
    );

    // The average fills a soft area under it.
    final avgPath = _smooth([
      for (var i = 0; i < points.length; i++) g.at(i, average[i]),
    ]);
    final area = Path.from(avgPath)
      ..lineTo(g.x(points.length - 1), plot.bottom)
      ..lineTo(g.x(0), plot.bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            look.info.withValues(alpha: 0.28),
            look.info.withValues(alpha: 0),
          ],
        ).createShader(plot),
    );

    // One thin line through every game, then the dots.
    final raw = Path()..moveTo(g.at(0).dx, g.at(0).dy);
    for (var i = 1; i < points.length; i++) {
      raw.lineTo(g.at(i).dx, g.at(i).dy);
    }
    canvas.drawPath(
      raw,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = look.info.withValues(alpha: 0.55),
    );
    canvas.drawPath(
      avgPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = look.info,
    );
    final dot = Paint()..color = look.info;
    final dotRadius = points.length > 40 ? 2.0 : 3.2;
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(g.at(i), dotRadius, dot);
    }
    canvas.restore();

    // The picked game: a guide line and a ringed dot.
    final s = selected;
    if (s != null && s >= 0 && s < points.length) {
      final p = g.at(s);
      canvas.drawLine(
        Offset(p.dx, plot.top),
        Offset(p.dx, plot.bottom),
        Paint()
          ..color = look.text.withValues(alpha: 0.4)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(p, 6.5, Paint()..color = Surfaces.card);
      canvas.drawCircle(p, 5, Paint()..color = look.text);
      canvas.drawCircle(p, 3, Paint()..color = look.info);
    }
  }

  /// A smooth line through [pts] (Catmull-Rom turned into Beziers, with the
  /// tangent held flat at the ends so it never overshoots the plot).
  static Path _smooth(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 1) return path;
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = i == 0 ? pts[i] : pts[i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;
      final c1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final c2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path;
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at, {
    required _Anchor anchor,
    bool below = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: textStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (anchor) {
      _Anchor.left => at.dx,
      _Anchor.center => at.dx - tp.width / 2,
      _Anchor.right => at.dx - tp.width,
    };
    tp.paint(canvas, Offset(dx, below ? at.dy : at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(AccuracyChartPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.geometry.points != geometry.points ||
      old.average != average;
}

enum _Anchor { left, center, right }

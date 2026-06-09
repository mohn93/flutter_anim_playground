import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/controls.dart';

class SpringVsCurvesScreen extends StatefulWidget {
  const SpringVsCurvesScreen({super.key});

  @override
  State<SpringVsCurvesScreen> createState() => _SpringVsCurvesScreenState();
}

class _SpringVsCurvesScreenState extends State<SpringVsCurvesScreen>
    with SingleTickerProviderStateMixin {
  // Spring parameters.
  double _mass = 1.0;
  double _stiffness = 180.0;
  double _damping = 12.0;
  double _initialVelocity = 0.0;

  // Tween parameters.
  double _tweenDurationMs = 800;

  // Curve selection.
  late String _selectedCurveKey;
  final Map<String, Curve> _availableCurves = const {
    'linear': Curves.linear,
    'easeInOut': Curves.easeInOut,
    'easeOutCubic': Curves.easeOutCubic,
    'elasticOut': Curves.elasticOut,
    'bounceOut': Curves.bounceOut,
  };

  // Animation state.
  late final Ticker _ticker;
  double _elapsed = 0;
  bool _running = false;

  // Precomputed samples.
  List<Offset> _springSamples = const [];
  List<Offset> _curveSamples = const [];
  double _maxTime = 1.6;

  // Colors for the two series.
  static const _springColor = Color(0xFF7C5CFF);
  static const _curveColor = Color(0xFFFBBF24);

  @override
  void initState() {
    super.initState();
    _selectedCurveKey = 'easeInOut';
    _ticker = createTicker(_onTick);
    _recompute();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _recompute() {
    final desc = SpringDescription(
      mass: _mass,
      stiffness: _stiffness,
      damping: _damping,
    );
    final spring = SpringSimulation(desc, 0, 1, _initialVelocity);

    final tweenDur = _tweenDurationMs / 1000;
    final springSettle = _estimateSpringSettleTime(spring);
    _maxTime = math.max(tweenDur, springSettle) + 0.15;

    const steps = 240;
    final dt = _maxTime / steps;
    final springPts = <Offset>[];
    final curvePts = <Offset>[];
    final c = _availableCurves[_selectedCurveKey]!;
    for (var i = 0; i <= steps; i++) {
      final t = i * dt;
      springPts.add(Offset(t, spring.x(t)));
      final p = (t / tweenDur).clamp(0.0, 1.0);
      curvePts.add(Offset(t, c.transform(p)));
    }
    _springSamples = springPts;
    _curveSamples = curvePts;
  }

  double _estimateSpringSettleTime(SpringSimulation s) {
    for (double t = 0; t < 5; t += 1 / 60) {
      if (s.isDone(t)) return t;
    }
    return 5;
  }

  void _run() {
    _recompute();
    _elapsed = 0;
    _running = true;
    if (!_ticker.isActive) _ticker.start();
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed.inMicroseconds / 1e6;
    if (_elapsed >= _maxTime) {
      _elapsed = _maxTime;
      _ticker.stop();
      _running = false;
    }
    setState(() {});
  }

  // Interpolate Y at a given t along a sample list.
  double _sampleAt(List<Offset> pts, double t) {
    if (pts.isEmpty) return 0;
    if (t <= pts.first.dx) return pts.first.dy;
    if (t >= pts.last.dx) return pts.last.dy;
    final dt = pts[1].dx - pts[0].dx;
    final idx = (t / dt).floor().clamp(0, pts.length - 2);
    final a = pts[idx];
    final b = pts[idx + 1];
    final f = ((t - a.dx) / (b.dx - a.dx)).clamp(0.0, 1.0);
    return a.dy + (b.dy - a.dy) * f;
  }

  void _applyParamChange(VoidCallback mutate) {
    mutate();
    _recompute();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = _running ? _elapsed : _maxTime;
    final springY = _sampleAt(_springSamples, t);
    final curveY = _sampleAt(_curveSamples, t);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Spring vs Curves'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _running ? null : _run,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Run'),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > 980;
          final chart = _buildChartSide(t, springY, curveY);
          final controls = _buildControlsPanel();
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: chart),
                Container(width: 1, color: Colors.white10),
                SizedBox(width: 360, child: controls),
              ],
            );
          }
          return ListView(
            children: [
              SizedBox(height: 520, child: chart),
              const Divider(height: 1, color: Colors.white10),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _buildChartSide(double t, double springY, double curveY) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Legend(color: _springColor, label: 'Spring (physics)'),
              const SizedBox(width: 18),
              _Legend(
                color: _curveColor,
                label: 'Curves.$_selectedCurveKey',
              ),
              const Spacer(),
              if (_running)
                Text(
                  't = ${t.toStringAsFixed(2)}s',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _Graph(
              springSamples: _springSamples,
              curveSamples: _curveSamples,
              maxTime: _maxTime,
              elapsed: t,
              running: _running,
              springColor: _springColor,
              curveColor: _curveColor,
              springY: springY,
              curveY: curveY,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Both animations travel from 0 to 1. Stiff curves climb and stay; '
            'the spring overshoots and settles based on its physics.',
            style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsPanel() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Curve to compare'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _availableCurves.entries)
                CurveChip(
                  label: 'Curves.${entry.key}',
                  selected: _selectedCurveKey == entry.key,
                  previewCurve: entry.value,
                  onTap: () => _applyParamChange(
                    () => _selectedCurveKey = entry.key,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionLabel('Spring'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Mass',
            value: _mass,
            min: 0.1,
            max: 5.0,
            onChanged: (v) => _applyParamChange(() => _mass = v),
          ),
          AppSlider(
            label: 'Stiffness',
            value: _stiffness,
            min: 1,
            max: 600,
            onChanged: (v) => _applyParamChange(() => _stiffness = v),
          ),
          AppSlider(
            label: 'Damping',
            value: _damping,
            min: 0,
            max: 60,
            onChanged: (v) => _applyParamChange(() => _damping = v),
          ),
          AppSlider(
            label: 'Initial velocity',
            value: _initialVelocity,
            min: -10,
            max: 10,
            onChanged: (v) => _applyParamChange(() => _initialVelocity = v),
          ),
          const SizedBox(height: 8),
          SpringRatioBadge(
            mass: _mass,
            stiffness: _stiffness,
            damping: _damping,
          ),
          const SizedBox(height: 24),
          const SectionLabel('Tween duration'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Duration',
            value: _tweenDurationMs,
            min: 100,
            max: 2500,
            valueLabel: '${_tweenDurationMs.round()} ms',
            onChanged: (v) => _applyParamChange(() => _tweenDurationMs = v),
          ),
          const SizedBox(height: 24),
          const SectionLabel('Spring presets'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PresetChip(
                label: 'Snappy',
                onTap: () => _applyParamChange(() {
                  _mass = 1;
                  _stiffness = 380;
                  _damping = 26;
                }),
              ),
              PresetChip(
                label: 'Bouncy',
                onTap: () => _applyParamChange(() {
                  _mass = 1;
                  _stiffness = 220;
                  _damping = 8;
                }),
              ),
              PresetChip(
                label: 'Wobbly',
                onTap: () => _applyParamChange(() {
                  _mass = 1.5;
                  _stiffness = 140;
                  _damping = 5;
                }),
              ),
              PresetChip(
                label: 'Stiff',
                onTap: () => _applyParamChange(() {
                  _mass = 1;
                  _stiffness = 500;
                  _damping = 40;
                }),
              ),
              PresetChip(
                label: 'iOS-ish',
                onTap: () => _applyParamChange(() {
                  _mass = 1;
                  _stiffness = 170;
                  _damping = 26;
                }),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const ExplainerCard(
            body:
                'A tween curve runs for a fixed duration — its shape is locked in. '
                'A spring is governed by physics: stiffness pulls toward the target, '
                'damping resists motion, mass adds inertia. Change parameters and '
                'press Run — the spring reshapes itself while the tween only stretches.',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Graph
// -----------------------------------------------------------------------------

class _Graph extends StatelessWidget {
  const _Graph({
    required this.springSamples,
    required this.curveSamples,
    required this.maxTime,
    required this.elapsed,
    required this.running,
    required this.springColor,
    required this.curveColor,
    required this.springY,
    required this.curveY,
  });

  final List<Offset> springSamples;
  final List<Offset> curveSamples;
  final double maxTime;
  final double elapsed;
  final bool running;
  final Color springColor;
  final Color curveColor;
  final double springY;
  final double curveY;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14141C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.fromLTRB(16, 18, 18, 14),
      child: CustomPaint(
        painter: _GraphPainter(
          springSamples: springSamples,
          curveSamples: curveSamples,
          maxTime: maxTime,
          elapsed: elapsed,
          running: running,
          springColor: springColor,
          curveColor: curveColor,
          springY: springY,
          curveY: curveY,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.springSamples,
    required this.curveSamples,
    required this.maxTime,
    required this.elapsed,
    required this.running,
    required this.springColor,
    required this.curveColor,
    required this.springY,
    required this.curveY,
  });

  final List<Offset> springSamples;
  final List<Offset> curveSamples;
  final double maxTime;
  final double elapsed;
  final bool running;
  final Color springColor;
  final Color curveColor;
  final double springY;
  final double curveY;

  @override
  void paint(Canvas canvas, Size size) {
    const lp = 36.0;
    const bp = 24.0;
    const tp = 8.0;
    const rp = 12.0;

    final plotW = size.width - lp - rp;
    final plotH = size.height - tp - bp;
    final origin = Offset(lp, size.height - bp);

    double minY = -0.15;
    double maxY = 1.15;
    for (final p in springSamples) {
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    for (final p in curveSamples) {
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    final ySpan = maxY - minY;

    double xFor(double t) => origin.dx + (t / maxTime) * plotW;
    double yFor(double v) => origin.dy - ((v - minY) / ySpan) * plotH;

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..strokeWidth = 1;

    // Horizontal reference lines at 0 and 1.
    for (final v in [0.0, 1.0]) {
      final y = yFor(v);
      canvas.drawLine(
        Offset(origin.dx, y),
        Offset(origin.dx + plotW, y),
        grid,
      );
      final t = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(0),
          style: const TextStyle(color: Colors.white38, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(origin.dx - t.width - 6, y - t.height / 2));
    }

    // Vertical gridlines every 0.25s.
    for (double t = 0; t <= maxTime + 0.001; t += 0.25) {
      final x = xFor(t);
      canvas.drawLine(Offset(x, origin.dy), Offset(x, tp), grid);
      final tp2 = TextPainter(
        text: TextSpan(
          text: '${t.toStringAsFixed(2)}s',
          style: const TextStyle(color: Colors.white38, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp2.paint(canvas, Offset(x - tp2.width / 2, origin.dy + 5));
    }

    // Axes.
    canvas.drawLine(origin, Offset(origin.dx + plotW, origin.dy), axis);
    canvas.drawLine(origin, Offset(origin.dx, tp), axis);

    // Y axis labels for the dynamic span.
    _drawYLabel(canvas, 'value', origin, plotH);

    // Two full curves drawn dim.
    _drawSeries(canvas, springSamples, springColor.withValues(alpha: 0.35),
        xFor, yFor, 2);
    _drawSeries(canvas, curveSamples, curveColor.withValues(alpha: 0.35),
        xFor, yFor, 2);

    // Completed portion drawn bold.
    final cutoff = elapsed.clamp(0.0, maxTime);
    _drawSeriesUntil(
        canvas, springSamples, springColor, xFor, yFor, 2.6, cutoff);
    _drawSeriesUntil(
        canvas, curveSamples, curveColor, xFor, yFor, 2.6, cutoff);

    // Playhead.
    if (running) {
      final px = xFor(cutoff);
      canvas.drawLine(
        Offset(px, tp),
        Offset(px, origin.dy),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.18)
          ..strokeWidth = 1,
      );
    }

    // Dots riding each curve.
    final dotX = xFor(cutoff);
    _drawDot(canvas, Offset(dotX, yFor(springY)), springColor);
    _drawDot(canvas, Offset(dotX, yFor(curveY)), curveColor);

    // Value badges next to the dots.
    _drawValueBadge(canvas, springY, Offset(dotX, yFor(springY)), springColor,
        plotW, lp, rp);
    _drawValueBadge(
        canvas, curveY, Offset(dotX, yFor(curveY)), curveColor, plotW, lp, rp);
  }

  void _drawYLabel(Canvas canvas, String text, Offset origin, double plotH) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.white38, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(8, origin.dy - plotH / 2 + tp.width / 2);
    canvas.rotate(-math.pi / 2);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
  }

  void _drawSeries(
    Canvas canvas,
    List<Offset> pts,
    Color color,
    double Function(double) xFor,
    double Function(double) yFor,
    double width,
  ) {
    if (pts.length < 2) return;
    final path = Path()..moveTo(xFor(pts.first.dx), yFor(pts.first.dy));
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(xFor(pts[i].dx), yFor(pts[i].dy));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawSeriesUntil(
    Canvas canvas,
    List<Offset> pts,
    Color color,
    double Function(double) xFor,
    double Function(double) yFor,
    double width,
    double maxT,
  ) {
    if (pts.length < 2) return;
    final path = Path()..moveTo(xFor(pts.first.dx), yFor(pts.first.dy));
    for (var i = 1; i < pts.length; i++) {
      final p = pts[i];
      if (p.dx > maxT) {
        // Interpolate to maxT.
        final prev = pts[i - 1];
        final f = ((maxT - prev.dx) / (p.dx - prev.dx)).clamp(0.0, 1.0);
        final iy = prev.dy + (p.dy - prev.dy) * f;
        path.lineTo(xFor(maxT), yFor(iy));
        break;
      }
      path.lineTo(xFor(p.dx), yFor(p.dy));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawDot(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(
      center,
      8,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, 5, Paint()..color = color);
    canvas.drawCircle(
      center,
      5,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawValueBadge(
    Canvas canvas,
    double value,
    Offset dot,
    Color color,
    double plotW,
    double lp,
    double rp,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: value.toStringAsFixed(2),
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Place to the right of the dot, or left if near right edge.
    final rightEdge = lp + plotW;
    final placeRight = dot.dx + 12 + tp.width <= rightEdge;
    final x = placeRight ? dot.dx + 10 : dot.dx - 10 - tp.width;
    tp.paint(canvas, Offset(x, dot.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => true;
}

// -----------------------------------------------------------------------------
// UI bits
// -----------------------------------------------------------------------------

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
      ],
    );
  }
}


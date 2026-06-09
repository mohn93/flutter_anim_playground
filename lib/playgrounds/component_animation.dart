import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/controls.dart';

class ComponentAnimationScreen extends StatefulWidget {
  const ComponentAnimationScreen({super.key});

  @override
  State<ComponentAnimationScreen> createState() =>
      _ComponentAnimationScreenState();
}

class _ComponentAnimationScreenState extends State<ComponentAnimationScreen>
    with SingleTickerProviderStateMixin {
  double _mass = 1.0;
  double _stiffness = 220.0;
  double _damping = 10.0;
  double _initialVelocity = 0.0;
  double _tweenDurationMs = 900;
  String _selectedCurveKey = 'easeOutCubic';

  final Map<String, Curve> _curves = const {
    'linear': Curves.linear,
    'easeInOut': Curves.easeInOut,
    'easeOutCubic': Curves.easeOutCubic,
    'elasticOut': Curves.elasticOut,
    'bounceOut': Curves.bounceOut,
  };

  late final Ticker _ticker;
  double _elapsed = 0;
  bool _running = false;
  double _maxTime = 1.6;

  List<Offset> _springSamples = const [];
  List<Offset> _curveSamples = const [];

  static const _springColor = Color(0xFF7C5CFF);
  static const _curveColor = Color(0xFFFBBF24);

  @override
  void initState() {
    super.initState();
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
    final settle = _estimateSettle(spring);
    _maxTime = math.max(tweenDur, settle) + 0.15;

    const steps = 240;
    final dt = _maxTime / steps;
    final springPts = <Offset>[];
    final curvePts = <Offset>[];
    final c = _curves[_selectedCurveKey]!;
    for (var i = 0; i <= steps; i++) {
      final t = i * dt;
      springPts.add(Offset(t, spring.x(t)));
      curvePts.add(Offset(t, c.transform((t / tweenDur).clamp(0.0, 1.0))));
    }
    _springSamples = springPts;
    _curveSamples = curvePts;
  }

  double _estimateSettle(SpringSimulation s) {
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

  void _scrub(double t) {
    if (_ticker.isActive) {
      _ticker.stop();
      _running = false;
    }
    setState(() {
      _elapsed = t.clamp(0.0, _maxTime);
    });
  }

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

  void _applyParamChange(VoidCallback m) {
    m();
    _recompute();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = _running ? _elapsed : _maxTime;
    final springV = _sampleAt(_springSamples, t);
    final curveV = _sampleAt(_curveSamples, t);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Component animation'),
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
          final wide = c.maxWidth > 1100;
          final springCol = _DemoColumn(
            title: 'Spring (physics)',
            color: _springColor,
            progress: springV,
            samples: _springSamples,
            maxTime: _maxTime,
            elapsed: t,
            running: _running,
            onScrub: _scrub,
          );
          final curveCol = _DemoColumn(
            title: 'Curves.$_selectedCurveKey',
            color: _curveColor,
            progress: curveV,
            samples: _curveSamples,
            maxTime: _maxTime,
            elapsed: t,
            running: _running,
            onScrub: _scrub,
          );
          final controls = _buildControls();
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: springCol),
                Container(width: 1, color: Colors.white10),
                Expanded(child: curveCol),
                Container(width: 1, color: Colors.white10),
                SizedBox(width: 340, child: controls),
              ],
            );
          }
          return ListView(
            children: [
              SizedBox(height: 420, child: springCol),
              const Divider(height: 1, color: Colors.white10),
              SizedBox(height: 420, child: curveCol),
              const Divider(height: 1, color: Colors.white10),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _buildControls() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Curve'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _curves.entries)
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
          AppSlider(
            label: 'Tween duration',
            value: _tweenDurationMs,
            min: 100,
            max: 2500,
            valueLabel: '${_tweenDurationMs.round()} ms',
            onChanged: (v) => _applyParamChange(() => _tweenDurationMs = v),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Spring'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Mass',
            value: _mass,
            min: 0.1,
            max: 5,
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
            ],
          ),
          const SizedBox(height: 24),
          const ExplainerCard(
            body:
                'Both sides drop the same notification card from above. Translate '
                'and scale are driven straight by the value on the chart — when '
                'it crosses the rest line at y=1, the card sits flush. When the '
                'spring overshoots past 1, the card pushes below its rest '
                'position and bounces back. Linear and easeInOut curves never '
                'cross y=1, so the card glides in and stops. elasticOut and '
                'bounceOut do cross y=1 and produce their own bounce.',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// One side of the comparison — component above, chart below
// -----------------------------------------------------------------------------

class _DemoColumn extends StatelessWidget {
  const _DemoColumn({
    required this.title,
    required this.color,
    required this.progress,
    required this.samples,
    required this.maxTime,
    required this.elapsed,
    required this.running,
    required this.onScrub,
  });

  final String title;
  final Color color;
  final double progress;
  final List<Offset> samples;
  final double maxTime;
  final double elapsed;
  final bool running;
  final ValueChanged<double> onScrub;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'v = ${progress.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            flex: 5,
            child: Center(
              child: _AnimatedComponent(progress: progress, color: color),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Drag the chart to scrub',
            style: TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 6),
          Expanded(
            flex: 4,
            child: _MiniChart(
              samples: samples,
              maxTime: maxTime,
              elapsed: elapsed,
              running: running,
              color: color,
              currentValue: progress,
              onScrub: onScrub,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// The notification card drop-in
// -----------------------------------------------------------------------------

class _AnimatedComponent extends StatelessWidget {
  const _AnimatedComponent({required this.progress, required this.color});

  final double progress;
  final Color color;

  static const _startTranslate = -110.0; // px above the rest position
  static const _restTranslate = 0.0;
  static const _startScale = 0.86;
  static const _restScale = 1.0;

  @override
  Widget build(BuildContext context) {
    final m = progress; // can exceed 1.0 (spring overshoot)

    // Translate Y: lerp(start, rest, m). When m > 1, the card pushes past
    // its resting position — the visible bounce.
    final translateY = _startTranslate + (_restTranslate - _startTranslate) * m;

    // Scale: same shape — overshoots slightly when m > 1.
    final scale =
        (_startScale + (_restScale - _startScale) * m).clamp(0.5, 1.25);

    // Opacity locks in early so the card stays visible during the bounce.
    final opacity = (m / 0.30).clamp(0.0, 1.0);

    return Container(
      width: 300,
      height: 220,
      decoration: BoxDecoration(
        color: const Color(0xFF0B0B14),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            const _StatusBar(),
            // Resting outline shows where the card lands.
            Positioned(
              top: 38,
              left: 12,
              right: 12,
              child: IgnorePointer(
                child: Container(
                  height: 68,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                      style: BorderStyle.solid,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            // The animated card itself.
            Positioned(
              top: 38,
              left: 12,
              right: 12,
              child: Transform.translate(
                offset: Offset(0, translateY),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: opacity,
                    child: _NotificationCard(color: color),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar();
  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: 26,
      child: Container(
        color: Colors.white.withValues(alpha: 0.02),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            Text(
              '9:41',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              children: [
                Icon(Icons.signal_cellular_alt, color: Colors.white60, size: 12),
                SizedBox(width: 4),
                Icon(Icons.wifi, color: Colors.white60, size: 12),
                SizedBox(width: 4),
                Icon(Icons.battery_full, color: Colors.white60, size: 13),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F2A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: color.withValues(alpha: 0.22),
            blurRadius: 32,
            spreadRadius: -6,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color, Color.lerp(color, Colors.black, 0.4)!],
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.notifications_active_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'New message',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Tap to open',
                    style: TextStyle(color: Colors.white60, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white30, size: 18),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Mini chart — one series, with playhead and current dot
// -----------------------------------------------------------------------------

class _MiniChart extends StatelessWidget {
  const _MiniChart({
    required this.samples,
    required this.maxTime,
    required this.elapsed,
    required this.running,
    required this.color,
    required this.currentValue,
    required this.onScrub,
  });

  final List<Offset> samples;
  final double maxTime;
  final double elapsed;
  final bool running;
  final Color color;
  final double currentValue;
  final ValueChanged<double> onScrub;

  // Plot offsets inside this widget. Outer padding (12, 10) + inner painter
  // padding (28 left, 8 right). Keep in sync with build() and the painter.
  static const _plotLeft = 12.0 + 28.0;
  static const _plotRightInset = 12.0 + 8.0;

  void _emit(BuildContext context, Offset local) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final width = box.size.width;
    final plotW = width - _plotLeft - _plotRightInset;
    if (plotW <= 0) return;
    final ratio = ((local.dx - _plotLeft) / plotW).clamp(0.0, 1.0);
    onScrub(ratio * maxTime);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _emit(context, d.localPosition),
        onPanStart: (d) => _emit(context, d.localPosition),
        onPanUpdate: (d) => _emit(context, d.localPosition),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF14141C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: CustomPaint(
            painter: _MiniChartPainter(
              samples: samples,
              maxTime: maxTime,
              elapsed: elapsed,
              running: running,
              color: color,
              currentValue: currentValue,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _MiniChartPainter extends CustomPainter {
  _MiniChartPainter({
    required this.samples,
    required this.maxTime,
    required this.elapsed,
    required this.running,
    required this.color,
    required this.currentValue,
  });

  final List<Offset> samples;
  final double maxTime;
  final double elapsed;
  final bool running;
  final Color color;
  final double currentValue;

  @override
  void paint(Canvas canvas, Size size) {
    const lp = 28.0;
    const bp = 18.0;
    const tp = 6.0;
    const rp = 8.0;

    final plotW = size.width - lp - rp;
    final plotH = size.height - tp - bp;
    final origin = Offset(lp, size.height - bp);

    double minY = -0.1;
    double maxY = 1.2;
    for (final p in samples) {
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
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 1;

    // y=0 and y=1 grid. y=1 is the "rest position" reference — anything above
    // it on the chart corresponds to the card overshooting past its target.
    final restLabel = TextPainter(
      text: TextSpan(
        text: 'rest',
        style: TextStyle(
          color: color.withValues(alpha: 0.65),
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final restY = yFor(1.0);
    restLabel.paint(
      canvas,
      Offset(
        origin.dx + plotW - restLabel.width - 2,
        restY - restLabel.height - 1,
      ),
    );
    for (final v in [0.0, 1.0]) {
      final y = yFor(v);
      canvas.drawLine(Offset(origin.dx, y), Offset(origin.dx + plotW, y), grid);
      final t = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(0),
          style: const TextStyle(color: Colors.white38, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(origin.dx - t.width - 4, y - t.height / 2));
    }

    // Axes.
    canvas.drawLine(origin, Offset(origin.dx + plotW, origin.dy), axis);
    canvas.drawLine(origin, Offset(origin.dx, tp), axis);

    // x-axis ticks.
    for (double t = 0; t <= maxTime + 0.001; t += 0.5) {
      final x = xFor(t);
      canvas.drawLine(Offset(x, origin.dy), Offset(x, origin.dy + 3), axis);
      final tp2 = TextPainter(
        text: TextSpan(
          text: '${t.toStringAsFixed(1)}s',
          style: const TextStyle(color: Colors.white38, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp2.paint(canvas, Offset(x - tp2.width / 2, origin.dy + 4));
    }

    if (samples.length < 2) return;

    // Dim full path.
    final dim = Path()..moveTo(xFor(samples.first.dx), yFor(samples.first.dy));
    for (var i = 1; i < samples.length; i++) {
      dim.lineTo(xFor(samples[i].dx), yFor(samples[i].dy));
    }
    canvas.drawPath(
      dim,
      Paint()
        ..color = color.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );

    // Bold completed portion.
    final cutoff = elapsed.clamp(0.0, maxTime);
    final bold = Path();
    bool started = false;
    for (var i = 0; i < samples.length; i++) {
      final p = samples[i];
      if (p.dx > cutoff) {
        if (i > 0) {
          final prev = samples[i - 1];
          final f = ((cutoff - prev.dx) / (p.dx - prev.dx)).clamp(0.0, 1.0);
          final iy = prev.dy + (p.dy - prev.dy) * f;
          if (started) {
            bold.lineTo(xFor(cutoff), yFor(iy));
          } else {
            bold.moveTo(xFor(cutoff), yFor(iy));
          }
        }
        break;
      }
      if (!started) {
        bold.moveTo(xFor(p.dx), yFor(p.dy));
        started = true;
      } else {
        bold.lineTo(xFor(p.dx), yFor(p.dy));
      }
    }
    canvas.drawPath(
      bold,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Playhead — shown whenever it's inside the timeline, not pinned to the end.
    if (cutoff < maxTime - 1e-3) {
      final px = xFor(cutoff);
      canvas.drawLine(
        Offset(px, tp),
        Offset(px, origin.dy),
        Paint()
          ..color = Colors.white.withValues(alpha: running ? 0.18 : 0.32)
          ..strokeWidth = 1,
      );
    }

    // Current dot.
    final dotX = xFor(cutoff);
    final dotY = yFor(currentValue);
    canvas.drawCircle(
      Offset(dotX, dotY),
      7,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    canvas.drawCircle(Offset(dotX, dotY), 4.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MiniChartPainter old) => true;
}

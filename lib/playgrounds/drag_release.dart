import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/controls.dart';

class DragReleaseScreen extends StatefulWidget {
  const DragReleaseScreen({super.key});

  @override
  State<DragReleaseScreen> createState() => _DragReleaseScreenState();
}

class _DragReleaseScreenState extends State<DragReleaseScreen>
    with SingleTickerProviderStateMixin {
  // Spring tunables.
  double _mass = 1.0;
  double _stiffness = 220.0;
  double _damping = 14.0;

  // Curve tunables.
  double _tweenDurationMs = 700;
  String _selectedCurveKey = 'easeOutCubic';

  final Map<String, Curve> _curves = const {
    'linear': Curves.linear,
    'easeInOut': Curves.easeInOut,
    'easeOutCubic': Curves.easeOutCubic,
    'easeOutQuint': Curves.easeOutQuint,
    'elasticOut': Curves.elasticOut,
  };

  static const _springColor = Color(0xFF7C5CFF);
  static const _curveColor = Color(0xFFFBBF24);
  static const _cardWidth = 140.0;
  static const _cardHeight = 72.0;

  // Layout — computed on first frame.
  Offset? _restSpring;
  Offset? _restCurve;

  // Display state.
  Offset _displaySpring = Offset.zero;
  Offset _displayCurve = Offset.zero;

  // Drag state.
  bool _isDragging = false;
  Offset _dragOrigin = Offset.zero;
  Offset _dragDelta = Offset.zero;

  // Last release velocity (for display).
  Offset _lastReleaseVelocity = Offset.zero;
  bool _hasReleased = false;

  // Spring physics (X and Y independent).
  SpringSimulation? _springX;
  SpringSimulation? _springY;
  double _springStart = 0;

  // Curve state.
  Offset _curveStart = Offset.zero;
  Offset _curveTarget = Offset.zero;
  double _curveRestart = 0;

  // Trails.
  final List<_TrailPoint> _springTrail = [];
  final List<_TrailPoint> _curveTrail = [];
  static const _trailLife = 1.2;

  // Post-release trajectory samples for the live chart.
  static const _chartDuration = 3.0;
  final List<_Sample> _postSamples = [];
  double _releaseAt = -1;
  Offset _releaseDir = const Offset(0, 1);

  late final Ticker _ticker;
  double _now = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  SpringDescription _desc() => SpringDescription(
        mass: _mass,
        stiffness: _stiffness,
        damping: _damping,
      );

  void _aimSpringAt(Offset target) {
    if (_restSpring == null) return;
    final tS = _now - _springStart;
    final curX = _springX?.x(tS) ?? _displaySpring.dx;
    final curY = _springY?.x(tS) ?? _displaySpring.dy;
    final velX = _springX?.dx(tS) ?? 0;
    final velY = _springY?.dx(tS) ?? 0;
    final desc = _desc();
    _springX = SpringSimulation(desc, curX, target.dx, velX);
    _springY = SpringSimulation(desc, curY, target.dy, velY);
    _springStart = _now;
  }

  void _aimCurveAt(Offset target) {
    _curveStart = _displayCurve;
    _curveTarget = target;
    _curveRestart = _now;
  }

  void _onTick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;

    if (_restSpring != null) {
      final tS = _now - _springStart;
      _displaySpring = Offset(
        _springX?.x(tS) ?? _restSpring!.dx,
        _springY?.x(tS) ?? _restSpring!.dy,
      );

      final cT = _now - _curveRestart;
      final p = (cT / (_tweenDurationMs / 1000)).clamp(0.0, 1.0);
      final eased = _curves[_selectedCurveKey]!.transform(p);
      _displayCurve = Offset.lerp(_curveStart, _curveTarget, eased)!;
    }

    if (_restSpring != null) {
      _springTrail.add(_TrailPoint(_displaySpring, _now));
      _curveTrail.add(_TrailPoint(_displayCurve, _now));
      _springTrail.removeWhere((p) => _now - p.time > _trailLife);
      _curveTrail.removeWhere((p) => _now - p.time > _trailLife);
    }

    if (_hasReleased && !_isDragging && _releaseAt >= 0) {
      final dt = _now - _releaseAt;
      if (dt <= _chartDuration) {
        final ds = _displaySpring - _restSpring!;
        final dc = _displayCurve - _restCurve!;
        final ss = ds.dx * _releaseDir.dx + ds.dy * _releaseDir.dy;
        final cs = dc.dx * _releaseDir.dx + dc.dy * _releaseDir.dy;
        _postSamples.add(_Sample(dt, ss, cs));
      }
    }

    setState(() {});
  }

  void _onPanStart(DragStartDetails details) {
    if (_restSpring == null) return;
    setState(() {
      _isDragging = true;
      _dragOrigin = details.localPosition;
      _dragDelta = Offset.zero;
      _hasReleased = false;
      _postSamples.clear();
      _releaseAt = -1;
      _aimSpringAt(_restSpring!);
      _aimCurveAt(_restCurve!);
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!_isDragging || _restSpring == null) return;
    setState(() {
      _dragDelta = details.localPosition - _dragOrigin;
      _aimSpringAt(_restSpring! + _dragDelta);
      _aimCurveAt(_restCurve! + _dragDelta);
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (!_isDragging || _restSpring == null) return;
    _isDragging = false;

    final v = details.velocity.pixelsPerSecond;
    _lastReleaseVelocity = v;
    _hasReleased = true;

    // Pick the projection axis for the chart: prefer cursor release direction;
    // fall back to the displacement vector of the spring card.
    final speed = v.distance;
    if (speed > 5) {
      _releaseDir = Offset(v.dx / speed, v.dy / speed);
    } else {
      final d = _displaySpring - _restSpring!;
      final dl = d.distance;
      _releaseDir = dl > 0 ? Offset(d.dx / dl, d.dy / dl) : const Offset(0, 1);
    }
    _postSamples.clear();
    _releaseAt = _now;

    // Aim both back at rest. Spring picks up its CURRENT velocity (whatever
    // it has from the chase), curve resets to zero velocity as always.
    _aimSpringAt(_restSpring!);
    _aimCurveAt(_restCurve!);

    setState(() {});
  }

  void _onPanCancel() {
    if (!_isDragging || _restSpring == null) return;
    _onPanEnd(DragEndDetails(velocity: Velocity.zero));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Drag & release')),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > 980;
          final canvas = _buildCanvas();
          final controls = _buildControls();
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: canvas),
                Container(width: 1, color: Colors.white10),
                SizedBox(width: 340, child: controls),
              ],
            );
          }
          return ListView(
            children: [
              SizedBox(height: 520, child: canvas),
              const Divider(height: 1, color: Colors.white10),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _buildCanvas() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _canvasContainer()),
          const SizedBox(height: 12),
          SizedBox(height: 150, child: _releaseChart()),
        ],
      ),
    );
  }

  Widget _canvasContainer() {
    return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF14141C),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: LayoutBuilder(
            builder: (context, c) {
              if (_restSpring == null) {
                final w = c.maxWidth;
                final h = c.maxHeight;
                _restSpring = Offset(w * 0.30, h * 0.50);
                _restCurve = Offset(w * 0.70, h * 0.50);
                _displaySpring = _restSpring!;
                _displayCurve = _restCurve!;
                _curveStart = _restCurve!;
                _curveTarget = _restCurve!;
              }
              return MouseRegion(
                cursor: _isDragging
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.grab,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: _onPanStart,
                  onPanUpdate: _onPanUpdate,
                  onPanEnd: _onPanEnd,
                  onPanCancel: _onPanCancel,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CanvasPainter(
                            restSpring: _restSpring!,
                            restCurve: _restCurve!,
                            springTrail: _springTrail,
                            curveTrail: _curveTrail,
                            springColor: _springColor,
                            curveColor: _curveColor,
                            now: _now,
                            trailLife: _trailLife,
                            cardWidth: _cardWidth,
                            cardHeight: _cardHeight,
                          ),
                        ),
                      ),
                      _PositionedCard(
                        position: _displaySpring,
                        label: 'SPRING',
                        color: _springColor,
                        width: _cardWidth,
                        height: _cardHeight,
                      ),
                      _PositionedCard(
                        position: _displayCurve,
                        label: 'CURVE',
                        color: _curveColor,
                        width: _cardWidth,
                        height: _cardHeight,
                      ),
                      Positioned(
                        left: 16,
                        bottom: 16,
                        child: Text(
                          _isDragging
                              ? 'Spring tracks your cursor smoothly; curve stutters to catch up'
                              : 'Drag your cursor — the cards chase it. Release to settle.',
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ),
                      if (_hasReleased)
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: _VelocityChip(velocity: _lastReleaseVelocity),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
    );
  }

  Widget _releaseChart() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14141C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: _hasReleased
          ? CustomPaint(
              painter: _ReleasePainter(
                samples: _postSamples,
                springColor: _springColor,
                curveColor: _curveColor,
                duration: _chartDuration,
              ),
              child: const SizedBox.expand(),
            )
          : Center(
              child: Text(
                'Drag and release a card to record its return trajectory',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 12,
                ),
              ),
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
                  onTap: () => setState(() => _selectedCurveKey = entry.key),
                ),
            ],
          ),
          AppSlider(
            label: 'Tween duration',
            value: _tweenDurationMs,
            min: 100,
            max: 2000,
            valueLabel: '${_tweenDurationMs.round()} ms',
            onChanged: (v) => setState(() => _tweenDurationMs = v),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Spring'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Mass',
            value: _mass,
            min: 0.1,
            max: 5,
            onChanged: (v) => setState(() => _mass = v),
          ),
          AppSlider(
            label: 'Stiffness',
            value: _stiffness,
            min: 1,
            max: 800,
            onChanged: (v) => setState(() => _stiffness = v),
          ),
          AppSlider(
            label: 'Damping',
            value: _damping,
            min: 0,
            max: 80,
            onChanged: (v) => setState(() => _damping = v),
          ),
          const SizedBox(height: 8),
          SpringRatioBadge(
            mass: _mass,
            stiffness: _stiffness,
            damping: _damping,
          ),
          const SizedBox(height: 16),
          const SectionLabel('Spring presets'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PresetChip(
                label: 'Snappy',
                onTap: () => setState(() {
                  _mass = 1;
                  _stiffness = 380;
                  _damping = 26;
                }),
              ),
              PresetChip(
                label: 'Bouncy',
                onTap: () => setState(() {
                  _mass = 1;
                  _stiffness = 220;
                  _damping = 8;
                }),
              ),
              PresetChip(
                label: 'Loose',
                onTap: () => setState(() {
                  _mass = 1.4;
                  _stiffness = 150;
                  _damping = 10;
                }),
              ),
              PresetChip(
                label: 'Stiff',
                onTap: () => setState(() {
                  _mass = 1;
                  _stiffness = 500;
                  _damping = 40;
                }),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const ExplainerCard(
            body:
                'Cursor is the target. The spring tracks it via continuous '
                'SpringSimulation re-targets that inherit velocity, so it '
                'sweeps smoothly along your gesture path. The curve re-targets '
                'too but loses its velocity every frame, so it stutters and '
                'lags. On release, target switches to rest — spring keeps its '
                'current velocity into the return, curve restarts from zero.',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Visual atoms
// -----------------------------------------------------------------------------

class _PositionedCard extends StatelessWidget {
  const _PositionedCard({
    required this.position,
    required this.label,
    required this.color,
    required this.width,
    required this.height,
  });

  final Offset position;
  final String label;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: position.dx - width / 2,
      top: position.dy - height / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color, Color.lerp(color, Colors.black, 0.4)!],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 22,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 28,
                spreadRadius: -4,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _VelocityChip extends StatelessWidget {
  const _VelocityChip({required this.velocity});
  final Offset velocity;

  @override
  Widget build(BuildContext context) {
    final speed = velocity.distance;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        'release |v| = ${speed.toStringAsFixed(0)} px/s',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Background painter — grid, rest outlines, trails
// -----------------------------------------------------------------------------

class _TrailPoint {
  _TrailPoint(this.pos, this.time);
  final Offset pos;
  final double time;
}

class _Sample {
  _Sample(this.t, this.spring, this.curve);
  final double t;
  final double spring;
  final double curve;
}

class _ReleasePainter extends CustomPainter {
  _ReleasePainter({
    required this.samples,
    required this.springColor,
    required this.curveColor,
    required this.duration,
  });

  final List<_Sample> samples;
  final Color springColor;
  final Color curveColor;
  final double duration;

  @override
  void paint(Canvas canvas, Size size) {
    const lp = 40.0;
    const bp = 22.0;
    const tp = 8.0;
    const rp = 10.0;

    final plotW = size.width - lp - rp;
    final plotH = size.height - tp - bp;
    final origin = Offset(lp, size.height - bp);

    double minY = -1;
    double maxY = 1;
    for (final s in samples) {
      if (s.spring < minY) minY = s.spring;
      if (s.spring > maxY) maxY = s.spring;
      if (s.curve < minY) minY = s.curve;
      if (s.curve > maxY) maxY = s.curve;
    }
    final span = (maxY - minY).abs() < 1 ? 1.0 : (maxY - minY);
    final pad = span * 0.12;
    minY -= pad;
    maxY += pad;
    final ySpan = maxY - minY;

    double xFor(double t) => origin.dx + (t / duration) * plotW;
    double yFor(double v) => origin.dy - ((v - minY) / ySpan) * plotH;

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 1;

    // Rest line (y = 0).
    final restY = yFor(0);
    canvas.drawLine(
      Offset(origin.dx, restY),
      Offset(origin.dx + plotW, restY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..strokeWidth = 1,
    );
    final restLabel = TextPainter(
      text: const TextSpan(
        text: 'rest',
        style: TextStyle(
          color: Colors.white54,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    restLabel.paint(
      canvas,
      Offset(origin.dx + plotW - restLabel.width - 4, restY - restLabel.height - 1),
    );

    // X axis ticks.
    for (double t = 0; t <= duration + 1e-3; t += 0.5) {
      final x = xFor(t);
      canvas.drawLine(Offset(x, origin.dy), Offset(x, origin.dy + 3), axis);
      final tl = TextPainter(
        text: TextSpan(
          text: '${t.toStringAsFixed(1)}s',
          style: const TextStyle(color: Colors.white38, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tl.paint(canvas, Offset(x - tl.width / 2, origin.dy + 4));
    }

    // Y axis label.
    final yLab = TextPainter(
      text: const TextSpan(
        text: 'px from rest',
        style: TextStyle(color: Colors.white38, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(8, origin.dy - plotH / 2 + yLab.width / 2);
    canvas.rotate(-1.5707963267948966);
    yLab.paint(canvas, Offset.zero);
    canvas.restore();

    // Y bounds labels (rounded to integers).
    for (final v in [maxY - pad, minY + pad]) {
      final y = yFor(v);
      canvas.drawLine(Offset(origin.dx, y), Offset(origin.dx + plotW, y), grid);
      final tl = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(0),
          style: const TextStyle(color: Colors.white38, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tl.paint(canvas, Offset(origin.dx - tl.width - 4, y - tl.height / 2));
    }

    // Axes.
    canvas.drawLine(origin, Offset(origin.dx + plotW, origin.dy), axis);
    canvas.drawLine(origin, Offset(origin.dx, tp), axis);

    if (samples.length < 2) return;

    void drawSeries(double Function(_Sample) get, Color color) {
      final path = Path()..moveTo(xFor(samples.first.t), yFor(get(samples.first)));
      for (var i = 1; i < samples.length; i++) {
        final s = samples[i];
        path.lineTo(xFor(s.t), yFor(get(s)));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      // Head dot at latest sample.
      final last = samples.last;
      canvas.drawCircle(
        Offset(xFor(last.t), yFor(get(last))),
        4,
        Paint()..color = color,
      );
    }

    drawSeries((s) => s.curve, curveColor);
    drawSeries((s) => s.spring, springColor);
  }

  @override
  bool shouldRepaint(covariant _ReleasePainter old) => true;
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.restSpring,
    required this.restCurve,
    required this.springTrail,
    required this.curveTrail,
    required this.springColor,
    required this.curveColor,
    required this.now,
    required this.trailLife,
    required this.cardWidth,
    required this.cardHeight,
  });

  final Offset restSpring;
  final Offset restCurve;
  final List<_TrailPoint> springTrail;
  final List<_TrailPoint> curveTrail;
  final Color springColor;
  final Color curveColor;
  final double now;
  final double trailLife;
  final double cardWidth;
  final double cardHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.025)
      ..strokeWidth = 1;
    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    _drawRestOutline(canvas, restSpring, springColor);
    _drawRestOutline(canvas, restCurve, curveColor);

    _drawTrail(canvas, curveTrail, curveColor);
    _drawTrail(canvas, springTrail, springColor);
  }

  void _drawRestOutline(Canvas canvas, Offset center, Color color) {
    final rect = Rect.fromCenter(
      center: center,
      width: cardWidth,
      height: cardHeight,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16));
    final dashed = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(rrect, dashed);
    final label = TextPainter(
      text: TextSpan(
        text: 'rest',
        style: TextStyle(
          color: color.withValues(alpha: 0.55),
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(
      canvas,
      Offset(
        rect.left + 6,
        rect.top - label.height - 4,
      ),
    );
  }

  void _drawTrail(Canvas canvas, List<_TrailPoint> pts, Color color) {
    if (pts.length < 2) return;
    for (int i = 1; i < pts.length; i++) {
      final age = (now - pts[i].time) / trailLife;
      final alpha = (1 - age).clamp(0.0, 1.0) * 0.5;
      if (alpha <= 0.01) continue;
      canvas.drawLine(
        pts[i - 1].pos,
        pts[i].pos,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter old) => true;
}

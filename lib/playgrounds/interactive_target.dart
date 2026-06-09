import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/controls.dart';

class InteractiveTargetScreen extends StatefulWidget {
  const InteractiveTargetScreen({super.key});

  @override
  State<InteractiveTargetScreen> createState() =>
      _InteractiveTargetScreenState();
}

class _InteractiveTargetScreenState extends State<InteractiveTargetScreen>
    with SingleTickerProviderStateMixin {
  // Tunables.
  double _mass = 1.0;
  double _stiffness = 260.0;
  double _damping = 22.0;
  double _tweenDurationMs = 700;
  String _selectedCurveKey = 'easeOutCubic';

  final Map<String, Curve> _curves = const {
    'linear': Curves.linear,
    'easeInOut': Curves.easeInOut,
    'easeOutCubic': Curves.easeOutCubic,
    'easeOutQuint': Curves.easeOutQuint,
    'elasticOut': Curves.elasticOut,
  };

  // Target state.
  Offset _target = const Offset(220, 200);
  bool _autoWander = false;
  double _wanderStart = 0;
  Offset _wanderCenter = const Offset(220, 200);

  // Spring state — independent X and Y simulations.
  SpringSimulation? _springX;
  SpringSimulation? _springY;
  double _springRestart = 0;
  Offset _springPos = const Offset(220, 200);

  // Curve state — restart-from-current-pos on every target change.
  Offset _curveStart = const Offset(220, 200);
  Offset _curvePos = const Offset(220, 200);
  double _curveRestart = 0;

  late final Ticker _ticker;
  double _now = 0;

  final List<_TrailPoint> _springTrail = [];
  final List<_TrailPoint> _curveTrail = [];
  static const _trailLife = 1.0;

  static const _springColor = Color(0xFF7C5CFF);
  static const _curveColor = Color(0xFFFBBF24);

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

  void _setTarget(Offset newTarget, {bool fromUser = true}) {
    if (fromUser && _autoWander) _autoWander = false;

    final tS = _now - _springRestart;
    final curX = _springX?.x(tS) ?? _springPos.dx;
    final curY = _springY?.x(tS) ?? _springPos.dy;
    final velX = _springX?.dx(tS) ?? 0;
    final velY = _springY?.dx(tS) ?? 0;

    final desc = _desc();
    _springX = SpringSimulation(desc, curX, newTarget.dx, velX);
    _springY = SpringSimulation(desc, curY, newTarget.dy, velY);
    _springRestart = _now;

    _curveStart = _curvePos;
    _curveRestart = _now;
    _target = newTarget;
  }

  void _onTick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;

    if (_autoWander) {
      final dt = _now - _wanderStart;
      const r = 130.0;
      final wanderTarget = _wanderCenter +
          Offset(math.sin(dt * 0.9) * r, math.cos(dt * 1.35) * r * 0.7);
      _setTarget(wanderTarget, fromUser: false);
    }

    final tS = _now - _springRestart;
    final sx = _springX?.x(tS) ?? _target.dx;
    final sy = _springY?.x(tS) ?? _target.dy;
    _springPos = Offset(sx, sy);

    final cT = _now - _curveRestart;
    final p = (cT / (_tweenDurationMs / 1000)).clamp(0.0, 1.0);
    final eased = _curves[_selectedCurveKey]!.transform(p);
    _curvePos = Offset.lerp(_curveStart, _target, eased)!;

    _springTrail.add(_TrailPoint(_springPos, _now));
    _curveTrail.add(_TrailPoint(_curvePos, _now));
    _springTrail.removeWhere((p) => _now - p.time > _trailLife);
    _curveTrail.removeWhere((p) => _now - p.time > _trailLife);

    setState(() {});
  }

  void _clearTrails() {
    setState(() {
      _springTrail.clear();
      _curveTrail.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chase the target')),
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
              SizedBox(height: 500, child: canvas),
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
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF14141C),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: LayoutBuilder(
            builder: (context, c) {
              if (_springX == null) {
                final center = Offset(c.maxWidth / 2, c.maxHeight / 2);
                _target = center;
                _springPos = _curvePos = _curveStart = center;
                _wanderCenter = center;
              }
              return MouseRegion(
                cursor: SystemMouseCursors.precise,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (d) => _setTarget(d.localPosition),
                  onPanUpdate: (d) => _setTarget(d.localPosition),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ChasePainter(
                            target: _target,
                            springPos: _springPos,
                            curvePos: _curvePos,
                            springTrail: _springTrail,
                            curveTrail: _curveTrail,
                            springColor: _springColor,
                            curveColor: _curveColor,
                            now: _now,
                            trailLife: _trailLife,
                          ),
                        ),
                      ),
                      const Positioned(
                        left: 16,
                        bottom: 16,
                        child: Text(
                          'Click anywhere — both dots chase the target.\n'
                          'Drag rapidly to see how the curve falls behind.',
                          style: TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _autoWander,
            activeThumbColor: _springColor,
            title: const Text(
              'Auto wander',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Target traces a Lissajous figure',
              style: TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
            onChanged: (v) {
              setState(() {
                _autoWander = v;
                _wanderStart = _now;
                _wanderCenter = _target;
              });
            },
          ),
          const SizedBox(height: 12),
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
                label: 'Critical',
                onTap: () => setState(() {
                  _mass = 1;
                  _stiffness = 300;
                  _damping = 34.6;
                }),
              ),
              PresetChip(
                label: 'Sluggish',
                onTap: () => setState(() {
                  _mass = 2;
                  _stiffness = 120;
                  _damping = 36;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _clearTrails,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Clear trails'),
          ),
          const SizedBox(height: 12),
          const ExplainerCard(
            body:
                'When the target changes, the spring is rebuilt with the dot\'s '
                'current position AND its current velocity — so it bends '
                'smoothly into the new direction. The curve is rebuilt with '
                'zero velocity every time, so it has to re-accelerate from '
                'standstill. With Auto wander on, the curve falls visibly '
                'behind because every frame restarts its tween from '
                'progress 0.',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------

class _TrailPoint {
  _TrailPoint(this.pos, this.time);
  final Offset pos;
  final double time;
}

class _ChasePainter extends CustomPainter {
  _ChasePainter({
    required this.target,
    required this.springPos,
    required this.curvePos,
    required this.springTrail,
    required this.curveTrail,
    required this.springColor,
    required this.curveColor,
    required this.now,
    required this.trailLife,
  });

  final Offset target;
  final Offset springPos;
  final Offset curvePos;
  final List<_TrailPoint> springTrail;
  final List<_TrailPoint> curveTrail;
  final Color springColor;
  final Color curveColor;
  final double now;
  final double trailLife;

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

    _drawTarget(canvas);
    _drawTrail(canvas, curveTrail, curveColor);
    _drawTrail(canvas, springTrail, springColor);
    _drawDot(canvas, curvePos, curveColor, label: 'curve');
    _drawDot(canvas, springPos, springColor, label: 'spring');
  }

  void _drawTarget(Canvas canvas) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(target, 16, p);
    canvas.drawCircle(target, 4, Paint()..color = Colors.white70);
    canvas.drawLine(target.translate(-22, 0), target.translate(-12, 0), p);
    canvas.drawLine(target.translate(12, 0), target.translate(22, 0), p);
    canvas.drawLine(target.translate(0, -22), target.translate(0, -12), p);
    canvas.drawLine(target.translate(0, 12), target.translate(0, 22), p);
  }

  void _drawTrail(Canvas canvas, List<_TrailPoint> pts, Color color) {
    if (pts.length < 2) return;
    for (int i = 1; i < pts.length; i++) {
      final age = (now - pts[i].time) / trailLife;
      final alpha = (1 - age).clamp(0.0, 1.0) * 0.55;
      if (alpha <= 0.01) continue;
      canvas.drawLine(
        pts[i - 1].pos,
        pts[i].pos,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawDot(
    Canvas canvas,
    Offset center,
    Color color, {
    String? label,
  }) {
    canvas.drawCircle(
      center,
      15,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, 9, Paint()..color = color);
    canvas.drawCircle(
      center,
      9,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    if (label != null) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center.translate(-tp.width / 2, -28));
    }
  }

  @override
  bool shouldRepaint(covariant _ChasePainter old) => true;
}

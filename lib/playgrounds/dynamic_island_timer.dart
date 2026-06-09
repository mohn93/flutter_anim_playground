import 'dart:math' as math;

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/controls.dart';

// ---------------------------------------------------------------------------
// Pure helpers (unit-tested)
// ---------------------------------------------------------------------------

/// Minutes represented by a horizontal scroll [offset], given [tickSpacing] px
/// between adjacent minute ticks. Higher offset = higher value.
double minutesForOffset(double offset, double tickSpacing) {
  if (tickSpacing <= 0) return 0;
  return offset / tickSpacing;
}

/// Inverse of [minutesForOffset].
double offsetForMinutes(double minutes, double tickSpacing) =>
    minutes * tickSpacing;

/// Projects a friction-decelerated flick from [currentMinutes] moving at
/// [velocityMinPerSec] (positive = value increasing), rounds to the nearest
/// whole minute, and clamps to `[0, maxMinutes]`. [friction] > 0; larger
/// values throw less far.
int snapTargetMinute(
  double currentMinutes,
  double velocityMinPerSec,
  double friction,
  int maxMinutes,
) {
  final f = friction <= 0 ? 1.0 : friction;
  final projected = currentMinutes + velocityMinPerSec / f;
  return projected.clamp(0.0, maxMinutes.toDouble()).round();
}

/// Formats whole [minutes] as the timer readout, e.g. 15 -> "15:00".
String formatTimer(int minutes) => '$minutes:00';

/// The minutes the centre swept across moving from [from] to [to], exclusive of
/// [from] and inclusive of [to], in travel order and clamped to `[0, max]`.
/// Lets fast motion flash every bar it passes, not just the one it lands on.
List<int> minutesCrossed(int from, int to, int max) {
  if (to == from) return const [];
  final step = to > from ? 1 : -1;
  final out = <int>[];
  for (var m = from + step;; m += step) {
    if (m >= 0 && m <= max) out.add(m);
    if (m == to) break;
  }
  return out;
}

// ---------------------------------------------------------------------------
// Accent palette
// ---------------------------------------------------------------------------

class _Accent {
  const _Accent(
      this.name, this.center, this.mid, this.dim, this.readout, this.spike);
  final String name;
  final Color center; // brightest, centered tick
  final Color mid; // body ticks
  final Color dim; // far/faded ticks
  final Color readout; // big number + Start Timer + pointer
  final Color spike; // transient flash colour as a tick enters the selection
}

const _accents = <_Accent>[
  _Accent('Amber', Color(0xFFFFE24D), Color(0xFFFF7A18), Color(0xFF855636),
      Color(0xFFFFA033), Color(0xFFFFF6D0)),
  _Accent('Cyan', Color(0xFFCFF6FF), Color(0xFF35C4FF), Color(0xFF355A82),
      Color(0xFF53C9FF), Color(0xFFF0FBFF)),
  _Accent('Mint', Color(0xFFD7FFEC), Color(0xFF34D399), Color(0xFF316E54),
      Color(0xFF5BE5AE), Color(0xFFF0FFF8)),
];

// ---------------------------------------------------------------------------
// Flash envelope — a tick that crosses into the selection spikes bright then
// springs back. Pure + testable. Returns 0 outside the active window.
// ---------------------------------------------------------------------------

// The flash pulse is negligible past ~7×tau.
double flashWindow(double tau) => tau * 7.0;

double flashEnv(double t, {double tau = 0.15}) {
  if (t <= 0 || t >= flashWindow(tau)) return 0;
  // Smooth "alpha function" swell: rises to [peak] at t = tau, then eases back
  // down — a soft glow pulse rather than a sharp thunder flash. Smaller tau =
  // faster.
  const peak = 1.1;
  final x = t / tau;
  return peak * x * math.exp(1 - x);
}

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class DynamicIslandTimerScreen extends StatefulWidget {
  const DynamicIslandTimerScreen({super.key});

  @override
  State<DynamicIslandTimerScreen> createState() =>
      _DynamicIslandTimerScreenState();
}

class _DynamicIslandTimerScreenState extends State<DynamicIslandTimerScreen>
    with SingleTickerProviderStateMixin {
  // Tunable params.
  double _tickSpacing = 16;
  int _maxMinutes = 60;
  double _glowSpread = 2.5;
  double _glowIntensity = 1.0;
  double _flashSpeed = 1.0; // higher = faster entering-bar flash
  double _glowStrength = 1.0; // multiplies the entering-bar glow
  double _cometStagger = 0.06; // s; time spread of a fast multi-bar flash
  bool _snap = true;
  double _stiffness = 141;
  double _damping = 35.77;
  double _friction = 8;
  int _accentIndex = 0;

  // Motion state. The ticker runs for the lifetime of the screen and provides
  // a single monotonic clock (`_now`); sim / sweep / flash timestamps are all
  // taken relative to it, so a flash keeps animating after the dial settles.
  double _offset = 0;
  late final Ticker _ticker;
  double _now = 0;
  Simulation? _sim;
  double _simStart = 0;
  bool _sweeping = false;
  double _sweepStart = 0;
  static const _sweepDuration = 4.0;

  // minute -> _now timestamp at which it crossed into the selection.
  final Map<int, double> _flash = {};
  int _lastSelected = 0;
  // Chevron detent: it gets pushed down while the dial moves and springs back
  // to rest once the motion settles. A spring-damper chases a target dip that
  // grows with the dial's frame-to-frame speed.
  double _chevDy = 0; // current displacement (px, + = down)
  double _chevVel = 0; // px/s
  double _prevOffset = 0;
  double _prevNow = 0;
  static const _pointerMaxDip = 9.0; // px held down at full speed
  static const _pointerSpeedScale = 600.0; // px/s mapping to ~63% of max dip

  double get _minOffset => 0;
  double get _maxOffset =>
      offsetForMinutes(_maxMinutes.toDouble(), _tickSpacing);
  double get _minutes =>
      minutesForOffset(_offset, _tickSpacing).clamp(0.0, _maxMinutes.toDouble());
  int get _selectedMinute =>
      (_offset / _tickSpacing).round().clamp(0, _maxMinutes);
  double get _flashTau => 0.15 / _flashSpeed;
  _Accent get _accent => _accents[_accentIndex];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _offset = offsetForMinutes(15, _tickSpacing);
    _lastSelected = _selectedMinute;
    _prevOffset = _offset;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _cancelMotion() {
    _sim = null;
    _sweeping = false;
  }

  /// Flash every minute the centre swept across since the last frame (not just
  /// the one it landed on — fast motion would otherwise skip bars), staggered
  /// slightly so a quick sweep reads as a travelling comet. A minute won't
  /// re-trigger while its previous flash is still alive, which stops the strobe
  /// when a spring rings back and forth across a boundary.
  void _markSelection() {
    final sel = _selectedMinute;
    if (sel == _lastSelected) return;
    final crossed = minutesCrossed(_lastSelected, sel, _maxMinutes);
    final n = crossed.length;
    final spread = math.min(_cometStagger, n * _cometStagger / 5);
    for (var i = 0; i < n; i++) {
      final m = crossed[i];
      final frac = n == 1 ? 1.0 : i / (n - 1); // first crossed = oldest
      // First crossing swells in from zero. A re-cross while it's still glowing
      // refreshes it to peak — not skipped (which read as a missing glow when
      // wiggling fast) and not reset to zero (which would dip dark = strobe).
      _flash[m] =
          _flash.containsKey(m) ? _now - _flashTau : _now - spread * (1 - frac);
    }
    _lastSelected = sel;
  }

  double get _pointerDy => _chevDy;

  void _onTick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;

    var moving = false;
    if (_sweeping) {
      final t = _now - _sweepStart;
      final phase = (t / _sweepDuration).clamp(0.0, 1.0);
      final tri = 1 - (2 * phase - 1).abs(); // 0 -> 1 -> 0
      final eased = Curves.easeInOut.transform(tri);
      _offset = _minOffset + (_maxOffset - _minOffset) * eased;
      moving = true;
      if (phase >= 1.0) {
        _sweeping = false;
        _offset = offsetForMinutes(_selectedMinute.toDouble(), _tickSpacing);
      }
    } else if (_sim != null) {
      final t = _now - _simStart;
      var x = _sim!.x(t);
      var done = _sim!.isDone(t);
      if (x <= _minOffset) {
        x = _minOffset;
        done = true;
      }
      if (x >= _maxOffset) {
        x = _maxOffset;
        done = true;
      }
      _offset = x;
      moving = true;
      if (done) {
        _sim = null;
        if (_snap) {
          _offset = offsetForMinutes(_selectedMinute.toDouble(), _tickSpacing);
        }
      }
    }

    _markSelection();
    _flash.removeWhere((_, t0) => _now - t0 >= flashWindow(_flashTau));

    // Chevron spring: the rest target grows with the dial's speed, so it holds
    // down while moving fast and springs back to place when the motion settles.
    final dt = (_now - _prevNow).clamp(1 / 240, 1 / 30);
    final speedPx = (_offset - _prevOffset).abs() / dt;
    _prevOffset = _offset;
    _prevNow = _now;
    final target =
        _pointerMaxDip * (1 - math.exp(-speedPx / _pointerSpeedScale));
    const chevK = 240.0, chevC = 24.0; // stiffness, damping (underdamped)
    _chevVel += ((target - _chevDy) * chevK - _chevVel * chevC) * dt;
    _chevDy += _chevVel * dt;

    final chevActive = _chevDy.abs() > 0.05 || _chevVel.abs() > 0.05;
    if (moving || _flash.isNotEmpty || chevActive) setState(() {});
  }

  void _onPanStart(DragStartDetails d) => _cancelMotion();

  void _onPanUpdate(DragUpdateDetails d) {
    setState(() {
      _offset = (_offset - d.delta.dx).clamp(_minOffset, _maxOffset);
      _markSelection();
    });
  }

  void _onPanEnd(DragEndDetails d) {
    final velPx = -d.velocity.pixelsPerSecond.dx; // offset-domain px/s
    final velMin = velPx / _tickSpacing;
    final double target;
    if (_snap) {
      target = offsetForMinutes(
        snapTargetMinute(_minutes, velMin, _friction, _maxMinutes).toDouble(),
        _tickSpacing,
      );
    } else {
      final f = _friction <= 0 ? 1.0 : _friction;
      final projected =
          (_minutes + velMin / f).clamp(0.0, _maxMinutes.toDouble());
      target = offsetForMinutes(projected, _tickSpacing);
    }
    _startSpring(target, velPx);
  }

  void _startSpring(double target, double velocityPx) {
    _cancelMotion();
    final spring =
        SpringDescription(mass: 1, stiffness: _stiffness, damping: _damping);
    _sim = SpringSimulation(
      spring,
      _offset,
      target.clamp(_minOffset, _maxOffset),
      velocityPx,
    );
    _simStart = _now;
  }

  void _runSweep() {
    _cancelMotion();
    _sweeping = true;
    _sweepStart = _now;
    setState(() {});
  }

  void _setMinutes(double m) {
    _cancelMotion();
    setState(() {
      _offset = offsetForMinutes(
        m.clamp(0.0, _maxMinutes.toDouble()),
        _tickSpacing,
      );
      _markSelection();
    });
  }

  /// Applies a param change while keeping the currently centered minute centered.
  void _setParam(VoidCallback apply) {
    final current = _minutes;
    _cancelMotion();
    setState(() {
      apply();
      _offset = offsetForMinutes(
        current.clamp(0.0, _maxMinutes.toDouble()),
        _tickSpacing,
      );
      _lastSelected = _selectedMinute;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dynamic Island timer'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _runSweep,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Sweep'),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > 1100;
          final preview = _buildPreview();
          final controls = _buildControls();
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: preview),
                Container(width: 1, color: Colors.white10),
                SizedBox(width: 340, child: controls),
              ],
            );
          }
          return ListView(
            children: [
              SizedBox(height: 420, child: preview),
              const Divider(height: 1, color: Colors.white10),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _buildPreview() {
    return Container(
      color: const Color(0xFF050507),
      child: Center(
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            child: _DynamicIsland(
              offset: _offset,
              tickSpacing: _tickSpacing,
              maxMinutes: _maxMinutes,
              glowSpread: _glowSpread,
              glowIntensity: _glowIntensity,
              accent: _accent,
              minutes: _minutes,
              now: _now,
              flash: _flash,
              flashTau: _flashTau,
              glowStrength: _glowStrength,
              pointerDy: _pointerDy,
            ),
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
          const SectionLabel('Value'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Minutes',
            value: _minutes,
            min: 0,
            max: _maxMinutes.toDouble(),
            valueLabel: formatTimer(_minutes.round()),
            onChanged: _setMinutes,
          ),
          AppSlider(
            label: 'Max minutes',
            value: _maxMinutes.toDouble(),
            min: 10,
            max: 120,
            valueLabel: '$_maxMinutes',
            onChanged: (v) => _setParam(() => _maxMinutes = v.round()),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Dial'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Tick spacing',
            value: _tickSpacing,
            min: 8,
            max: 36,
            valueLabel: '${_tickSpacing.round()} px',
            onChanged: (v) => _setParam(() => _tickSpacing = v),
          ),
          AppSlider(
            label: 'Glow spread',
            value: _glowSpread,
            min: 1,
            max: 6,
            valueLabel: _glowSpread.toStringAsFixed(1),
            onChanged: (v) => _setParam(() => _glowSpread = v),
          ),
          AppSlider(
            label: 'Glow intensity',
            value: _glowIntensity,
            min: 0.3,
            max: 1.5,
            onChanged: (v) => _setParam(() => _glowIntensity = v),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Enter flash'),
          const SizedBox(height: 8),
          AppSlider(
            label: 'Flash speed',
            value: _flashSpeed,
            min: 0.4,
            max: 3.0,
            valueLabel: '${_flashSpeed.toStringAsFixed(1)}x',
            onChanged: (v) => _setParam(() => _flashSpeed = v),
          ),
          AppSlider(
            label: 'Glow strength',
            value: _glowStrength,
            min: 0,
            max: 2.0,
            onChanged: (v) => _setParam(() => _glowStrength = v),
          ),
          AppSlider(
            label: 'Comet stagger',
            value: _cometStagger,
            min: 0,
            max: 0.15,
            valueLabel: '${(_cometStagger * 1000).round()} ms',
            onChanged: (v) => _setParam(() => _cometStagger = v),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Settle'),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Snap to minute',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
            value: _snap,
            onChanged: (v) => _setParam(() => _snap = v),
          ),
          AppSlider(
            label: 'Spring stiffness',
            value: _stiffness,
            min: 80,
            max: 600,
            valueLabel: _stiffness.round().toString(),
            onChanged: (v) => _setParam(() => _stiffness = v),
          ),
          AppSlider(
            label: 'Spring damping',
            value: _damping,
            min: 4,
            max: 60,
            onChanged: (v) => _setParam(() => _damping = v),
          ),
          AppSlider(
            label: 'Fling friction',
            value: _friction,
            min: 2,
            max: 20,
            onChanged: (v) => _setParam(() => _friction = v),
          ),
          const SizedBox(height: 10),
          SpringRatioBadge(mass: 1, stiffness: _stiffness, damping: _damping),
          const SizedBox(height: 16),
          const SectionLabel('Accent'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _accents.length; i++)
                PresetChip(
                  label: _accents[i].name,
                  onTap: () => _setParam(() => _accentIndex = i),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const ExplainerCard(
            body:
                'A horizontal tape dial sets a timer. Each tick is one minute; bars '
                'up to the minute under the center pointer are lit, the rest stay '
                'dim — a hard fill edge at the pointer. Drag to scrub or flick to '
                'spin: friction projects the flick to a target minute, then a spring '
                'settles onto it (Snap on). As each minute crosses into the '
                'selection it flashes — colour swells to a bright spike with a soft '
                'glow, then springs back. The readout rolls with sliding digits. '
                'Tune flash speed, glow strength and the spring feel on the right.',
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The Dynamic Island card
// ---------------------------------------------------------------------------

class _DynamicIsland extends StatelessWidget {
  const _DynamicIsland({
    required this.offset,
    required this.tickSpacing,
    required this.maxMinutes,
    required this.glowSpread,
    required this.glowIntensity,
    required this.accent,
    required this.minutes,
    required this.now,
    required this.flash,
    required this.flashTau,
    required this.glowStrength,
    required this.pointerDy,
  });

  final double offset;
  final double tickSpacing;
  final int maxMinutes;
  final double glowSpread;
  final double glowIntensity;
  final _Accent accent;
  final double minutes;
  final double now;
  final Map<int, double> flash;
  final double flashTau;
  final double glowStrength;
  final double pointerDy;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 558,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(46),
        boxShadow: [
          BoxShadow(
            color: accent.mid.withValues(alpha: 0.14),
            blurRadius: 60,
            spreadRadius: -10,
          ),
          const BoxShadow(color: Colors.black, blurRadius: 30, spreadRadius: -6),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(46),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 106,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _RulerPainter(
                    offset: offset,
                    tickSpacing: tickSpacing,
                    maxMinutes: maxMinutes,
                    glowSpread: glowSpread,
                    glowIntensity: glowIntensity,
                    accent: accent,
                    now: now,
                    flash: flash,
                    flashTau: flashTau,
                    glowStrength: glowStrength,
                    pointerDy: pointerDy,
                    labelFontFamily:
                        DefaultTextStyle.of(context).style.fontFamily,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _StartTimerButton(accent: accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        // Digits slide + fade as the value changes.
                        child: AnimatedFlipCounter(
                          value: minutes.round(),
                          suffix: ':00',
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          textStyle: TextStyle(
                            color: accent.readout,
                            fontSize: 40,
                            fontWeight: FontWeight.w400,
                            letterSpacing: -1,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartTimerButton extends StatefulWidget {
  const _StartTimerButton({required this.accent});
  final _Accent accent;

  @override
  State<_StartTimerButton> createState() => _StartTimerButtonState();
}

class _StartTimerButtonState extends State<_StartTimerButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _glow;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    // Quick swell to full, then a longer ease back to rest.
    _glow = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 78,
      ),
    ]).animate(_c);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _c.forward(from: 0),
        child: AnimatedBuilder(
          animation: _glow,
          builder: (context, _) {
            final g = _glow.value;
            final textColor =
                Color.lerp(accent.readout, accent.spike, (g * 0.8).clamp(0, 1))!;
            return Transform.scale(
              scale: 1 + 0.04 * g,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(
                  color: accent.readout
                      .withValues(alpha: (0.16 + 0.24 * g).clamp(0.0, 1.0)),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: accent.readout.withValues(alpha: (0.6 * g).clamp(0.0, 1.0)),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.readout
                          .withValues(alpha: (0.55 * g).clamp(0.0, 1.0)),
                      blurRadius: 10 + 26 * g,
                      spreadRadius: -2 + 3 * g,
                    ),
                  ],
                ),
                child: Text(
                  'Start Timer',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    shadows: g > 0.01
                        ? [
                            Shadow(
                              color: accent.spike
                                  .withValues(alpha: (0.85 * g).clamp(0.0, 1.0)),
                              blurRadius: 16 * g,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The ruler
// ---------------------------------------------------------------------------

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.offset,
    required this.tickSpacing,
    required this.maxMinutes,
    required this.glowSpread,
    required this.glowIntensity,
    required this.accent,
    required this.now,
    required this.flash,
    required this.flashTau,
    required this.glowStrength,
    required this.pointerDy,
    this.labelFontFamily,
  });

  final double offset;
  final double tickSpacing;
  final int maxMinutes;
  final double glowSpread;
  final double glowIntensity;
  final _Accent accent;
  final double now;
  final Map<int, double> flash;
  final double flashTau;
  final double glowStrength;
  final double pointerDy;
  final String? labelFontFamily;

  static const _labelEvery = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerMin = offset / tickSpacing;
    // Quantize the lit/dim boundary to the selected minute so a settling spring
    // ringing around the target doesn't strobe the boundary bar lit<->dim.
    final sel = centerMin.round();

    const labelH = 22.0;
    final ticksTop = labelH + 6;
    final ticksBottom = size.height - 24; // leave room for the (lowered) pointer
    final tickH = ticksBottom - ticksTop;

    final firstM = ((offset - size.width / 2) / tickSpacing).floor() - 1;
    final lastM = ((offset + size.width / 2) / tickSpacing).ceil() + 1;

    final tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4;

    for (var m = firstM; m <= lastM; m++) {
      if (m < 0 || m > maxMinutes) continue;
      final x = centerX + (m * tickSpacing - offset);
      if (x < -4 || x > size.width + 4) continue;

      final d = m - centerMin; // signed minutes from center
      final isLeft = m <= sel; // bars up to the selected minute are lit/filled

      // The glow lives ONLY on the lit side and the centered tick, so the
      // pointer is a HARD boundary: warm-lit to its left, uniformly dim to its
      // right — the bright highlight never bleeds across the middle.
      final glow = isLeft ? math.exp(-(d / glowSpread) * (d / glowSpread)) : 0.0;

      // Two-tone base with a crisp split at center: lit (lower) side is warm
      // orange, unlit (higher) side is uniformly dim.
      final baseCol = isLeft ? accent.mid : accent.dim;
      final baseOpacity = isLeft ? 0.95 : 0.45;
      final col = Color.lerp(baseCol, accent.center, glow)!;
      final lit = baseOpacity + (1 - baseOpacity) * glow;

      final edge = (x / 46).clamp(0.0, 1.0) *
          ((size.width - x) / 46).clamp(0.0, 1.0);
      var opacity = (glowIntensity * lit * edge).clamp(0.0, 1.0);

      // Near the ends the bars don't just fade — they blur out of focus too.
      final edgeDist = math.min(x, size.width - x);
      final blurSigma = (1 - (edgeDist / 105).clamp(0.0, 1.0)) * 3.6;
      final edgeBlur = blurSigma > 0.15
          ? MaskFilter.blur(BlurStyle.normal, blurSigma)
          : null;

      // Transient flash as this minute crosses into the selection: spike the
      // colour toward the bright `spike` tone and lay a glow that fades out.
      final t0 = flash[m];
      final f = t0 == null ? 0.0 : flashEnv(now - t0, tau: flashTau) * edge;

      final isLabeled = m % _labelEvery == 0;
      final h = isLabeled ? tickH : tickH * 0.78;
      final top = ticksTop + (tickH - h);

      if (f > 0.02) {
        final ga = f.clamp(0.0, 1.0);
        // Wide soft halo for spread...
        canvas.drawLine(
          Offset(x, top),
          Offset(x, ticksBottom),
          Paint()
            ..color = accent.spike
                .withValues(alpha: (0.5 * ga * glowStrength).clamp(0.0, 1.0))
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 10.0
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.0),
        );
        // ...and a brighter, tighter core riding the same fade.
        canvas.drawLine(
          Offset(x, top),
          Offset(x, ticksBottom),
          Paint()
            ..color = accent.spike
                .withValues(alpha: (0.9 * ga * glowStrength).clamp(0.0, 1.0))
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 5.5
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
        );
      }

      final tickCol =
          f > 0 ? Color.lerp(col, accent.spike, f.clamp(0.0, 1.0))! : col;
      if (f > 0) opacity = math.max(opacity, (0.85 + 0.15 * f).clamp(0.0, 1.0));

      tickPaint
        ..color = tickCol.withValues(alpha: opacity)
        ..maskFilter = edgeBlur;
      canvas.drawLine(
        Offset(x, top),
        Offset(x, ticksBottom),
        tickPaint,
      );

      if (isLabeled) {
        // The number gets the same flash: spike colour, a brightness lift and
        // a small pop as its minute enters the selection.
        final lblCol =
            f > 0 ? Color.lerp(col, accent.spike, f.clamp(0.0, 1.0))! : col;
        final lblOpacity = (opacity + 0.15 + 0.25 * f).clamp(0.0, 1.0);
        final tp = TextPainter(
          text: TextSpan(
            text: '$m',
            style: TextStyle(
              color: edgeBlur == null
                  ? lblCol.withValues(alpha: lblOpacity)
                  : null,
              foreground: edgeBlur == null
                  ? null
                  : (Paint()
                    ..color = lblCol.withValues(alpha: lblOpacity)
                    ..maskFilter = edgeBlur),
              fontFamily: labelFontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        const labelCenterY = 9.0;
        canvas.save();
        canvas.translate(x, labelCenterY);
        if (f > 0) canvas.scale(1 + 0.22 * f.clamp(0.0, 1.0));
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }

    // Center pointer triangle (points up) below the ticks. Pushed down while
    // the dial moves and springs back to rest when it settles.
    final py = ticksBottom + 12 + pointerDy;
    final path = Path()
      ..moveTo(centerX, py - 7)
      ..lineTo(centerX - 6, py + 1)
      ..lineTo(centerX + 6, py + 1)
      ..close();
    canvas.drawPath(path, Paint()..color = accent.readout);
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) => true;
}

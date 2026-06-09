# Dynamic Island Timer Dial Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a pixel-faithful, fully-tunable recreation of the iOS Dynamic Island timer tape-dial as a new playground page.

**Architecture:** A `StatefulWidget` page owns a horizontal scroll `offset` and tunable params, drives a `Ticker` for flick/spring-snap and a hands-free sweep, and renders a black Dynamic Island whose `CustomPainter` ruler glows brightest at the centered minute. Pure offset↔minutes and snap-projection helpers are extracted for unit testing. Mirrors the existing `component_animation.dart` structure and reuses `widgets/controls.dart`.

**Tech Stack:** Flutter (Dart), `flutter/physics.dart` (`SpringSimulation`), `flutter/scheduler.dart` (`Ticker`), `CustomPaint`.

---

## File Structure

- **Create** `lib/playgrounds/dynamic_island_timer.dart` — the whole feature: pure helpers, `_Accent` model + presets, `DynamicIslandTimerScreen`, `_DynamicIsland`, `_StartTimerButton`, `_RulerPainter`.
- **Modify** `lib/main.dart` — import + one `_Demo` entry.
- **Create** `test/dynamic_island_timer_test.dart` — unit tests for the pure helpers + a widget smoke test.

Single cohesive widget, so the UI is built in one task rather than split into non-compiling fragments. The genuinely-unit-testable pure functions are isolated and TDD'd first.

---

### Task 1: Pure helpers (TDD)

**Files:**
- Create: `lib/playgrounds/dynamic_island_timer.dart`
- Test: `test/dynamic_island_timer_test.dart`

- [ ] **Step 1: Write the failing tests**

Create `test/dynamic_island_timer_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:anim_playground/playgrounds/dynamic_island_timer.dart';

void main() {
  group('offset <-> minutes', () {
    test('round-trips through tick spacing', () {
      expect(minutesForOffset(160, 16), 10);
      expect(offsetForMinutes(10, 16), 160);
      expect(minutesForOffset(0, 16), 0);
    });

    test('guards against zero spacing', () {
      expect(minutesForOffset(100, 0), 0);
    });
  });

  group('snapTargetMinute', () {
    test('rounds the current value when there is no velocity', () {
      expect(snapTargetMinute(14.4, 0, 8, 60), 14);
      expect(snapTargetMinute(14.6, 0, 8, 60), 15);
    });

    test('projects a flick with friction', () {
      // 10 + 16/8 = 12
      expect(snapTargetMinute(10, 16, 8, 60), 12);
    });

    test('clamps to [0, max]', () {
      expect(snapTargetMinute(58, 80, 8, 60), 60);
      expect(snapTargetMinute(1, -80, 8, 60), 0);
    });
  });

  group('formatTimer', () {
    test('renders whole minutes with :00 seconds, no zero-pad', () {
      expect(formatTimer(1), '1:00');
      expect(formatTimer(23), '23:00');
    });
  });
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/dynamic_island_timer_test.dart`
Expected: FAIL — `Target of URI doesn't exist` / `minutesForOffset` undefined.

- [ ] **Step 3: Write the helpers**

Create `lib/playgrounds/dynamic_island_timer.dart`:

```dart
import 'dart:math' as math;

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
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/dynamic_island_timer_test.dart`
Expected: PASS (4 tests). The widget smoke test is added in Task 2.

- [ ] **Step 5: Commit** (skip if repo is not git-initialised)

```bash
git add lib/playgrounds/dynamic_island_timer.dart test/dynamic_island_timer_test.dart
git commit -m "feat: dynamic island timer dial — pure helpers"
```

---

### Task 2: Dial UI, gestures, physics, controls

**Files:**
- Modify: `lib/playgrounds/dynamic_island_timer.dart` (append below the helpers)
- Test: `test/dynamic_island_timer_test.dart` (add a widget smoke test)

- [ ] **Step 1: Write the failing widget smoke test**

Append inside `main()` in `test/dynamic_island_timer_test.dart`:

```dart
  testWidgets('screen builds and shows the default 15:00 readout', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DynamicIslandTimerScreen()),
    );
    await tester.pump();
    expect(find.text('15:00'), findsWidgets);
  });
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/dynamic_island_timer_test.dart`
Expected: FAIL — `DynamicIslandTimerScreen` undefined.

- [ ] **Step 3: Append the UI implementation**

Append to `lib/playgrounds/dynamic_island_timer.dart`:

```dart
// ---------------------------------------------------------------------------
// Accent palette
// ---------------------------------------------------------------------------

class _Accent {
  const _Accent(this.name, this.center, this.mid, this.dim, this.readout);
  final String name;
  final Color center; // brightest, centered tick
  final Color mid; // body ticks
  final Color dim; // far/faded ticks
  final Color readout; // big number + Start Timer + pointer
}

const _accents = <_Accent>[
  _Accent('Amber', Color(0xFFFFE24D), Color(0xFFFF7A18), Color(0xFF5A3A1E),
      Color(0xFFFFA033)),
  _Accent('Cyan', Color(0xFFCFF6FF), Color(0xFF35C4FF), Color(0xFF1E3A5A),
      Color(0xFF53C9FF)),
  _Accent('Mint', Color(0xFFD7FFEC), Color(0xFF34D399), Color(0xFF1E4A38),
      Color(0xFF5BE5AE)),
];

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
  double _glowSpread = 6;
  double _glowIntensity = 1.0;
  bool _snap = true;
  double _stiffness = 380;
  double _damping = 26;
  double _friction = 8;
  int _accentIndex = 0;

  // Motion state.
  double _offset = 0;
  late final Ticker _ticker;
  Simulation? _sim;
  bool _sweeping = false;
  static const _sweepDuration = 4.0;

  double get _minOffset => 0;
  double get _maxOffset =>
      offsetForMinutes(_maxMinutes.toDouble(), _tickSpacing);
  double get _minutes =>
      minutesForOffset(_offset, _tickSpacing).clamp(0.0, _maxMinutes.toDouble());
  _Accent get _accent => _accents[_accentIndex];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _offset = offsetForMinutes(15, _tickSpacing);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _stopMotion() {
    if (_ticker.isActive) _ticker.stop();
    _sim = null;
    _sweeping = false;
  }

  void _onTick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;

    if (_sweeping) {
      final phase = (t / _sweepDuration).clamp(0.0, 1.0);
      final tri = 1 - (2 * phase - 1).abs(); // 0 -> 1 -> 0
      final eased = Curves.easeInOut.transform(tri);
      _offset = _minOffset + (_maxOffset - _minOffset) * eased;
      if (phase >= 1.0) {
        _sweeping = false;
        _ticker.stop();
        _offset = offsetForMinutes(_minutes.roundToDouble(), _tickSpacing);
      }
      setState(() {});
      return;
    }

    final sim = _sim;
    if (sim == null) return;
    var x = sim.x(t);
    var done = sim.isDone(t);
    if (x <= _minOffset) {
      x = _minOffset;
      done = true;
    }
    if (x >= _maxOffset) {
      x = _maxOffset;
      done = true;
    }
    _offset = x;
    if (done) {
      _ticker.stop();
      _sim = null;
      if (_snap) {
        _offset = offsetForMinutes(_minutes.roundToDouble(), _tickSpacing);
      }
    }
    setState(() {});
  }

  void _onPanStart(DragStartDetails d) => _stopMotion();

  void _onPanUpdate(DragUpdateDetails d) {
    setState(() {
      _offset = (_offset - d.delta.dx).clamp(_minOffset, _maxOffset);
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
    _stopMotion();
    final spring =
        SpringDescription(mass: 1, stiffness: _stiffness, damping: _damping);
    _sim = SpringSimulation(
      spring,
      _offset,
      target.clamp(_minOffset, _maxOffset),
      velocityPx,
    );
    _ticker.start();
  }

  void _runSweep() {
    _stopMotion();
    _sweeping = true;
    _ticker.start();
    setState(() {});
  }

  void _setMinutes(double m) {
    _stopMotion();
    setState(() {
      _offset = offsetForMinutes(
        m.clamp(0.0, _maxMinutes.toDouble()),
        _tickSpacing,
      );
    });
  }

  /// Applies a param change while keeping the currently centered minute centered.
  void _setParam(VoidCallback apply) {
    final current = _minutes;
    _stopMotion();
    setState(() {
      apply();
      _offset = offsetForMinutes(
        current.clamp(0.0, _maxMinutes.toDouble()),
        _tickSpacing,
      );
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
            min: 2,
            max: 16,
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
                'A horizontal tape dial sets a timer. Each tick is one minute; the '
                'value under the center pointer is selected. Drag to scrub, or flick '
                'to spin — the flick is projected with friction to a target minute, '
                'then a spring settles the dial onto it (Snap on). Tick brightness '
                'peaks at the center and falls off toward the edges, warm on the '
                'trailing side and dimming on the leading side, recreating the iOS glow.',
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
  });

  final double offset;
  final double tickSpacing;
  final int maxMinutes;
  final double glowSpread;
  final double glowIntensity;
  final _Accent accent;
  final double minutes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 372,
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
                height: 96,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _RulerPainter(
                    offset: offset,
                    tickSpacing: tickSpacing,
                    maxMinutes: maxMinutes,
                    glowSpread: glowSpread,
                    glowIntensity: glowIntensity,
                    accent: accent,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _StartTimerButton(accent: accent),
                  const Spacer(),
                  Text(
                    formatTimer(minutes.round()),
                    style: TextStyle(
                      color: accent.readout,
                      fontSize: 40,
                      fontWeight: FontWeight.w400,
                      letterSpacing: -1,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

class _StartTimerButton extends StatelessWidget {
  const _StartTimerButton({required this.accent});
  final _Accent accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: BoxDecoration(
        color: accent.readout.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Text(
        'Start Timer',
        style: TextStyle(
          color: accent.readout,
          fontSize: 15,
          fontWeight: FontWeight.w600,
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
  });

  final double offset;
  final double tickSpacing;
  final int maxMinutes;
  final double glowSpread;
  final double glowIntensity;
  final _Accent accent;

  static const _labelEvery = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerMin = offset / tickSpacing;

    const labelH = 22.0;
    final ticksTop = labelH + 6;
    final ticksBottom = size.height - 14; // leave room for the pointer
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
      final ad = d.abs();

      // Asymmetric center-weighted brightness: trailing side (lower values)
      // stays warm, leading side dims faster.
      final s = d <= 0 ? glowSpread : glowSpread * 0.62;
      final g = math.exp(-(d / s) * (d / s));
      final edge = (x / 46).clamp(0.0, 1.0) *
          ((size.width - x) / 46).clamp(0.0, 1.0);
      final opacity =
          (glowIntensity * g * (0.25 + 0.75 * edge)).clamp(0.0, 1.0);

      var col = Color.lerp(
        accent.center,
        accent.mid,
        (ad / (glowSpread * 0.5)).clamp(0.0, 1.0),
      )!;
      col = Color.lerp(col, accent.dim, (ad / (glowSpread * 1.6)).clamp(0.0, 1.0))!;

      final isLabeled = m % _labelEvery == 0;
      final h = isLabeled ? tickH : tickH * 0.78;
      tickPaint.color = col.withValues(alpha: opacity);
      canvas.drawLine(
        Offset(x, ticksTop + (tickH - h)),
        Offset(x, ticksBottom),
        tickPaint,
      );

      if (isLabeled) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$m',
            style: TextStyle(
              color: col.withValues(alpha: (opacity + 0.15).clamp(0.0, 1.0)),
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, 0));
      }
    }

    // Center pointer triangle (points up) just below the ticks.
    final py = ticksBottom + 6;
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
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/dynamic_island_timer_test.dart`
Expected: PASS (5 tests, including the widget smoke test).

- [ ] **Step 5: Static analysis**

Run: `flutter analyze lib/playgrounds/dynamic_island_timer.dart`
Expected: `No issues found!`

- [ ] **Step 6: Commit** (skip if repo is not git-initialised)

```bash
git add lib/playgrounds/dynamic_island_timer.dart test/dynamic_island_timer_test.dart
git commit -m "feat: dynamic island timer dial — UI, gestures, physics, controls"
```

---

### Task 3: Register the demo and verify end-to-end

**Files:**
- Modify: `lib/main.dart`

- [ ] **Step 1: Add the import**

In `lib/main.dart`, add alongside the other playground imports (after the `import 'playgrounds/drag_release.dart';` line):

```dart
import 'playgrounds/dynamic_island_timer.dart';
```

- [ ] **Step 2: Add the demo entry**

In `PlaygroundHome.build`, append to the `demos` list (after the `Drag & release` entry):

```dart
      _Demo(
        title: 'Dynamic Island timer',
        subtitle:
            'Drag the tape dial to set a timer — flick, decelerate, snap to the minute',
        builder: (_) => const DynamicIslandTimerScreen(),
      ),
```

- [ ] **Step 3: Analyze the whole project**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 4: Run the full test suite**

Run: `flutter test`
Expected: All tests pass.

- [ ] **Step 5: Manual smoke (run the app)**

Run: `flutter run -d macos` (or any available device). Verify: the new demo appears in the
list; tapping it shows the Dynamic Island; dragging the dial scrubs the value and updates
the readout; flicking spins and snaps; the Sweep button animates the dial; sliders retune
the glow and spring.

- [ ] **Step 6: Commit** (skip if repo is not git-initialised)

```bash
git add lib/main.dart
git commit -m "feat: register dynamic island timer demo"
```

---

## Self-Review notes

- **Spec coverage:** ruler glow/falloff (Task 2 `_RulerPainter`), center pointer + readout + Start Timer (Task 2 `_DynamicIsland`), drag/flick/spring-snap + sweep (Task 2 state methods), full control panel incl. `SpringRatioBadge` (Task 2 `_buildControls`), pure helpers + tests (Task 1), registration (Task 3). All spec sections map to a task.
- **Type consistency:** `minutesForOffset`/`offsetForMinutes`/`snapTargetMinute`/`formatTimer` signatures are identical across the test (Task 1), gesture code, and controls. `_Accent` has exactly five positional fields (`name, center, mid, dim, readout`) used consistently by `_accents`, `_DynamicIsland`, `_StartTimerButton`, `_RulerPainter`.
- **Clamp types:** all `.clamp(...)` calls use `double` literals/getters so the special-cased return type is `double` (matches the existing codebase pattern in `component_animation.dart`).
- **No placeholders.**

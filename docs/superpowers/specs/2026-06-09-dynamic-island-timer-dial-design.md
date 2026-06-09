# Dynamic Island Timer Dial — Design

**Date:** 2026-06-09
**Status:** Approved (design), pending implementation
**Reference:** iOS 26/27 Dynamic Island timer interface (tweet by @SamiFathi_), screen recording analysed frame-by-frame.

## Summary

A new playground page recreating the iOS Dynamic Island timer **tape-dial picker**: a
horizontal ruler of minute ticks inside a black Dynamic Island, with a fixed center
pointer. Dragging the dial scrubs the timer value; flicking spins it with momentum that
decelerates and snaps to the nearest minute with a spring. A full control panel exposes
every tunable parameter, matching the rest of this animation playground.

Pixel-faithful to the clip (black DI, amber/yellow ruler glow, SF-style rounded numerals),
not re-skinned to the app's purple theme.

## What the clip shows (extracted from frames)

- A **Dynamic Island** expanded into a wide rounded-rect card.
- Inside, top→bottom:
  - **numeric labels** every 5 minutes (`0 5 10 15 20 25 …`)
  - a **tick dial** — one thin vertical tick per minute
  - a fixed orange **▲ center pointer** under the dial
  - a bottom row: **"Start Timer"** pill (left) + large **MM:SS** readout (right)
- The tick under the pointer is the **selected value**; the readout shows `value:00`
  (`15` → `15:00`, `1` → `1:00`). Each tick = 1 minute.
- **Per-tick glow:** brightness peaks (bright yellow) at the centered tick and falls off
  toward both edges — warm orange on the trailing (lower) side, dimming to brown on the
  leading (higher) side. Comet-like highlight. Far edges vignette toward black via the DI
  rounded mask.
- The user **drags the dial horizontally** to scrub; the value climbs/falls smoothly.

## Architecture

New file `lib/playgrounds/dynamic_island_timer.dart`:

- **`DynamicIslandTimerScreen`** (`StatefulWidget`, `SingleTickerProviderStateMixin`) —
  the page. Owns state (`offset`, params), the `Ticker` + active settle/fling simulation,
  gesture handling, and the wide/narrow layout. Mirrors the structure of
  `component_animation.dart`.
- **`_DynamicIsland`** (stateless) — the black rounded card: clipped dial at top, center
  pointer, and the bottom row (Start Timer pill + MM:SS readout). Receives the current
  `offset` and visual params; purely presentational.
- **`_RulerPainter`** (`CustomPainter`) — draws labels, ticks, and the per-tick
  brightness/color falloff given `offset` + params. No state.
- Reuses `widgets/controls.dart`: `SectionLabel`, `AppSlider`, `PresetChip`,
  `SpringRatioBadge`, `ExplainerCard`.

### Pure, testable helpers (top-level functions in the same file)

- `double minutesForOffset(double offset, double tickSpacing)` → `offset / tickSpacing`.
- `double offsetForMinutes(double minutes, double tickSpacing)` → inverse.
- `int snapTargetMinute(double currentMinutes, double velocityMinPerSec, double friction, int maxMinutes)`
  — projects the fling with friction, rounds to the nearest minute, clamps to `[0, max]`.

Keeping these pure lets us unit-test the value mapping and snap math without rendering.

## Interaction & physics (the animation core)

- **Drag:** `onPanUpdate` adds `dx` to `offset`; value = `minutesForOffset`, clamped so the
  dial can't scroll below 0 or above `maxMinutes`. An in-flight simulation is cancelled on
  pan start.
- **Release / flick:** velocity (px/s) from the gesture is converted to min/s.
  `snapTargetMinute` projects where a friction-decelerated fling would land and rounds to a
  minute. A **`SpringSimulation`** (configurable stiffness/damping) then drives `offset`
  from its current value to `offsetForMinutes(targetMinute)`, giving the snap a small,
  tunable overshoot/settle. Driven by the `Ticker`.
- **Snap off:** when the Snap toggle is off, release just runs the friction glide to rest
  (no rounding) so you can park between ticks — useful for inspecting the glow.
- **Sweep (Run button):** auto-animates `offset` across the full range and back (or to a
  random minute) so the motion can be seen hands-free, like the clip. Cancels on user drag.

## Full-control panel

Reusing the shared control widgets, in order:

- **Value** — Minutes (slider, also driven by dragging the dial)
- **Max minutes** (slider)
- **Dial**
  - Tick spacing (px between minutes)
  - Glow spread (falloff width, in minutes)
  - Glow intensity (peak brightness)
- **Settle**
  - Snap to minute (toggle)
  - Spring stiffness, Spring damping → with live `SpringRatioBadge`
  - Fling friction (how far a flick throws)
- **Accent** presets (Amber default; a second warm option) as `PresetChip`s
- **`ExplainerCard`** describing the tape-dial + spring-snap mechanic

Changing a param that affects geometry (tick spacing, max) recomputes `offset` to keep the
current minute centered.

## Visual reference values (starting points, tunable in-build)

- DI background: `Colors.black`, large corner radius (~44), subtle outer glow/shadow.
- Center highlight tick: bright yellow `~#FFE24D`.
- Mid ticks: orange `~#FF7A18`.
- Far ticks: dim brown at low opacity `~#5A3A1E`.
- Labels: amber `~#FF8A2A`, brighter near center, fading at edges.
- Pointer ▲: orange `~#FF8A1E`.
- "Start Timer" pill: dark amber-tinted bg, orange text `~#FF9D2E`, fully rounded.
- MM:SS readout: large orange `~#FFA033`, tabular figures.
- Default geometry: tick spacing ~16 logical px, tick height ~30, width ~2.5, rounded caps;
  labels every 5 minutes; default value 15, max 60.

## Layout

`LayoutBuilder` → wide (`maxWidth > 1100`): `Row[ Expanded(centered DI preview) | 1px
divider | SizedBox(width: 340, controls) ]`. Narrow: `ListView[ DI preview (fixed height)
| divider | controls ]`. AppBar with a **Run** (Sweep) action, matching the other screens.

## Error handling / edge cases

- Dispose the `Ticker`.
- Clamp `offset` to the valid `[0, max]` range on drag, fling projection, and spring target.
- Cancel any running simulation when a new drag starts or a param changes.
- Guard against `tickSpacing == 0` in the mapping helpers.

## Testing

- Unit-test `minutesForOffset`/`offsetForMinutes` round-trip and `snapTargetMinute`
  (clamping at 0 and max, rounding, friction projection direction).
- Widget test: the screen builds and shows the MM:SS readout for the default value.
- Place in `test/` alongside the default Flutter test.

## Integration

Register in `lib/main.dart`'s demo list:
- title: **"Dynamic Island timer"**
- subtitle: *"Drag the tape dial to set a timer — flick, decelerate, snap to the minute"*

## Files

- new `lib/playgrounds/dynamic_island_timer.dart`
- edit `lib/main.dart` (import + demo entry)
- new `test/dynamic_island_timer_test.dart`

## Out of scope (YAGNI)

- The Dynamic Island pill→expanded morph (focus is the interactive dial).
- A running countdown after "Start Timer" (button is visual only for v1).
- Hours formatting beyond `MM:00` / rubber-band overscroll.

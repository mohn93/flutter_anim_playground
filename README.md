# Flutter Animation Playground

A small Flutter playground for exploring motion design — spring physics, curves,
gesture-driven animation, and custom-painted UI. The headline demo is a
pixel-faithful recreation of the **iOS 26/27 Dynamic Island timer dial**.

![Dynamic Island timer demo](docs/demo.gif)

## Dynamic Island timer

A horizontal tape-dial minute picker rendered with a `CustomPainter`, with
fully live-tunable controls:

- **Tape dial** — one tick per minute, labels every 5. Bars up to the value
  under the center pointer are warm-lit; the rest stay dim, meeting at a **hard
  fill edge**. The ends **fade and blur** out of focus.
- **Physics** — drag to scrub, or flick to spin: the flick is projected with
  friction to a target minute, then a `SpringSimulation` **snaps** the dial onto
  it. A hands-free **Sweep** plays the whole range.
- **Enter flash** — as each minute crosses into the selection it **flashes**:
  the bar's colour swells to a bright spike with a soft glow, then springs back.
  Fast moves leave a staggered **comet** trail; re-crossing refreshes the glow.
- **Speed-driven chevron** — the center ▲ is pushed down while the dial moves
  and springs back to rest once it settles.
- **Animated readout** — the `MM:00` value rolls with sliding digits
  ([`animated_flip_counter`](https://pub.dev/packages/animated_flip_counter)).
- **Glowing button** — *Start Timer* lights up (container halo + lit border +
  text glow) on press.

Everything — tick spacing, glow spread/strength, flash speed, comet stagger,
spring stiffness/damping, fling friction and accent — is exposed as a slider so
you can dial in the feel.

## Other demos

- **Spring vs Curves** — two animation drivers side-by-side on one shared chart.
- **Notification drop-in** — a card slides in: spring overshoot vs curve glide.
- **Chase the target** — click or drag a moving target; compare the responses.
- **Drag & release** — flick a card and let go; spring carries velocity, the
  curve doesn't.

## Running

```bash
flutter pub get
flutter run        # pick a device, or: flutter run -d macos
```

## Notes

- Built and tuned live with the [`agent_wires_probe`](https://pub.dev/packages/agent_wires_probe)
  QA probe (a dev-only dependency, no-op in release builds).
- Pure animation math (offset↔minutes mapping, fling snap target, flash
  envelope, swept minutes) is factored into testable functions —
  see `test/dynamic_island_timer_test.dart`.

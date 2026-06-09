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

  group('minutesCrossed', () {
    test('is empty when the selection did not change', () {
      expect(minutesCrossed(10, 10, 60), isEmpty);
    });

    test('lists every minute swept upward, inclusive of the target', () {
      expect(minutesCrossed(10, 13, 60), [11, 12, 13]);
    });

    test('lists every minute swept downward', () {
      expect(minutesCrossed(13, 10, 60), [12, 11, 10]);
    });

    test('clamps to the valid range', () {
      expect(minutesCrossed(58, 62, 60), [59, 60]);
    });
  });

  group('flashEnv', () {
    test('is zero outside the active window', () {
      expect(flashEnv(0), 0);
      expect(flashEnv(-0.1), 0);
      expect(flashEnv(flashWindow(0.15)), 0);
      expect(flashEnv(2.0), 0);
    });

    test('swells to a peak above 1, then eases back down', () {
      final peak = flashEnv(0.15); // default tau
      expect(peak, greaterThan(1.0));
      final rising = flashEnv(0.04);
      final falling = flashEnv(0.6);
      expect(rising, lessThan(peak)); // still climbing before tau
      expect(rising, greaterThan(0.0));
      expect(falling, greaterThan(0.0));
      expect(falling, lessThan(peak));
    });

    test('smaller tau makes a faster (shorter) pulse', () {
      // At the default-tau peak time, a faster flash has already decayed below
      // its own peak.
      expect(flashEnv(0.15, tau: 0.075), lessThan(flashEnv(0.075, tau: 0.075)));
    });
  });

  testWidgets('screen builds and shows the default 15:00 readout',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DynamicIslandTimerScreen()),
    );
    await tester.pump();
    expect(find.text('15:00'), findsWidgets);
  });
}

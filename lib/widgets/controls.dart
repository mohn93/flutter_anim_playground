import 'dart:math' as math;

import 'package:flutter/material.dart';

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: Colors.white54,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
      ),
    );
  }
}

class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.valueLabel,
  });
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              Text(
                valueLabel ?? value.toStringAsFixed(2),
                style: const TextStyle(
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                  fontSize: 13,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              overlayShape: SliderComponentShape.noOverlay,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class PresetChip extends StatelessWidget {
  const PresetChip({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1F1F2A),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
          ),
        ),
      ),
    );
  }
}

class CurveChip extends StatelessWidget {
  const CurveChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor = const Color(0xFFFBBF24),
    this.previewCurve,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color selectedColor;
  final Curve? previewCurve;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.black : Colors.white;
    final bg = selected ? selectedColor : const Color(0xFF1F1F2A);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (previewCurve != null) ...[
                SizedBox(
                  width: 30,
                  height: 16,
                  child: CustomPaint(
                    painter: _CurvePreviewPainter(
                      curve: previewCurve!,
                      color: fg.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CurvePreviewPainter extends CustomPainter {
  _CurvePreviewPainter({required this.curve, required this.color});
  final Curve curve;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const steps = 36;
    double minY = 0;
    double maxY = 1;
    final raw = <Offset>[];
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final v = curve.transform(t);
      if (v < minY) minY = v;
      if (v > maxY) maxY = v;
      raw.add(Offset(t, v));
    }
    final ySpan = (maxY - minY) == 0 ? 1.0 : (maxY - minY);

    final path = Path();
    for (var i = 0; i < raw.length; i++) {
      final p = raw[i];
      final x = p.dx * size.width;
      final y = size.height - ((p.dy - minY) / ySpan) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    // Baseline at y=0 reference.
    final baselineY = size.height - ((0 - minY) / ySpan) * size.height;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      Paint()
        ..color = color.withValues(alpha: 0.18)
        ..strokeWidth = 1,
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvePreviewPainter old) =>
      old.curve != curve || old.color != color;
}

class SpringRatioBadge extends StatelessWidget {
  const SpringRatioBadge({
    super.key,
    required this.mass,
    required this.stiffness,
    required this.damping,
  });
  final double mass;
  final double stiffness;
  final double damping;

  @override
  Widget build(BuildContext context) {
    final critical = 2 * math.sqrt(stiffness * mass);
    final ratio = damping / critical;
    String kind;
    Color color;
    if (ratio < 0.999) {
      kind = 'Underdamped — overshoots and oscillates';
      color = const Color(0xFFF472B6);
    } else if (ratio < 1.001) {
      kind = 'Critically damped — fastest settle, no overshoot';
      color = const Color(0xFF34D399);
    } else {
      kind = 'Overdamped — slow, no overshoot';
      color = const Color(0xFF7DD3FC);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Damping ratio ζ = ${ratio.toStringAsFixed(2)}',
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            kind,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class ExplainerCard extends StatelessWidget {
  const ExplainerCard({super.key, required this.body});
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF14141C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        body,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 12.5,
          height: 1.45,
        ),
      ),
    );
  }
}

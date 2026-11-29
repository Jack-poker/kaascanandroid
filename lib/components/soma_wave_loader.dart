import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:kaascan/components/soma_robot.dart';

/// Somakadi's loader: Soma's head filling with ocean waves that rise and
/// drain, the eyes showing through the water.
///
/// [color] is the water and outline: white on coloured screens, the
/// parent's app colour (the default) on white ones.
class SomaWaveLoader extends StatefulWidget {
  const SomaWaveLoader({super.key, this.size = 64, this.color, this.label});

  final double size;
  final Color? color;

  /// Optional line under the head ("Loading students…").
  final String? label;

  @override
  State<SomaWaveLoader> createState() => _SomaWaveLoaderState();
}

class _SomaWaveLoaderState extends State<SomaWaveLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? somaAppColor;
    final head = Semantics(
      label: widget.label ?? 'Loading',
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _WavePainter(_c.value, color)),
          ),
        ),
      ),
    );
    if (widget.label == null) return head;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        const SizedBox(height: 12),
        Text(
          widget.label!,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'gilroy', fontSize: 13, fontWeight: FontWeight.w600, color: color.withValues(alpha: 0.85)),
        ),
      ],
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.t, this.color);

  /// 0..1 through one cycle.
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    // The head: a soft rounded square, like Soma.
    final head = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.04, w * 0.04, w * 0.92, w * 0.92),
      Radius.circular(w * 0.36),
    );
    final headPath = Path()..addRRect(head);

    // Faint glass of the empty head.
    canvas.drawRRect(head, Paint()..color = color.withValues(alpha: 0.12));

    // Water + eyes in their own layer, so the eyes can cut through the water.
    canvas.saveLayer(head.outerRect.inflate(2), Paint());
    canvas.clipPath(headPath);

    // Rises and drains smoothly (no jump), with a little hold at the top.
    final level = 0.12 + 0.8 * (0.5 - 0.5 * math.cos(2 * math.pi * t));
    final waterTop = head.bottom - head.height * level;
    final phase = t * 2 * math.pi * 2;
    final amp = w * 0.045;

    Path wave(double shift, double ampScale) {
      final p = Path()..moveTo(head.left - 2, head.bottom + 2);
      for (double x = head.left - 2; x <= head.right + 2; x += 2) {
        final y = waterTop + math.sin((x / head.width) * 2 * math.pi * 1.2 + phase + shift) * amp * ampScale;
        p.lineTo(x, y);
      }
      return p
        ..lineTo(head.right + 2, head.bottom + 2)
        ..close();
    }

    canvas.drawPath(wave(math.pi * 0.8, 0.8), Paint()..color = color.withValues(alpha: 0.42));
    canvas.drawPath(wave(0, 1), Paint()..color = color);

    // Eyes: two tall pills. XOR: above the water they draw in [color]; over
    // the water they become holes, so they always show. They blink now and then.
    final blinkAt = (t * 2) % 1.0;
    final blink = blinkAt > 0.46 && blinkAt < 0.54 ? 0.15 : 1.0;
    final eyeW = w * 0.12, eyeH = w * 0.24 * blink;
    final eyeY = head.top + head.height * 0.47;
    final eyes = Paint()
      ..color = color
      ..blendMode = BlendMode.xor;
    for (final dx in [-0.17, 0.17]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w / 2 + dx * w, eyeY), width: eyeW, height: eyeH),
          Radius.circular(eyeW),
        ),
        eyes,
      );
    }
    canvas.restore();

    // Outline on top, and a small shine.
    canvas.drawRRect(
      head,
      Paint()
        ..color = color.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035,
    );
    canvas.drawArc(
      Rect.fromLTWH(head.left + w * 0.12, head.top + w * 0.1, w * 0.3, w * 0.3),
      math.pi * 1.05,
      math.pi * 0.35,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.03
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.t != t || o.color != color;
}

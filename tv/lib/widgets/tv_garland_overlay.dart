// tv/lib/widgets/tv_garland_overlay.dart
//
// Новогодняя гирлянда: две ниспадающие нити с мерцающими лампочками
// по верхнему краю экрана. IgnorePointer — управлением не мешает.
// Тяжёлый CustomPaint рисуется только когда festive включён.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/festive_service.dart';

class TvGarlandOverlay extends StatefulWidget {
  const TvGarlandOverlay({super.key});

  @override
  State<TvGarlandOverlay> createState() => _TvGarlandOverlayState();
}

class _TvGarlandOverlayState extends State<TvGarlandOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: FestiveService.instance,
      builder: (_, __) {
        if (!FestiveService.instance.enabled) return const SizedBox.shrink();
        return IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size.infinite,
              painter: _GarlandPainter(_c.value),
            ),
          ),
        );
      },
    );
  }
}

class _GarlandPainter extends CustomPainter {
  final double t; // 0..1 прогресс анимации мерцания
  _GarlandPainter(this.t);

  // Классическая новогодняя палитра + розовый акцент «Вместе».
  static const List<Color> _bulbColors = [
    Color(0xFFFF5252), // красный
    Color(0xFFFFD54F), // золото
    Color(0xFF66BB6A), // зелёный
    Color(0xFF64B5F6), // синий
    Color(0xFFFFAB91), // тёплый янтарный
    Color(0xFFE8A0B5), // розовый (акцент Вместе)
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Две нити гирлянды под разным прогибом и фазой — для глубины.
    _strand(canvas, size, sag: 44, phase: 0.0, bulbR: 7.0);
    _strand(canvas, size, sag: 74, phase: 0.4, bulbR: 6.0);
  }

  void _strand(Canvas canvas, Size size,
      {required double sag, required double phase, required double bulbR}) {
    final w = size.width;
    final wire = Paint()
      ..color = const Color(0xFF3A2E2E).withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    // Точка на нити: gentle прогиб (синус) + лёгкая рябь.
    double yAt(double frac) {
      final droop = math.sin(frac * math.pi) * sag;
      final ripple = math.sin(frac * math.pi * 4 + phase * 6.28) * 5;
      return 14 + droop + ripple;
    }

    final path = Path()..moveTo(0, yAt(0));
    const seg = 80;
    for (var i = 1; i <= seg; i++) {
      final frac = i / seg;
      path.lineTo(w * frac, yAt(frac));
    }
    canvas.drawPath(path, wire);

    // Лампочки вдоль нити.
    final spacing = 84.0;
    final count = (w / spacing).ceil();
    for (var i = 0; i <= count; i++) {
      final frac = i / count;
      final x = w * frac;
      final y = yAt(frac);
      final color = _bulbColors[(i + (phase * 10).round()) % _bulbColors.length];
      // Мерцание: ярость плавает во времени, со сдвигом фазы на лампочку.
      final tw = 0.5 + 0.5 * math.sin((t + phase + i * 0.11) * math.pi * 2);
      _bulb(canvas, Offset(x, y + bulbR + 3), color, tw, bulbR);
    }
  }

  void _bulb(Canvas canvas, Offset c, Color color, double bright, double r) {
    // Ореол-свечение.
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [color.withOpacity(0.5 * bright), Colors.transparent],
      ).createShader(Rect.fromCircle(center: c, radius: r * 3.6));
    canvas.drawCircle(c, r * 3.6, glow);

    // Цоколь (крепление к проволоке).
    final socket = Paint()..color = const Color(0xFF4A3A3A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c + Offset(0, -r), width: 5, height: 5),
        const Radius.circular(1.5),
      ),
      socket,
    );

    // Тело лампочки.
    final body = Paint()..color = color.withOpacity(0.55 + 0.45 * bright);
    canvas.drawCircle(c, r, body);

    // Блик.
    final hi = Paint()..color = Colors.white.withOpacity(0.75 * bright);
    canvas.drawCircle(c + Offset(-r * 0.3, -r * 0.3), r * 0.32, hi);
  }

  @override
  bool shouldRepaint(covariant _GarlandPainter old) => old.t != t;
}
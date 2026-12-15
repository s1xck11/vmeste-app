// tv/lib/services/snow_service.dart
//
// Новогодний снег: глобальный слой + сугробы на плитках.
// Включается по сезону (1 дек – 15 янв) или тумблером в настройках.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

class Snowflake {
  double x, y, r, speed, drift, phase;
  Snowflake(this.x, this.y, this.r, this.speed, this.drift, this.phase);
}

class SnowService extends ChangeNotifier {
  SnowService._();
  static final SnowService instance = SnowService._();

  bool enabled = true;
  final _rnd = math.Random(42);
  late List<Snowflake> flakes;
  double _t = 0;
  Timer? _timer;

  // сугробы: ключ плитки -> нормализованная высота 0..1
  final Map<String, double> piles = {};
  final Map<String, DateTime> _shakeAt = {};

  Future<void> init() async {
    final box = Hive.box('vmeste_tv_prefs');
    var v = box.get('snow_on');
    if (v == null) {
      final n = DateTime.now();
      v = (n.month == 12) || (n.month == 1 && n.day <= 15);
    }
    enabled = v as bool;
    flakes = List.generate(90, (_) => _newFlake(true));
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
    notifyListeners();
  }

  Snowflake _newFlake(bool anywhere) {
    return Snowflake(
      _rnd.nextDouble(),
      anywhere ? _rnd.nextDouble() : -0.05,
      1.2 + _rnd.nextDouble() * 3.2,
      0.0006 + _rnd.nextDouble() * 0.0016,
      (_rnd.nextDouble() - 0.5) * 0.0008,
      _rnd.nextDouble() * math.pi * 2,
    );
  }

  void _tick() {
    if (!enabled) return;
    _t += 0.033;
    for (final f in flakes) {
      f.y += f.speed;
      f.x += f.drift + math.sin(_t + f.phase) * 0.0003;
      if (f.y > 1.05 || f.x < -0.05 || f.x > 1.05) {
        final n = _newFlake(false);
        f.x = n.x; f.y = n.y; f.r = n.r; f.speed = n.speed;
        f.drift = n.drift; f.phase = n.phase;
      }
    }
    // сугробы медленно растут
    piles.updateAll((k, v) => (v + 0.0006).clamp(0.0, 0.5));
    notifyListeners();
  }

  /// Стряхнуть снег с плитки (фокус/клик) — приятный хруст.
  void shake(String key) {
    piles[key] = 0.0;
    _shakeAt[key] = DateTime.now();
    notifyListeners();
  }

  double pile(String key) => piles.putIfAbsent(key, () => 0.0);

  Future<void> setEnabled(bool v) async {
    enabled = v;
    await Hive.box('vmeste_tv_prefs').put('snow_on', v);
    notifyListeners();
  }
}

/// Глобальный падающий снег (поверх всего).
class SnowLayer extends StatelessWidget {
  const SnowLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SnowService.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (_, __) {
        if (!s.enabled) return const SizedBox.shrink();
        return IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _SnowPainter(s.flakes, s._t),
          ),
        );
      },
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<Snowflake> flakes;
  final double t;
  _SnowPainter(this.flakes, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withOpacity(0.85);
    for (final f in flakes) {
      p.color = Colors.white.withOpacity(0.45 + 0.4 * (f.r / 4.4));
      canvas.drawCircle(
        Offset(f.x * size.width, f.y * size.height),
        f.r,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => true;
}

/// Сугроб на верхней кромке плитки/карточки.
class SnowPile extends StatelessWidget {
  final String id;
  final double radius;
  const SnowPile({super.key, required this.id, this.radius = 16});

  @override
  Widget build(BuildContext context) {
    final s = SnowService.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (_, __) {
        if (!s.enabled) return const SizedBox.shrink();
        final h = s.pile(id);
        return Positioned(
          left: 0, right: 0, top: 0,
          height: 26 + h * 40,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _PilePainter(h, radius),
            ),
          ),
        );
      },
    );
  }
}

class _PilePainter extends CustomPainter {
  final double h;
  final double radius;
  _PilePainter(this.h, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    if (h <= 0.001) return;
    // Клип под скруглённые верхние углы — чтобы снег не вылезал за округление.
    canvas.clipRRect(RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    ));
    // Снежная шапка, прилегающая к верхней грани: плоский верх (y=0), волнистый низ.
    final depth = 10 + h * 20;
    final amp = 3 + h * 7;
    final path = Path()..moveTo(0, 0);
    path.lineTo(size.width, 0);
    const steps = 18;
    for (var i = steps; i >= 0; i--) {
      final x = size.width * i / steps;
      final y = depth + amp * math.sin(i * 0.7 + h * 5) + amp * 0.5 * math.sin(i * 1.9);
      path.lineTo(x, y);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, 0),
          Offset(0, depth + amp),
          [Colors.white, const Color(0xFFE3EEF9)],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _PilePainter old) => old.h != h;
}

// tv/lib/services/gamepad_service.dart
//
// Геймпад через XInput: радиальная мёртвая зона, кривая отклика,
// аналоговые стики и триггеры, тактильная отдача (XInputSetState),
// настраиваемые скорости/зона/инверсия, события подключения.

import 'dart:async';
import 'dart:ffi';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

final class _XInputGamepad extends Struct {
  @Uint16()
  external int wButtons;
  @Uint8()
  external int bLeftTrigger;
  @Uint8()
  external int bRightTrigger;
  @Int16()
  external int sThumbLX;
  @Int16()
  external int sThumbLY;
  @Int16()
  external int sThumbRX;
  @Int16()
  external int sThumbRY;
}

final class _XInputState extends Struct {
  @Uint32()
  external int dwPacketNumber;
  external _XInputGamepad gamepad;
}

final class _XInputVibration extends Struct {
  @Uint16()
  external int wLeftMotorSpeed;
  @Uint16()
  external int wRightMotorSpeed;
}

enum TvPadButton { up, down, left, right, a, b, x, y, start, back, lb, rb, l3, r3 }

enum TvStickDir { up, down, left, right }

class GamepadService extends ChangeNotifier {
  GamepadService._();
  static final GamepadService instance = GamepadService._();

  static const int startMask = 0x0010;

  static const Map<int, TvPadButton> _masks = {
    0x0001: TvPadButton.up,
    0x0002: TvPadButton.down,
    0x0004: TvPadButton.left,
    0x0008: TvPadButton.right,
    0x0010: TvPadButton.start,
    0x0020: TvPadButton.back,
    0x0100: TvPadButton.lb,
    0x0200: TvPadButton.rb,
    0x0040: TvPadButton.l3,
    0x0080: TvPadButton.r3,
    0x1000: TvPadButton.a,
    0x2000: TvPadButton.b,
    0x4000: TvPadButton.x,
    0x8000: TvPadButton.y,
  };

  // ---- настройки (Hive) ----
  double cursorSpeed = 1.0;
  double cursorAccel = 1.0;
  double scrollSpeed = 1.0;
  bool invertScroll = false;
  double deadzone = 0.18;
  bool vibration = true;

  Future<void> loadSettings() async {
    final box = Hive.box('vmeste_tv_prefs');
    cursorSpeed = (box.get('pad_speed', defaultValue: 1.0) as num).toDouble();
    cursorAccel = (box.get('pad_accel', defaultValue: 1.0) as num).toDouble();
    scrollSpeed = (box.get('pad_scroll', defaultValue: 1.0) as num).toDouble();
    invertScroll = box.get('pad_invert', defaultValue: false) as bool;
    deadzone = (box.get('pad_dz', defaultValue: 0.18) as num).toDouble();
    vibration = box.get('pad_rumble', defaultValue: true) as bool;
    notifyListeners();
  }

  Future<void> _save(String key, Object value) async {
    await Hive.box('vmeste_tv_prefs').put(key, value);
    notifyListeners();
  }

  Future<void> setCursorSpeed(double v) {
    cursorSpeed = v.clamp(0.4, 3.0);
    return _save('pad_speed', cursorSpeed);
  }

  Future<void> setCursorAccel(double v) {
    cursorAccel = v.clamp(0.0, 2.0);
    return _save('pad_accel', cursorAccel);
  }

  Future<void> setScrollSpeed(double v) {
    scrollSpeed = v.clamp(0.4, 3.0);
    return _save('pad_scroll', scrollSpeed);
  }

  Future<void> setInvertScroll(bool v) {
    invertScroll = v;
    return _save('pad_invert', v);
  }

  Future<void> setDeadzone(double v) {
    deadzone = v.clamp(0.05, 0.4);
    return _save('pad_dz', deadzone);
  }

  Future<void> setVibration(bool v) {
    vibration = v;
    return _save('pad_rumble', v);
  }

  // ---- состояние ----
  final _buttons = StreamController<TvPadButton>.broadcast();
  final _stick = StreamController<TvStickDir>.broadcast();
  final _conn = StreamController<bool>.broadcast();

  final ValueNotifier<bool> connected = ValueNotifier(false);
  final ValueNotifier<Offset> leftStick = ValueNotifier(Offset.zero);
  final ValueNotifier<Offset> rightStick = ValueNotifier(Offset.zero);
  final ValueNotifier<double> leftTrigger = ValueNotifier(0);
  final ValueNotifier<double> rightTrigger = ValueNotifier(0);
  final ValueNotifier<int> heldButtons = ValueNotifier(0);

  Stream<TvPadButton> get buttons => _buttons.stream;
  Stream<TvStickDir> get stick => _stick.stream;
  Stream<bool> get connection => _conn.stream;

  int Function(int, Pointer<_XInputState>)? _getState;
  int Function(int, Pointer<_XInputVibration>)? _setState;
  Pointer<_XInputState>? _state;
  Pointer<_XInputVibration>? _vib;
  Timer? _timer;
  Timer? _rumbleTimer;

  final List<int> _prev = [0, 0, 0, 0];
  final List<TvPadButton?> _dpadDir = [null, null, null, null];
  final List<int> _dpadNext = [0, 0, 0, 0];
  final List<TvStickDir?> _stickDir = [null, null, null, null];
  final List<int> _stickNext = [0, 0, 0, 0];

  void init() {
    if (_timer != null) return;
    for (final name in ['xinput1_4.dll', 'xinput9_1_0.dll']) {
      try {
        final lib = DynamicLibrary.open(name);
        _getState = lib.lookupFunction<
            Uint32 Function(Uint32, Pointer<_XInputState>),
            int Function(int, Pointer<_XInputState>)>('XInputGetState');
        try {
          _setState = lib.lookupFunction<
              Uint32 Function(Uint32, Pointer<_XInputVibration>),
              int Function(int, Pointer<_XInputVibration>)>('XInputSetState');
        } catch (_) {}
        break;
      } catch (_) {}
    }
    if (_getState == null) return;
    _state = calloc<_XInputState>();
    _vib = calloc<_XInputVibration>();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _poll());
  }

  /// Радиальная мёртвая зона + кривая отклика (precise в начале, быстрый в конце).
  Offset _shape(int rawX, int rawY) {
    final x = rawX / 32767.0;
    final y = rawY / 32767.0;
    final mag = math.sqrt(x * x + y * y);
    if (mag < deadzone || mag == 0) return Offset.zero;
    final clamped = mag > 1.0 ? 1.0 : mag;
    final n = (clamped - deadzone) / (1.0 - deadzone);
    final curved = math.pow(n, 1.0 + cursorAccel).toDouble();
    return Offset(x / mag * curved, y / mag * curved);
  }

  Offset _bigger(Offset a, Offset b) =>
      (a.dx * a.dx + a.dy * a.dy) >= (b.dx * b.dx + b.dy * b.dy) ? a : b;

  void _poll() {
    final getState = _getState;
    final state = _state;
    if (getState == null || state == null) return;

    bool any = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    var l = Offset.zero;
    var r = Offset.zero;
    double lt = 0;
    double rt = 0;
    int held = 0;

    for (int i = 0; i < 4; i++) {
      if (getState(i, state) != 0) {
        _prev[i] = 0;
        _dpadDir[i] = null;
        _stickDir[i] = null;
        continue;
      }
      any = true;
      final g = state.ref.gamepad;
      final cur = g.wButtons;
      final pressed = cur & ~_prev[i];
      _prev[i] = cur;
      held |= cur;

      _masks.forEach((mask, btn) {
        if ((pressed & mask) != 0) _buttons.add(btn);
      });

      // повтор крестовины при удержании
      TvPadButton? hold;
      if ((cur & 0x0001) != 0) {
        hold = TvPadButton.up;
      } else if ((cur & 0x0002) != 0) {
        hold = TvPadButton.down;
      } else if ((cur & 0x0004) != 0) {
        hold = TvPadButton.left;
      } else if ((cur & 0x0008) != 0) {
        hold = TvPadButton.right;
      }
      if (hold != _dpadDir[i]) {
        _dpadDir[i] = hold;
        _dpadNext[i] = now + 320;
      } else if (hold != null && now >= _dpadNext[i]) {
        _buttons.add(hold);
        _dpadNext[i] = now + 110;
      }

      l = _bigger(l, _shape(g.sThumbLX, g.sThumbLY));
      r = _bigger(r, _shape(g.sThumbRX, g.sThumbRY));
      lt = math.max(lt, g.bLeftTrigger / 255.0);
      rt = math.max(rt, g.bRightTrigger / 255.0);

      // дискретные направления левого стика (для фокуса)
      const dz = 11000;
      final lx = g.sThumbLX;
      final ly = g.sThumbLY;
      TvStickDir? dir;
      if (ly.abs() >= lx.abs()) {
        if (ly > dz) {
          dir = TvStickDir.up;
        } else if (ly < -dz) {
          dir = TvStickDir.down;
        }
      } else {
        if (lx > dz) {
          dir = TvStickDir.right;
        } else if (lx < -dz) {
          dir = TvStickDir.left;
        }
      }
      if (dir != _stickDir[i]) {
        _stickDir[i] = dir;
        if (dir != null) {
          _stick.add(dir);
          _stickNext[i] = now + 320;
        }
      } else if (dir != null && now >= _stickNext[i]) {
        _stick.add(dir);
        _stickNext[i] = now + 110;
      }
    }

    leftStick.value = l;
    rightStick.value = r;
    leftTrigger.value = lt < 0.06 ? 0 : lt;
    rightTrigger.value = rt < 0.06 ? 0 : rt;
    heldButtons.value = held;

    if (connected.value != any) {
      connected.value = any;
      _conn.add(any);
      if (!any) _stopRumble();
    }
  }

  // ---- тактильная отдача ----

  void rumble({double left = 0.30, double right = 0.22, int ms = 55}) {
    if (!vibration || _setState == null || _vib == null || !connected.value) return;
    _vib!.ref.wLeftMotorSpeed = (left.clamp(0.0, 1.0) * 65535).round();
    _vib!.ref.wRightMotorSpeed = (right.clamp(0.0, 1.0) * 65535).round();
    for (var i = 0; i < 4; i++) {
      _setState!(i, _vib!);
    }
    _rumbleTimer?.cancel();
    _rumbleTimer = Timer(Duration(milliseconds: ms), _stopRumble);
  }

  void tap() => rumble(left: 0.22, right: 0.16, ms: 40);
  void confirm() => rumble(left: 0.34, right: 0.26, ms: 60);
  void deny() => rumble(left: 0.5, right: 0.5, ms: 110);

  void _stopRumble() {
    if (_setState == null || _vib == null) return;
    _vib!.ref.wLeftMotorSpeed = 0;
    _vib!.ref.wRightMotorSpeed = 0;
    for (var i = 0; i < 4; i++) {
      _setState!(i, _vib!);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rumbleTimer?.cancel();
    _stopRumble();
    if (_state != null) calloc.free(_state!);
    if (_vib != null) calloc.free(_vib!);
    _buttons.close();
    _stick.close();
    _conn.close();
    super.dispose();
  }
}

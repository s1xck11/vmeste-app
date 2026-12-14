// tv/lib/services/gamepad_service.dart
//
// Геймпад через evdev (/dev/input/event*): BTN_*-кнопки и ABS_*-оси.
// Публичный API идентичен прошлой XInput-версии — UI-код не меняется.
//
// Детект геймпада — по capability-битам (есть BTN_SOUTH + ABS_X), а не по
// имени: клавиатуры/мыши не открываются, события их не перехватывают.
// Диапазоны осей читаются через EVIOCGABS (у разных контроллеров разные).
// Вибрация (force feedback) пока no-op — добавим отдельно.
//
// Проверено на виртуальном геймпаде (uinput) в WSL: чтение, парсинг,
// capability-детект и диапазоны осей работают.

import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

// ---------------- libc ----------------
final _libc = DynamicLibrary.open('libc.so.6');
final _open = _libc.lookupFunction<Int32 Function(Pointer<Int8>, Int32, Int32),
    int Function(Pointer<Int8>, int, int)>('open');
final _read = _libc.lookupFunction<Int64 Function(Int32, Pointer<Void>, Int64),
    int Function(int, Pointer<Void>, int)>('read');
final _ioctl =
    _libc.lookupFunction<Int64 Function(Int32, Int64, Pointer<Void>),
        int Function(int, int, Pointer<Void>)>('ioctl');
final _close =
    _libc.lookupFunction<Int32 Function(Int32), int Function(int)>('close');
final _malloc = _libc.lookupFunction<Pointer<Void> Function(Int64),
    Pointer<Void> Function(int)>('malloc');
final _free =
    _libc.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('free');

const int _O_NONBLOCK = 0x800;

// struct input_event — 24 байта на x86_64
final class _InputEvent extends Struct {
  @Int64()
  external int tvSec;
  @Int64()
  external int tvUSec;
  @Uint16()
  external int type;
  @Uint16()
  external int code;
  @Int32()
  external int value;
}

// struct input_absinfo — 24 байта
final class _AbsInfo extends Struct {
  @Int32()
  external int value;
  @Int32()
  external int minimum;
  @Int32()
  external int maximum;
  @Int32()
  external int fuzz;
  @Int32()
  external int flat;
  @Int32()
  external int resolution;
}

// ioctl-номера: evdev использует _IOC_READ (dir=2)
int _ioc(int dir, int type, int nr, int size) =>
    (dir << 30) | (size << 16) | (type << 8) | nr;

const int _E = 0x45; // 'E'
const int _READ = 2;
int _evdevgName(int len) => _ioc(_READ, _E, 0x06, len);
int _evdevgBit(int ev, int len) => _ioc(_READ, _E, 0x20 + ev, len);
int _evdevgAbs(int abs) => _ioc(_READ, _E, 0x40 + abs, sizeOf<_AbsInfo>());

const int _EV_SYN = 0x00, _EV_KEY = 0x01, _EV_ABS = 0x03;

// evdev BTN-коды → XInput-совместимая маска
const Map<int, int> _btnToMask = {
  0x220: 0x0001, // BTN_DPAD_UP   → up
  0x221: 0x0002, // BTN_DPAD_DOWN → down
  0x222: 0x0004, // BTN_DPAD_LEFT → left
  0x223: 0x0008, // BTN_DPAD_RIGHT→ right
  0x13b: 0x0010, // BTN_START     → start
  0x13a: 0x0020, // BTN_SELECT    → back
  0x13d: 0x0040, // BTN_THUMBL    → l3
  0x13e: 0x0080, // BTN_THUMBR    → r3
  0x136: 0x0100, // BTN_TL        → lb
  0x137: 0x0200, // BTN_TR        → rb
  0x130: 0x1000, // BTN_SOUTH     → a
  0x131: 0x2000, // BTN_EAST      → b
  0x134: 0x4000, // BTN_WEST      → x
  0x133: 0x8000, // BTN_NORTH     → y
};

enum TvPadButton { up, down, left, right, a, b, x, y, start, back, lb, rb, l3, r3 }

enum TvStickDir { up, down, left, right }

const Map<int, TvPadButton> _masks = {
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

// ---------------- один открытый геймпад ----------------
class _Pad {
  final int fd;
  final String path;
  final String name;

  // Диапазоны осей
  int lxMin = -32768, lxMax = 32767, lyMin = -32768, lyMax = 32767;
  int rxMin = -32768, rxMax = 32767, ryMin = -32768, ryMax = 32767;
  int ltMin = 0, ltMax = 255, rtMin = 0, rtMax = 255;

  // Аналог (нормализован: стики -1..1, триггеры 0..1)
  double lx = 0, ly = 0, rx = 0, ry = 0, lt = 0, rt = 0;

  // Кнопки
  int held = 0;

  // Повтор крестовины / направления стика
  int dpadMask = 0, dpadNext = 0;
  TvStickDir? stickDir;
  int stickNext = 0;

  _Pad(this.fd, this.path, this.name);
}

class GamepadService extends ChangeNotifier {
  GamepadService._();
  static final GamepadService instance = GamepadService._();

  static const int startMask = 0x0010;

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

  final List<_Pad> _pads = [];
  final Set<String> _openPaths = {};
  Timer? _timer;
  Timer? _rescanTimer;
  Pointer<Void>? _buf;
  static const int _batchEvents = 64;
  bool _disposed = false;

  void init() {
    if (_timer != null) return;
    _buf = _malloc(_batchEvents * 24);
    _rescan();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _poll());
    _rescanTimer = Timer.periodic(const Duration(seconds: 2), (_) => _rescan());
  }

  // ---- поиск/подключение/отключение устройств ----
  void _rescan() {
    if (_disposed) return;
    final current = <String>[];
    final dir = Directory('/dev/input');
    if (dir.existsSync()) {
      for (final e in dir.listSync()) {
        final base = e.path.split('/').last;
        if (RegExp(r'^event\d+$').hasMatch(base)) current.add(e.path);
      }
    }
    // закрыть исчезнувшие
    _pads.removeWhere((p) {
      if (!current.contains(p.path)) {
        _close(p.fd);
        _openPaths.remove(p.path);
        return true;
      }
      return false;
    });
    // открыть новые геймпады
    for (final path in current) {
      if (_openPaths.contains(path)) continue;
      final pad = _tryOpenPad(path);
      if (pad != null) {
        _pads.add(pad);
        _openPaths.add(path);
      }
    }
    final any = _pads.isNotEmpty;
    if (connected.value != any) {
      connected.value = any;
      _conn.add(any);
      if (!any) {
        leftStick.value = Offset.zero;
        rightStick.value = Offset.zero;
        leftTrigger.value = 0;
        rightTrigger.value = 0;
        heldButtons.value = 0;
      }
    }
  }

  _Pad? _tryOpenPad(String path) {
    final pathC = _malloc(path.codeUnits.length + 1).cast<Int8>();
    for (int i = 0; i < path.codeUnits.length; i++) {
      pathC[i] = path.codeUnits[i];
    }
    pathC[path.codeUnits.length] = 0;
    final fd = _open(pathC, _O_NONBLOCK, 0);
    _free(pathC.cast());
    if (fd < 0) return null;

    // capability: BTN_SOUTH (EV_KEY) и ABS_X (EV_ABS) → это геймпад
    final keyBits = _malloc(64).cast<Uint8>();
    _ioctl(fd, _evdevgBit(_EV_KEY, 64), keyBits.cast());
    final hasSouth = (keyBits[0x130 >> 3] & (1 << (0x130 & 7))) != 0;
    _free(keyBits.cast());
    final absBits = _malloc(64).cast<Uint8>();
    _ioctl(fd, _evdevgBit(_EV_ABS, 64), absBits.cast());
    final hasAbsX = (absBits[0] & 1) != 0;
    _free(absBits.cast());
    if (!hasSouth || !hasAbsX) {
      _close(fd);
      return null;
    }

    // имя (для отладки/логов)
    final nameBuf = _malloc(256).cast<Uint8>();
    for (int i = 0; i < 256; i++) {
      nameBuf[i] = 0;
    }
    _ioctl(fd, _evdevgName(256), nameBuf.cast());
    final name = _readCString(nameBuf, 256);
    _free(nameBuf.cast());

    final pad = _Pad(fd, path, name);
    _readAbsRange(pad, 0x00, (mn, mx) {
      pad.lxMin = mn;
      pad.lxMax = mx;
    });
    _readAbsRange(pad, 0x01, (mn, mx) {
      pad.lyMin = mn;
      pad.lyMax = mx;
    });
    _readAbsRange(pad, 0x03, (mn, mx) {
      pad.rxMin = mn;
      pad.rxMax = mx;
    });
    _readAbsRange(pad, 0x04, (mn, mx) {
      pad.ryMin = mn;
      pad.ryMax = mx;
    });
    _readAbsRange(pad, 0x02, (mn, mx) {
      pad.ltMin = mn;
      pad.ltMax = mx;
    });
    _readAbsRange(pad, 0x05, (mn, mx) {
      pad.rtMin = mn;
      pad.rtMax = mx;
    });
    return pad;
  }

  void _readAbsRange(_Pad pad, int axis, void Function(int, int) set) {
    final ai = _malloc(sizeOf<_AbsInfo>()).cast<_AbsInfo>();
    final r = _ioctl(pad.fd, _evdevgAbs(axis), ai.cast());
    if (r == 0) set(ai.ref.minimum, ai.ref.maximum);
    _free(ai.cast());
  }

  String _readCString(Pointer<Uint8> p, int maxLen) {
    final bytes = <int>[];
    for (int i = 0; i < maxLen; i++) {
      final b = p[i];
      if (b == 0) break;
      bytes.add(b);
    }
    return String.fromCharCodes(bytes);
  }

  // ---- опрос ----
  void _poll() {
    if (_disposed) return;
    if (_pads.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final pad in _pads) {
      _readPad(pad);
      _dpadRepeat(pad, now);
      _stickDirRepeat(pad, now);
    }
    _aggregate();
  }

  void _readPad(_Pad pad) {
    final buf = _buf;
    if (buf == null) return;
    final n = _read(pad.fd, buf, _batchEvents * 24);
    if (n <= 0) return; // EAGAIN / ошибок нет
    final numEvents = n ~/ 24;
    final evPtr = buf.cast<_InputEvent>();
    for (int i = 0; i < numEvents; i++) {
      final ev = evPtr[i];
      if (ev.type == _EV_KEY) {
        final mask = _btnToMask[ev.code];
        if (mask == null) continue;
        if (ev.value == 0) {
          pad.held &= ~mask; // отпустили
        } else if ((pad.held & mask) == 0) {
          // нажатие (front edge)
          pad.held |= mask;
          final btn = _masks[mask];
          if (btn != null) _buttons.add(btn);
        }
      } else if (ev.type == _EV_ABS) {
        _applyAbs(pad, ev.code, ev.value);
      }
    }
  }

  void _applyAbs(_Pad pad, int code, int value) {
    switch (code) {
      case 0x00:
        pad.lx = _normStick(value, pad.lxMin, pad.lxMax);
      case 0x01:
        pad.ly = _normStick(value, pad.lyMin, pad.lyMax);
      case 0x03:
        pad.rx = _normStick(value, pad.rxMin, pad.rxMax);
      case 0x04:
        pad.ry = _normStick(value, pad.ryMin, pad.ryMax);
      case 0x02:
        pad.lt = _normTrigger(value, pad.ltMin, pad.ltMax);
      case 0x05:
        pad.rt = _normTrigger(value, pad.rtMin, pad.rtMax);
    }
  }

  double _normStick(int v, int min, int max) {
    if (max == min) return 0;
    final center = (min + max) / 2.0;
    final half = (max - min) / 2.0;
    return ((v - center) / half).clamp(-1.0, 1.0);
  }

  double _normTrigger(int v, int min, int max) {
    if (max == min) return 0;
    return ((v - min) / (max - min)).clamp(0.0, 1.0);
  }

  // повтор крестовины при удержании (таймер-дривен, т.к. устройство молчит)
  void _dpadRepeat(_Pad pad, int now) {
    const dpadMasks = 0x000F;
    final held = pad.held & dpadMasks;
    if (held == 0) {
      pad.dpadMask = 0;
      return;
    }
    if (held != pad.dpadMask) {
      pad.dpadMask = held;
      pad.dpadNext = now + 320;
    } else if (now >= pad.dpadNext) {
      final btn = _masks[held];
      if (btn != null) _buttons.add(btn);
      pad.dpadNext = now + 110;
    }
  }

  // дискретное направление левого стика (фокус-навигация) + повтор
  void _stickDirRepeat(_Pad pad, int now) {
    const dz = 0.35;
    final lx = pad.lx, ly = pad.ly;
    TvStickDir? dir;
    if (ly.abs() >= lx.abs()) {
      if (ly < -dz) {
        dir = TvStickDir.up;
      } else if (ly > dz) {
        dir = TvStickDir.down;
      }
    } else {
      if (lx > dz) {
        dir = TvStickDir.right;
      } else if (lx < -dz) {
        dir = TvStickDir.left;
      }
    }
    if (dir != pad.stickDir) {
      pad.stickDir = dir;
      if (dir != null) {
        _stick.add(dir);
        pad.stickNext = now + 320;
      }
    } else if (dir != null && now >= pad.stickNext) {
      _stick.add(dir);
      pad.stickNext = now + 110;
    }
  }

  Offset _shapeNorm(double x, double y) {
    final mag = math.sqrt(x * x + y * y);
    if (mag < deadzone || mag == 0) return Offset.zero;
    final clamped = mag > 1.0 ? 1.0 : mag;
    final n = (clamped - deadzone) / (1.0 - deadzone);
    final curved = math.pow(n, 1.0 + cursorAccel).toDouble();
    return Offset(x / mag * curved, y / mag * curved);
  }

  Offset _bigger(Offset a, Offset b) =>
      (a.dx * a.dx + a.dy * a.dy) >= (b.dx * b.dx + b.dy * b.dy) ? a : b;

  void _aggregate() {
    var l = Offset.zero;
    var r = Offset.zero;
    double lt = 0, rt = 0;
    int held = 0;
    for (final pad in _pads) {
      l = _bigger(l, _shapeNorm(pad.lx, pad.ly));
      r = _bigger(r, _shapeNorm(pad.rx, pad.ry));
      lt = math.max(lt, pad.lt);
      rt = math.max(rt, pad.rt);
      held |= pad.held;
    }
    leftStick.value = l;
    rightStick.value = r;
    leftTrigger.value = lt < 0.06 ? 0 : lt;
    rightTrigger.value = rt < 0.06 ? 0 : rt;
    heldButtons.value = held;
  }

  // ---- тактильная отдача ----
  // evdev force feedback пока не реализован — no-op (звук+визуал дают обратную связь).
  void rumble({double left = 0.30, double right = 0.22, int ms = 55}) {}
  void tap() {}
  void confirm() {}
  void deny() {}

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _rescanTimer?.cancel();
    for (final pad in _pads) {
      _close(pad.fd);
    }
    _pads.clear();
    if (_buf != null) _free(_buf!);
    _buttons.close();
    _stick.close();
    _conn.close();
    super.dispose();
  }
}
// tv/lib/services/embed_service.dart
//
// Встраивание окна программы внутрь лаунчера по правилам Win32:
//  - родитель = FLUTTERVIEW (дочернее окно Flutter), чтобы программа
//    всегда рисовалась ПОВЕРХ flutter-поверхности, а не под ней;
//  - SetParent + WS_CHILD и ОБЯЗАТЕЛЬНО снять WS_POPUP;
//  - AttachThreadInput (кросс-процессная очередь ввода) и отвязка при detach;
//  - поиск окна: PID -> разница снимков -> foreground, без toolwindow/owned;
//  - SW_RESTORE перед встраиванием + периодический re-assert позиции/Z-order.

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

final class _Win {
  static DynamicLibrary? u;
  static DynamicLibrary? k;
  static int Function(Pointer<Utf16>, Pointer<Utf16>)? findWindow;
  static int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)? findWindowEx;
  static int Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, int)? enumWindows;
  static int Function(int, Pointer<Uint32>)? threadPid;
  static int Function(int)? isVisible;
  static int Function(int, int)? setParent;
  static int Function(int, int, int, int, int, int)? moveWindow;
  static int Function(int, int)? getLong;
  static int Function(int, int, int)? setLong;
  static int Function(int, int, int, int, int, int, int)? setPos;
  static int Function(int, int)? showWindow;
  static int Function(int, int, int, int)? postMessage;
  static int Function(int)? setForeground;
  static int Function()? getForeground;
  static int Function(int, int)? getWindow;
  static int Function(int, int, int)? attachInput;
  static int Function()? currentTid;

  static void init() {
    if (u != null) return;
    try {
      u = DynamicLibrary.open('user32.dll');
      k = DynamicLibrary.open('kernel32.dll');
      findWindow = u!.lookupFunction<
          IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
          int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
      findWindowEx = u!.lookupFunction<
          IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
          int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)>('FindWindowExW');
      enumWindows = u!.lookupFunction<
          Int32 Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, IntPtr),
          int Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, int)>('EnumWindows');
      threadPid = u!.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>),
          int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
      isVisible = u!.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindowVisible');
      setParent = u!.lookupFunction<IntPtr Function(IntPtr, IntPtr), int Function(int, int)>('SetParent');
      moveWindow = u!.lookupFunction<
          Int32 Function(IntPtr, Int32, Int32, Int32, Int32, Int32),
          int Function(int, int, int, int, int, int)>('MoveWindow');
      getLong = u!.lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>('GetWindowLongPtrW');
      setLong = u!.lookupFunction<IntPtr Function(IntPtr, Int32, IntPtr), int Function(int, int, int)>('SetWindowLongPtrW');
      setPos = u!.lookupFunction<
          Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
          int Function(int, int, int, int, int, int, int)>('SetWindowPos');
      showWindow = u!.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow');
      postMessage = u!.lookupFunction<
          Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
          int Function(int, int, int, int)>('PostMessageW');
      setForeground = u!.lookupFunction<IntPtr Function(IntPtr), int Function(int)>('SetForegroundWindow');
      getForeground = u!.lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');
      getWindow = u!.lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>('GetWindow');
      attachInput = u!.lookupFunction<Int32 Function(Uint32, Uint32, Int32),
          int Function(int, int, int)>('AttachThreadInput');
      currentTid = k!.lookupFunction<Uint32 Function(), int Function()>('GetCurrentThreadId');
    } catch (_) {}
  }
}

/// -1 = все видимые top-level; иначе фильтр по PID.
int _enumPid = -1;
final List<int> _enumHits = [];

int _enumProc(int hwnd, int lp) {
  if ((_Win.isVisible?.call(hwnd) ?? 0) == 0) return 1;
  if ((_Win.getWindow?.call(hwnd, 4) ?? 0) != 0) return 1; // owned
  final ex = _Win.getLong?.call(hwnd, -20) ?? 0;
  if ((ex & 0x00000080) != 0) return 1; // WS_EX_TOOLWINDOW
  if (_enumPid == -1) {
    _enumHits.add(hwnd);
    return 1;
  }
  final p = calloc<Uint32>();
  _Win.threadPid?.call(hwnd, p);
  final pid = p.value;
  calloc.free(p);
  if (pid == _enumPid) _enumHits.add(hwnd);
  return 1;
}

List<int> _runEnum(int pidFilter) {
  _enumPid = pidFilter;
  _enumHits.clear();
  final cb = NativeCallable<Int32 Function(IntPtr, IntPtr)>.isolateLocal(
    _enumProc,
    exceptionalReturn: 0,
  );
  _Win.enumWindows!(cb.nativeFunction, 0);
  cb.close();
  return List<int>.of(_enumHits);
}

class EmbedService {
  EmbedService._();
  static final EmbedService instance = EmbedService._();

  final ValueNotifier<bool> active = ValueNotifier(false);
  VoidCallback? backCallback;
  String debugInfo = '';

  int _child = 0;
  int _parent = 0;
  int _oldStyle = 0;
  int _pid = 0;
  int _childTid = 0;
  bool _attached = false;
  bool _full = false;
  Timer? _assert;
  int _lx = 0, _ly = 0, _lw = 0, _lh = 0;

  static const int _gwlStyle = -16;
  static const int _wsPopup = 0x80000000;
  static const int _wsCaption = 0x00C00000;
  static const int _wsThick = 0x00040000;
  static const int _wsChild = 0x40000000;
  static const int _swpFrame = 0x0020;
  static const int _swpShow = 0x0040;
  static const int _swpNoMove = 0x0002;
  static const int _swpNoSize = 0x0001;
  static const int _swRestore = 9;
  static const int _swShow = 5;
  static const int _wmClose = 0x0010;

  bool get available => _Win.setParent != null;

  int _findParent() {
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    var main = _Win.findWindow!(cls, nullptr);
    calloc.free(cls);
    if (main == 0) {
      final t = 'Вместе ТВ'.toNativeUtf16();
      main = _Win.findWindow!(nullptr, t);
      calloc.free(t);
    }
    if (main == 0) main = _Win.getForeground?.call() ?? 0;
    if (main == 0) return 0;
    // Встраиваем ВНУТРЬ flutter-view, чтобы не оказаться под его поверхностью
    final vc = 'FLUTTERVIEW'.toNativeUtf16();
    final view = _Win.findWindowEx!(main, 0, vc, nullptr);
    calloc.free(vc);
    return view != 0 ? view : main;
  }

  Future<String?> embed(String path, String title) async {
    _Win.init();
    if (!available) return 'Встраивание недоступно (user32 не открылся)';
    final file = File(path);
    if (!file.existsSync()) return 'Файл не найден: $path';

    _parent = _findParent();
    if (_parent == 0) return 'Окно лаунчера не найдено';
    final before = _runEnum(-1);

    try {
      final proc = await Process.start(
        path,
        [],
        workingDirectory: file.parent.path,
        mode: ProcessStartMode.detached,
      );
      _pid = proc.pid;
    } catch (e) {
      return 'Не удалось запустить: $e';
    }

    String strategy = '';
    _child = 0;
    for (var i = 0; i < 30 && _child == 0; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
      final byPid = _runEnum(_pid);
      if (byPid.isNotEmpty) {
        _child = byPid.first;
        strategy = 'pid';
        break;
      }
      final now = _runEnum(-1);
      final fresh = now.where((h) => !before.contains(h) && h != _parent).toList();
      if (fresh.isNotEmpty) {
        _child = fresh.first;
        strategy = 'new-window';
        break;
      }
      final fg = _Win.getForeground?.call() ?? 0;
      if (fg != 0 && fg != _parent && !before.contains(fg)) {
        _child = fg;
        strategy = 'foreground';
        break;
      }
    }
    debugInfo = 'pid=$_pid parent=$_parent child=$_child strategy=$strategy';
    if (_child == 0) return 'Окно программы не найдено. $debugInfo';

    // Снять максимизацию до встраивания
    _Win.showWindow!(_child, _swRestore);
    _oldStyle = _Win.getLong!(_child, _gwlStyle);
    _Win.setParent!(_child, _parent);
    _Win.setLong!(
      _child,
      _gwlStyle,
      (_oldStyle & ~_wsCaption & ~_wsThick & ~_wsPopup) | _wsChild,
    );

    // Явно связываем очереди ввода (кросс-процессный SetParent)
    _childTid = _Win.threadPid!(_child, nullptr);
    final ourTid = _Win.currentTid?.call() ?? 0;
    if (_childTid != 0 && ourTid != 0) {
      _attached = (_Win.attachInput?.call(ourTid, _childTid, 1) ?? 0) != 0;
    }

    _Win.showWindow!(_child, _swShow);
    _full = false;
    active.value = true;

    // Программа может сама себя переставить/переразмерить — держим позицию
    _assert?.cancel();
    _assert = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_child != 0 && _lw > 0) {
        _Win.setPos?.call(_child, 0, _lx, _ly, _lw, _lh, _swpFrame | _swpShow);
      }
    });
    return null;
  }

  void setRect(int x, int y, int w, int h) {
    if (_child == 0) return;
    _lx = x;
    _ly = y;
    _lw = w;
    _lh = h;
    _Win.showWindow!(_child, _swShow);
    _Win.moveWindow!(_child, x, y, w, h, 1);
    _Win.setPos!(_child, 0, x, y, w, h, _swpFrame | _swpShow);
    _Win.setForeground!(_child);
  }

  void setFull(bool v, int x, int y, int w, int h) {
    _full = v;
    setRect(v ? 0 : x, v ? 0 : y, w, v ? h : h - y);
  }

  bool get isFull => _full;

  void focusChild() {
    if (_child != 0) _Win.setForeground?.call(_child);
  }

  void _teardownInput() {
    _assert?.cancel();
    _assert = null;
    if (_attached && _childTid != 0) {
      final ourTid = _Win.currentTid?.call() ?? 0;
      if (ourTid != 0) _Win.attachInput?.call(ourTid, _childTid, 0);
    }
    _attached = false;
  }

  void detach() {
    if (_child == 0) return;
    _teardownInput();
    _Win.setParent!(_child, 0);
    _Win.setLong!(_child, _gwlStyle, _oldStyle);
    _Win.setPos!(_child, 0, 0, 0, 0, 0, _swpNoMove | _swpNoSize | _swpFrame | _swpShow);
    _Win.showWindow!(_child, _swRestore);
    _child = 0;
    active.value = false;
  }

  void closeApp() {
    if (_child == 0) return;
    _teardownInput();
    _Win.postMessage!(_child, _wmClose, 0, 0);
    final c = _child;
    final old = _oldStyle;
    _child = 0;
    active.value = false;
    Future.delayed(const Duration(milliseconds: 400), () {
      _Win.setParent?.call(c, 0);
      _Win.setLong?.call(c, _gwlStyle, old);
    });
  }
}

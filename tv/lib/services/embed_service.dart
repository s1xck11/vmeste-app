// tv/lib/services/embed_service.dart
//
// Встраивание окна программы без моргания, по правилам Win32:
//  - создаём СВОЙ пустой HWND-хост (airspace) внутри главного окна лаунчера,
//    sibling ПОВЕРХ FLUTTERVIEW; программу встраиваем в хост, а не в swapchain
//    Flutter — поэтому present Flutter не даёт чёрных вспышек;
//  - SetParent + WS_CHILD, снимаем WS_POPUP/caption/thickframe;
//  - null background brush (GCLP_HBRBACKGROUND=0) → нет чёрного erase;
//  - позиция/Z-order применяются ТОЛЬКО при реальном изменении (без таймеров);
//  - фокус через SetFocus + AttachThreadInput, без SetForegroundWindow-churn.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

typedef _WndProcNative = IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr);

final class _WndClassEx extends Struct {
  @Uint32()
  external int cbSize;
  @Uint32()
  external int style;
  external Pointer<NativeFunction<_WndProcNative>> lpfnWndProc;
  @Int32()
  external int cbClsExtra;
  @Int32()
  external int cbWndExtra;
  @IntPtr()
  external int hInstance;
  @IntPtr()
  external int hIcon;
  @IntPtr()
  external int hCursor;
  @IntPtr()
  external int hbrBackground;
  external Pointer<Utf16> lpszMenuName;
  external Pointer<Utf16> lpszClassName;
  @IntPtr()
  external int hIconSm;
}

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
  static int Function(int, int, int)? setClassLong;
  static int Function(int, int, int, int, int, int, int)? setPos;
  static int Function(int, int)? showWindow;
  static int Function(int, int, int, int)? postMessage;
  static int Function(int)? setFocus;
  static int Function()? getForeground;
  static int Function(int, int)? getWindow;
  static int Function(int, int, int)? attachInput;
  static int Function()? currentTid;
  static int Function(Pointer<_WndClassEx>)? registerClass;
  static int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, int, int, int,
      int, int, int, int, int)? createWindow;
  static int Function(Pointer<Utf16>)? getModule;
  static int Function(int)? destroyWindow;
  static Pointer<NativeFunction<_WndProcNative>>? defProc;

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

      threadPid = u!.lookupFunction<
          Uint32 Function(IntPtr, Pointer<Uint32>),
          int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');

      isVisible = u!.lookupFunction<
          Int32 Function(IntPtr),
          int Function(int)>('IsWindowVisible');

      setParent = u!.lookupFunction<
          IntPtr Function(IntPtr, IntPtr),
          int Function(int, int)>('SetParent');

      moveWindow = u!.lookupFunction<
          Int32 Function(IntPtr, Int32, Int32, Int32, Int32, Int32),
          int Function(int, int, int, int, int, int)>('MoveWindow');

      getLong = u!.lookupFunction<
          IntPtr Function(IntPtr, Int32),
          int Function(int, int)>('GetWindowLongPtrW');

      setLong = u!.lookupFunction<
          IntPtr Function(IntPtr, Int32, IntPtr),
          int Function(int, int, int)>('SetWindowLongPtrW');

      setClassLong = u!.lookupFunction<
          IntPtr Function(IntPtr, Int32, IntPtr),
          int Function(int, int, int)>('SetClassLongPtrW');

      setPos = u!.lookupFunction<
          Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
          int Function(int, int, int, int, int, int, int)>('SetWindowPos');

      showWindow = u!.lookupFunction<
          Int32 Function(IntPtr, Int32),
          int Function(int, int)>('ShowWindow');

      postMessage = u!.lookupFunction<
          Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
          int Function(int, int, int, int)>('PostMessageW');

      setFocus = u!.lookupFunction<
          IntPtr Function(IntPtr),
          int Function(int)>('SetFocus');

      getForeground = u!.lookupFunction<
          IntPtr Function(),
          int Function()>('GetForegroundWindow');

      getWindow = u!.lookupFunction<
          IntPtr Function(IntPtr, Uint32),
          int Function(int, int)>('GetWindow');

      attachInput = u!.lookupFunction<
          Int32 Function(Uint32, Uint32, Int32),
          int Function(int, int, int)>('AttachThreadInput');

      currentTid = k!.lookupFunction<
          Uint32 Function(),
          int Function()>('GetCurrentThreadId');

      registerClass = u!.lookupFunction<
          Uint16 Function(Pointer<_WndClassEx>),
          int Function(Pointer<_WndClassEx>)>('RegisterClassExW');

      createWindow = u!.lookupFunction<
          IntPtr Function(Uint32, Pointer<Utf16>, Pointer<Utf16>, Uint32, Int32,
              Int32, Int32, Int32, IntPtr, IntPtr, IntPtr, IntPtr),
          int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, int, int, int,
              int, int, int, int, int)>('CreateWindowExW');

      getModule = k!.lookupFunction<
          IntPtr Function(Pointer<Utf16>),
          int Function(Pointer<Utf16>)>('GetModuleHandleW');

      destroyWindow = u!.lookupFunction<
          Int32 Function(IntPtr),
          int Function(int)>('DestroyWindow');

      defProc = u!.lookup<NativeFunction<_WndProcNative>>('DefWindowProcW');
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
  int _host = 0;
  int _main = 0;
  int _view = 0;
  int _oldStyle = 0;
  int _pid = 0;
  int _childTid = 0;
  bool _attached = false;
  bool _full = false;
  bool _classRegistered = false;
  int _lx = -1, _ly = -1, _lw = -1, _lh = -1;

  static const int _gwlStyle = -16;
  static const int _gclpBackground = -10;
  static const int _wsPopup = 0x80000000;
  static const int _wsCaption = 0x00C00000;
  static const int _wsThick = 0x00040000;
  static const int _wsChild = 0x40000000;
  static const int _wsVisible = 0x10000000;
  static const int _wsClipChildren = 0x02000000;
  static const int _wsClipSiblings = 0x04000000;
  static const int _swpNoMove = 0x0002;
  static const int _swpNoSize = 0x0001;
  static const int _swpNoActivate = 0x0010;
  static const int _swpShow = 0x0040;
  static const int _swpFrame = 0x0020;
  static const int _hwndTop = 0;
  static const int _hwndBottom = 1;
  static const int _swRestore = 9;
  static const int _swShow = 5;
  static const int _wmClose = 0x0010;

  bool get available => _Win.setParent != null && _Win.createWindow != null;

  int _findMain() {
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    var m = _Win.findWindow!(cls, nullptr);
    calloc.free(cls);
    if (m == 0) {
      final t = 'Вместе ТВ'.toNativeUtf16();
      m = _Win.findWindow!(nullptr, t);
      calloc.free(t);
    }
    if (m == 0) m = _Win.getForeground?.call() ?? 0;
    return m;
  }

  int _createView(int main) {
    final vc = 'FLUTTERVIEW'.toNativeUtf16();
    final v = _Win.findWindowEx!(main, 0, vc, nullptr);
    calloc.free(vc);
    return v;
  }

  int _createHost(int main) {
    final hInstance = _Win.getModule!(nullptr);
    if (!_classRegistered) {
      final name = 'VMESTE_TV_EMBED_HOST'.toNativeUtf16();
      final wc = calloc<_WndClassEx>();
      wc.ref.cbSize = sizeOf<_WndClassEx>();
      wc.ref.style = 0;
      wc.ref.lpfnWndProc = _Win.defProc!;
      wc.ref.hInstance = hInstance;
      wc.ref.hbrBackground = 0; // null brush: без чёрной заливки фона
      wc.ref.lpszClassName = name;
      _Win.registerClass!(wc); // 0 если класс уже есть — не страшно
      calloc.free(wc);
      calloc.free(name);
      _classRegistered = true;
    }
    final name = 'VMESTE_TV_EMBED_HOST'.toNativeUtf16();
    final h = _Win.createWindow!(
      0,
      name,
      nullptr,
      _wsChild | _wsVisible | _wsClipChildren | _wsClipSiblings,
      0, 0, 10, 10,
      main,
      0,
      hInstance,
      0,
    );
    calloc.free(name);
    return h;
  }

  /// Запускает exe и встраивает его окно. null — успех, иначе текст ошибки
  /// (программа уже запущена обычным окном как откат).
  Future<String?> embed(String path, String title) async {
    _Win.init();
    if (!available) return 'Встраивание недоступно (user32 не открылся)';
    final file = File(path);
    if (!file.existsSync()) return 'Файл не найден: $path';

    _main = _findMain();
    if (_main == 0) return 'Окно лаунчера не найдено';
    _view = _createView(_main);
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
      final fresh = now
          .where((h) => !before.contains(h) && h != _main && h != _view)
          .toList();
      if (fresh.isNotEmpty) {
        _child = fresh.first;
        strategy = 'new-window';
        break;
      }
      final fg = _Win.getForeground?.call() ?? 0;
      if (fg != 0 && fg != _main && fg != _view && !before.contains(fg)) {
        _child = fg;
        strategy = 'foreground';
        break;
      }
    }
    debugInfo = 'pid=$_pid main=$_main view=$_view child=$_child strategy=$strategy';
    if (_child == 0) return 'Окно программы не найдено. $debugInfo';

    // Airspace-хост: sibling поверх FLUTTERVIEW, программу — в хост
    _host = _createHost(_main);
    if (_host == 0) return 'Не удалось создать хост-окно';
    if (_view != 0) {
      _Win.setPos!(_view, _hwndBottom, 0, 0, 0, 0,
          _swpNoMove | _swpNoSize | _swpNoActivate);
    }
    _Win.setPos!(_host, _hwndTop, 0, 0, 0, 0,
        _swpNoMove | _swpNoSize | _swpNoActivate);

    _Win.showWindow!(_child, _swRestore);
    _oldStyle = _Win.getLong!(_child, _gwlStyle);
    _Win.setParent!(_child, _host);
    _Win.setLong!(
      _child,
      _gwlStyle,
      (_oldStyle & ~_wsCaption & ~_wsThick & ~_wsPopup) | _wsChild,
    );
    _Win.setClassLong!(_child, _gclpBackground, 0);

    _childTid = _Win.threadPid!(_child, nullptr);
    final ourTid = _Win.currentTid?.call() ?? 0;
    if (_childTid != 0 && ourTid != 0) {
      _attached = (_Win.attachInput?.call(ourTid, _childTid, 1) ?? 0) != 0;
    }

    _Win.showWindow!(_child, _swShow);
    _lx = _ly = _lw = _lh = -1;
    _full = false;
    active.value = true;
    return null;
  }

  void setRect(int x, int y, int w, int h) {
    if (_child == 0 || _host == 0) return;
    if (x == _lx && y == _ly && w == _lw && h == _lh) return; // без churn
    _lx = x;
    _ly = y;
    _lw = w;
    _lh = h;
    _Win.moveWindow!(_host, x, y, w, h, 1);
    _Win.moveWindow!(_child, 0, 0, w, h, 1);
    _Win.setPos!(_host, _hwndTop, 0, 0, 0, 0,
        _swpNoMove | _swpNoSize | _swpNoActivate | _swpShow);
  }

  void setFull(bool v, int x, int y, int w, int h) {
    _full = v;
    setRect(v ? 0 : x, v ? 0 : y, w, v ? h : h - y);
  }

  bool get isFull => _full;

  /// Фокус встроенному окну (для WIN-клавы), без activation-churn.
  void focusChild() {
    if (_child == 0) return;
    if (!_attached && _childTid != 0) {
      final ourTid = _Win.currentTid?.call() ?? 0;
      if (ourTid != 0) {
        _attached = (_Win.attachInput?.call(ourTid, _childTid, 1) ?? 0) != 0;
      }
    }
    _Win.setFocus?.call(_child);
  }

  void _teardownInput() {
    if (_attached && _childTid != 0) {
      final ourTid = _Win.currentTid?.call() ?? 0;
      if (ourTid != 0) _Win.attachInput?.call(ourTid, _childTid, 0);
    }
    _attached = false;
  }

  void _destroyHost() {
    if (_host != 0) {
      _Win.destroyWindow!(_host);
      _host = 0;
    }
    if (_view != 0) {
      _Win.setPos!(_view, _hwndTop, 0, 0, 0, 0,
          _swpNoMove | _swpNoSize | _swpNoActivate);
    }
  }

  /// Открепить: окно становится обычным, программа продолжает жить.
  void detach() {
    if (_child == 0) return;
    _teardownInput();
    final c = _child;
    final old = _oldStyle;
    _child = 0;
    _Win.setParent!(c, 0);
    _Win.setLong!(c, _gwlStyle, old);
    _Win.setPos!(c, _hwndTop, 0, 0, 0, 0,
        _swpNoMove | _swpNoSize | _swpFrame | _swpShow);
    _Win.showWindow!(c, _swRestore);
    _destroyHost();
    active.value = false;
  }

  /// Закрыть программу вежливо (WM_CLOSE) и убрать хост.
  void closeApp() {
    if (_child == 0) return;
    _teardownInput();
    final c = _child;
    final old = _oldStyle;
    _child = 0;
    _Win.postMessage!(c, _wmClose, 0, 0);
    _destroyHost();
    active.value = false;
    Future.delayed(const Duration(milliseconds: 400), () {
      _Win.setParent?.call(c, 0);
      _Win.setLong?.call(c, _gwlStyle, old);
    });
  }
}

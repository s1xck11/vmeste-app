// tv/lib/widgets/tv_gamepad_gate.dart
//
// Идеальное управление геймпадом:
//  - курсор: разгон при удержании, RT турбо, LT точный режим;
//  - скролл: аналоговый системный (в любом окне), инверсия в настройках;
//  - LB/RB: прыжок по секциям на главном; в браузере — назад/вперёд;
//  - длинный Start: меню питания; короткий Start: домой;
//  - встроенное окно: крестовина/A шлют системные стрелки/Enter;
//  - Y: клавиатура сайта в браузере, иначе системная;
//  - тактильная отдача на выбор/назад/ошибку и при подключении.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart' show navigatorKey, showExitDialog;
import '../services/ambient_service.dart';
import '../services/embed_service.dart';
import '../services/gamepad_service.dart';
import '../services/hints_service.dart';
import '../services/input_service.dart';
import '../services/osk_service.dart';
import '../services/sound_service.dart';

class _BackIntent extends Intent {
  const _BackIntent();
}

class TvGamepadGate extends StatefulWidget {
  final Widget child;

  const TvGamepadGate({super.key, required this.child});

  @override
  State<TvGamepadGate> createState() => _TvGamepadGateState();
}

class _TvGamepadGateState extends State<TvGamepadGate> {
  StreamSubscription<TvPadButton>? _sub;
  StreamSubscription<TvStickDir>? _stickSub;
  StreamSubscription<bool>? _connSub;
  Timer? _analogTimer;

  double _wheelAcc = 0;
  double _holdMs = 0;
  double _startHoldMs = 0;
  bool _startFired = false;

  @override
  void initState() {
    super.initState();
    final g = GamepadService.instance;
    _sub = g.buttons.listen(_onButton);
    _stickSub = g.stick.listen(_onStickDir);
    _connSub = g.connection.listen(_onConnection);
    _analogTimer = Timer.periodic(const Duration(milliseconds: 16), (_) => _analogTick());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _stickSub?.cancel();
    _connSub?.cancel();
    _analogTimer?.cancel();
    super.dispose();
  }

  void _onConnection(bool on) {
    if (!mounted) return;
    if (on) {
      GamepadService.instance.confirm();
      SoundService.instance.open();
      HintsService.instance.context([
        'Геймпад подключён',
        'Крестовина — выбор, A — открыть',
        'R3 — курсор, Y — клавиатура',
        'Start — домой, держи Start — питание',
      ]);
    } else {
      HintsService.instance.context(['Геймпад отключён', 'Мышь и клавиатура работают']);
    }
  }

  void _analogTick() {
    final g = GamepadService.instance;
    final r = g.rightStick.value;
    final l = g.leftStick.value;
    final rt = g.rightTrigger.value;
    final lt = g.leftTrigger.value;

    if (r != Offset.zero || l != Offset.zero || rt > 0 || lt > 0) {
      AmbientService.instance.bump();
    }

    // Длинный Start → меню питания
    if ((g.heldButtons.value & GamepadService.startMask) != 0) {
      _startHoldMs += 16;
      if (_startHoldMs > 1100 && !_startFired) {
        _startFired = true;
        InputService.instance.setPointerMode(false);
        GamepadService.instance.confirm();
        final ctx = navigatorKey.currentContext;
        if (ctx != null) showExitDialog(ctx);
      }
    } else {
      _startHoldMs = 0;
      _startFired = false;
    }

    if (!InputService.instance.pointerMode.value) return;

    if (r != Offset.zero) {
      _holdMs += 16;
      final ramp = 1.0 + math.min(1.0, _holdMs / 650) * 0.85;
      final boost = 1.0 + rt * 2.2;
      final precision = lt > 0.2 ? 0.32 : 1.0;
      final base = 13.0 * g.cursorSpeed * ramp * boost * precision;
      InputService.instance.moveCursor(r.dx * base, -r.dy * base);
      HintsService.instance.bump();
    } else {
      _holdMs = 0;
    }

    if (l.dy != 0) {
      final dir = g.invertScroll ? 1.0 : -1.0;
      _wheelAcc += dir * l.dy * 9.0 * g.scrollSpeed;
      if (_wheelAcc.abs() >= 1) {
        InputService.instance.wheel(_wheelAcc.truncate());
        _wheelAcc = 0;
        HintsService.instance.bump();
      }
    } else {
      _wheelAcc = 0;
    }
  }

  void _togglePointer() {
    final on = !InputService.instance.pointerMode.value;
    InputService.instance.setPointerMode(on);
    SoundService.instance.open();
    GamepadService.instance.confirm();
    _holdMs = 0;
    _wheelAcc = 0;
    if (on) {
      HintsService.instance.context([
        'Правый стик — курсор (держи для разгона)',
        'RT — турбо, LT — точно',
        'Левый стик — скролл',
        'A — клик, X — правый клик',
        'R3 или B — выйти из курсора',
      ]);
    } else {
      HintsService.instance.context(HintsService.instance.homeLines);
    }
  }

  void _onButton(TvPadButton b) {
    final g = GamepadService.instance;

    if (AmbientService.instance.active.value) {
      AmbientService.instance.exit();
      g.tap();
      return;
    }
    AmbientService.instance.bump();
    HintsService.instance.bump();

    if (b == TvPadButton.r3) {
      _togglePointer();
      return;
    }

    final pointer = InputService.instance.pointerMode.value;
    final embed = EmbedService.instance.active.value;
    final browser = OskService.instance.hasWeb;

    if (pointer) {
      switch (b) {
        case TvPadButton.a:
          InputService.instance.click();
          SoundService.instance.click();
          g.tap();
          return;
        case TvPadButton.x:
          InputService.instance.click(right: true);
          SoundService.instance.click();
          g.tap();
          return;
        case TvPadButton.up:
          InputService.instance.tapKey(InputService.vkUp);
          return;
        case TvPadButton.down:
          InputService.instance.tapKey(InputService.vkDown);
          return;
        case TvPadButton.left:
          InputService.instance.tapKey(InputService.vkLeft);
          return;
        case TvPadButton.right:
          InputService.instance.tapKey(InputService.vkRight);
          return;
        case TvPadButton.b:
        case TvPadButton.back:
          _togglePointer();
          return;
        case TvPadButton.y:
          if (OskService.instance.visible) {
            OskService.instance.hide();
          } else if (browser) {
            OskService.instance.showForWeb();
          } else {
            OskService.instance.show(system: true);
          }
          return;
        case TvPadButton.start:
          InputService.instance.setPointerMode(false);
          navigatorKey.currentState?.popUntil((r) => r.isFirst);
          HintsService.instance.context(HintsService.instance.homeLines);
          return;
        default:
          return;
      }
    }

    // Встроенная программа: управляем ею системными клавишами
    if (embed) {
      switch (b) {
        case TvPadButton.b:
        case TvPadButton.back:
          g.deny();
          EmbedService.instance.backCallback?.call();
          return;
        case TvPadButton.a:
          InputService.instance.tapKey(InputService.vkReturn);
          g.tap();
          return;
        case TvPadButton.up:
          InputService.instance.tapKey(InputService.vkUp);
          return;
        case TvPadButton.down:
          InputService.instance.tapKey(InputService.vkDown);
          return;
        case TvPadButton.left:
          InputService.instance.tapKey(InputService.vkLeft);
          return;
        case TvPadButton.right:
          InputService.instance.tapKey(InputService.vkRight);
          return;
        case TvPadButton.y:
          if (OskService.instance.visible) {
            OskService.instance.hide();
          } else {
            OskService.instance.show(system: true);
          }
          return;
        case TvPadButton.start:
          navigatorKey.currentState?.popUntil((r) => r.isFirst);
          return;
        default:
          return;
      }
    }

    switch (b) {
      case TvPadButton.up:
        _move(TraversalDirection.up);
        break;
      case TvPadButton.down:
        _move(TraversalDirection.down);
        break;
      case TvPadButton.left:
        _move(TraversalDirection.left);
        break;
      case TvPadButton.right:
        _move(TraversalDirection.right);
        break;
      case TvPadButton.a:
        final ctx = primaryFocus?.context;
        if (ctx != null) {
          g.confirm();
          Actions.invoke(ctx, const ActivateIntent());
        } else {
          _ensureFocus();
        }
        break;
      case TvPadButton.b:
      case TvPadButton.back:
        _back();
        break;
      case TvPadButton.lb:
        if (!browser) _move(TraversalDirection.up);
        break;
      case TvPadButton.rb:
        if (!browser) _move(TraversalDirection.down);
        break;
      case TvPadButton.start:
        if (OskService.instance.visible) OskService.instance.hide();
        navigatorKey.currentState?.popUntil((r) => r.isFirst);
        HintsService.instance.context(HintsService.instance.homeLines);
        break;
      case TvPadButton.y:
        if (OskService.instance.visible) {
          OskService.instance.hide();
        } else if (browser) {
          OskService.instance.showForWeb();
        } else {
          OskService.instance.show(system: true);
        }
        break;
      case TvPadButton.r3:
      case TvPadButton.x:
      case TvPadButton.l3:
        break;
    }
  }

  void _onStickDir(TvStickDir d) {
    if (AmbientService.instance.active.value) return;
    if (InputService.instance.pointerMode.value) return;
    if (OskService.instance.hasWeb && !EmbedService.instance.active.value) return;

    if (EmbedService.instance.active.value) {
      switch (d) {
        case TvStickDir.up:
          InputService.instance.tapKey(InputService.vkUp);
          break;
        case TvStickDir.down:
          InputService.instance.tapKey(InputService.vkDown);
          break;
        case TvStickDir.left:
          InputService.instance.tapKey(InputService.vkLeft);
          break;
        case TvStickDir.right:
          InputService.instance.tapKey(InputService.vkRight);
          break;
      }
      return;
    }

    switch (d) {
      case TvStickDir.up:
        _move(TraversalDirection.up);
        break;
      case TvStickDir.down:
        _move(TraversalDirection.down);
        break;
      case TvStickDir.left:
        _move(TraversalDirection.left);
        break;
      case TvStickDir.right:
        _move(TraversalDirection.right);
        break;
    }
  }

  void _back() {
    SoundService.instance.back();
    GamepadService.instance.deny();
    if (OskService.instance.visible) {
      OskService.instance.hide();
      return;
    }
    navigatorKey.currentState?.maybePop();
    final nav = navigatorKey.currentState;
    if (nav != null && !nav.canPop()) {
      HintsService.instance.context(HintsService.instance.homeLines);
    }
  }

  void _ensureFocus() {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    FocusScope.of(ctx).requestFocus();
  }

  void _move(TraversalDirection dir) {
    final focus = primaryFocus;
    if (focus?.context != null) {
      Actions.invoke(focus!.context!, DirectionalFocusIntent(dir));
      return;
    }
    _ensureFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final f = primaryFocus;
      if (f?.context != null) {
        Actions.invoke(f!.context!, DirectionalFocusIntent(dir));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): _BackIntent(),
        SingleActivator(LogicalKeyboardKey.gameButtonB): _BackIntent(),
        SingleActivator(LogicalKeyboardKey.browserBack): _BackIntent(),
      },
      child: Actions(
        actions: {
          _BackIntent: CallbackAction<_BackIntent>(onInvoke: (_) {
            _back();
            return null;
          }),
        },
        child: widget.child,
      ),
    );
  }
}

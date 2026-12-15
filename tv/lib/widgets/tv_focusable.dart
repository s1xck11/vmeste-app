// tv/lib/widgets/tv_focusable.dart
//
// Базовый ТВ-контрол + хук onFocusGained (для стряхивания снега).

import 'package:flutter/material.dart';

import '../services/osk_service.dart';
import '../services/sound_service.dart';
import '../theme/tv_theme.dart';

class TvFocusable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onFocusGained;
  final bool autofocus;
  final double scale;
  final double radius;
  final FocusNode? focusNode;

  const TvFocusable({
    super.key,
    required this.child,
    this.onTap,
    this.onFocusGained,
    this.autofocus = false,
    this.scale = 1.04,
    this.radius = TvSpace.tileRadius,
    this.focusNode,
  });

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  final FocusNode _internal = FocusNode();
  bool _focused = false;
  bool _hovered = false;

  FocusNode get _node => widget.focusNode ?? _internal;

  @override
  void dispose() {
    _internal.dispose();
    super.dispose();
  }

  void _activate() {
    SoundService.instance.select();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final active = _focused || _hovered;
    return FocusableActionDetector(
      focusNode: _node,
      autofocus: widget.autofocus,
      onFocusChange: (v) {
        if (v) {
          SoundService.instance.move();
          widget.onFocusGained?.call();
        }
        setState(() => _focused = v);
      },
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _activate();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _node.requestFocus();
          _activate();
        },
        child: AnimatedScale(
          scale: active ? widget.scale : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: Stack(
            children: [
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: active ? 1 : 0,
                    duration: const Duration(milliseconds: 140),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(widget.radius),
                        border: Border.all(
                          color: TvColors.focus,
                          width: TvSpace.focusBorder,
                        ),
                        boxShadow: [
                          BoxShadow(color: TvColors.accent.withOpacity(0.16), blurRadius: 16, spreadRadius: 0),
                          BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 24, spreadRadius: 1),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TvIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;
  final bool autofocus;

  const TvIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: TvColors.card.withOpacity(0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color ?? TvColors.text, size: 26),
    );
    return TvFocusable(
      onTap: onTap,
      autofocus: autofocus,
      scale: 1.08,
      radius: 12,
      child: tooltip == null
          ? box
          : Tooltip(message: tooltip!, waitDuration: const Duration(milliseconds: 600), child: box),
    );
  }
}

class TvDialogButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool primary;
  final bool autofocus;

  const TvDialogButton({
    super.key,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.primary = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      autofocus: autofocus,
      scale: 1.05,
      radius: 12,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: primary ? TvColors.accent : danger ? TvColors.danger.withOpacity(0.16) : TvColors.cardHi,
          borderRadius: BorderRadius.circular(12),
          border: danger ? Border.all(color: TvColors.danger.withOpacity(0.5)) : null,
        ),
        child: Text(
          label,
          style: TvText.button.copyWith(
            color: primary ? Colors.black : danger ? TvColors.danger : TvColors.text,
          ),
        ),
      ),
    );
  }
}

class TvSectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const TvSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 4),
      child: Row(
        children: [
          Text(
            text,
            style: TvText.rowTitle.copyWith(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          if (trailing != null) ...[const Spacer(), trailing!],
        ],
      ),
    );
  }
}

class TvTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool autofocus;
  final VoidCallback? onSubmit;

  const TvTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.autofocus = false,
    this.onSubmit,
  });

  @override
  State<TvTextField> createState() => _TvTextFieldState();
}

class _TvTextFieldState extends State<TvTextField> {
  final FocusNode _node = FocusNode();

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  void _onFocus() {
    if (_node.hasFocus) {
      OskService.instance.show(controller: widget.controller, onSubmit: widget.onSubmit);
    }
  }

  @override
  void dispose() {
    if (OskService.instance.controller == widget.controller) OskService.instance.hide();
    _node.removeListener(_onFocus);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _node,
      autofocus: widget.autofocus,
      style: TvText.body,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => widget.onSubmit?.call(),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        labelStyle: TvText.bodyDim,
        hintStyle: TvText.bodyDim.copyWith(color: TvColors.textFaint),
        filled: true,
        fillColor: TvColors.cardHi,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TvColors.outline)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TvColors.outline)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TvColors.accent, width: 2)),
      ),
    );
  }
}

// lib/widgets/goal_contribution_modal.dart

import 'package:flutter/material.dart';
import '../models/goal.dart';
import '../models/bank.dart';
import '../models/transaction.dart';
import 'add_goal_modal.dart';

class GoalContributionModal extends StatefulWidget {
  final Goal goal;
  final double saved;
  final List<Bank> banks;
  final bool withdraw;
  final void Function(Transaction) onSave;

  const GoalContributionModal({
    super.key,
    required this.goal,
    required this.saved,
    required this.banks,
    this.withdraw = false,
    required this.onSave,
  });

  @override
  State<GoalContributionModal> createState() => _GoalContributionModalState();
}

class _GoalContributionModalState extends State<GoalContributionModal> {
  final _amountCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  String? _bankId;

  @override
  void initState() {
    super.initState();
    if (widget.banks.isNotEmpty) _bankId = widget.banks.first.id;

    if (widget.withdraw) {
      _amountCtrl.text = '';
    } else {
      final remaining = widget.goal.targetAmount - widget.saved;
      var suggested = widget.goal.plannedMonthly;
      if (suggested <= 0) suggested = remaining;
      if (suggested > remaining) suggested = remaining;
      if (suggested > 0) _amountCtrl.text = suggested.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  String _money(num v) {
    final s = v.abs().round().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '${v < 0 ? '−' : ''}$buf';
  }

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;

  double get _remaining {
    final r = widget.goal.targetAmount - widget.saved;
    return r < 0 ? 0 : r;
  }

  void _setAmount(double v) {
    setState(() => _amountCtrl.text = v <= 0 ? '' : v.toStringAsFixed(0));
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _save() {
    if (_amount <= 0) {
      _snack('Введи сумму больше нуля');
      return;
    }
    if (_bankId == null) {
      _snack('Выбери счёт');
      return;
    }
    if (widget.withdraw && _amount > widget.saved + 0.01) {
      _snack('В копилке только ${_money(widget.saved)} ₽');
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final t = Transaction(
      id: now.toString(),
      type: widget.withdraw ? 'goal_withdraw' : 'goal_deposit',
      amount: _amount,
      categoryId: widget.withdraw ? 'goal_withdraw' : 'goal_deposit',
      comment: _commentCtrl.text.trim(),
      nature: 'conscious',
      date: _date,
      bankId: _bankId,
      goalId: widget.goal.id.toString(),
      updatedAt: now,
    );
    widget.onSave(t);
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final accent = goalColorFor(widget.goal.colorHex);
    final after = widget.withdraw ? widget.saved - _amount : widget.saved + _amount;
    final completes = !widget.withdraw && after >= widget.goal.targetAmount - 0.01;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: cs.outline.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    width: 48, height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(goalIconFor(widget.goal.iconKey), color: accent, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.withdraw ? 'Забрать из копилки' : 'Пополнить копилку',
                            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
                        const SizedBox(height: 3),
                        Text(widget.goal.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.3)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outline.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('СЕЙЧАС', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('${_money(widget.saved)} ₽',
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.1)),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 34, color: cs.outline.withOpacity(0.4)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ПОСЛЕ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('${_money(after < 0 ? 0 : after)} ₽',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: completes ? cs.tertiary : accent,
                                height: 1.1,
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text('СУММА', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              TextField(
                controller: _amountCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2),
                decoration: InputDecoration(
                  suffixText: '₽',
                  suffixStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant),
                  filled: true,
                  fillColor: cs.surfaceVariant,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                ),
              ),
              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.withdraw
                    ? [
                        if (widget.goal.plannedMonthly > 0 && widget.goal.plannedMonthly <= widget.saved)
                          _chip(cs, '${_money(widget.goal.plannedMonthly)} ₽', () => _setAmount(widget.goal.plannedMonthly)),
                        _chip(cs, 'Забрать всё', () => _setAmount(widget.saved), accent: true),
                      ]
                    : [
                        if (widget.goal.plannedMonthly > 0)
                          _chip(cs, 'Взнос ${_money(widget.goal.plannedMonthly)}', () => _setAmount(widget.goal.plannedMonthly)),
                        if (_remaining > 0)
                          _chip(cs, 'До цели ${_money(_remaining)}', () => _setAmount(_remaining), accent: true),
                      ],
              ),

              if (completes) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: cs.tertiary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.tertiary.withOpacity(0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.celebration_outlined, size: 16, color: cs.tertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('Этот взнос закрывает цель полностью',
                            style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.35)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),

              Text(widget.withdraw ? 'КУДА ВЕРНУТЬ' : 'С КАКОГО СЧЁТА',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              if (widget.banks.isEmpty)
                Text('Сначала добавь банк в кошельке', style: TextStyle(fontSize: 13, color: cs.error))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.banks.map((b) {
                    final sel = _bankId == b.id;
                    return GestureDetector(
                      onTap: () => setState(() => _bankId = b.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: sel ? cs.primaryContainer : cs.surfaceVariant,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.4), width: sel ? 1.6 : 1),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(b.emoji, style: const TextStyle(fontSize: 15, height: 1.0)),
                            const SizedBox(width: 8),
                            Text(b.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                  color: sel ? cs.onPrimaryContainer : cs.onSurface,
                                  height: 1.2,
                                )),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 20),

              Text('ДАТА', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today, size: 18, color: accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('${_date.day}.${_date.month}.${_date.year}',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface)),
                      ),
                      Icon(Icons.edit_outlined, size: 16, color: cs.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Text('КОММЕНТАРИЙ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              TextField(
                controller: _commentCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 15, color: cs.onSurface, height: 1.3),
                decoration: InputDecoration(
                  hintText: widget.withdraw ? 'На что забрали' : 'Например: с премии',
                  filled: true,
                  fillColor: cs.surfaceVariant,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                ),
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: const Text('Отмена', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _save,
                      icon: Icon(widget.withdraw ? Icons.arrow_upward : Icons.add, size: 20),
                      label: Text(widget.withdraw ? 'Забрать' : 'Пополнить',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: MediaQuery.of(context).padding.bottom),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(ColorScheme cs, String label, VoidCallback onTap, {bool accent = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: accent ? cs.tertiary.withOpacity(0.14) : cs.surfaceVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent ? cs.tertiary.withOpacity(0.5) : cs.outline.withOpacity(0.4)),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent ? cs.tertiary : cs.onSurface,
              height: 1.2,
            )),
      ),
    );
  }
}
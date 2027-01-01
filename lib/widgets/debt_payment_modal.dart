// lib/widgets/debt_payment_modal.dart

import 'package:flutter/material.dart';
import '../models/debt.dart';
import '../models/bank.dart';
import '../models/transaction.dart';
import '../services/finance_planner.dart';

class DebtPaymentModal extends StatefulWidget {
  final Debt debt;
  final double principal;
  final List<Bank> banks;
  final double minPayment;
  final double extraMonthly;
  final void Function(Transaction) onSave;

  const DebtPaymentModal({
    super.key,
    required this.debt,
    required this.principal,
    required this.banks,
    required this.minPayment,
    required this.extraMonthly,
    required this.onSave,
  });

  @override
  State<DebtPaymentModal> createState() => _DebtPaymentModalState();
}

class _DebtPaymentModalState extends State<DebtPaymentModal> {
  final _amountCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  String? _bankId;

  @override
  void initState() {
    super.initState();
    final suggested = widget.minPayment + widget.extraMonthly;
    final amount = suggested > widget.principal ? widget.principal : suggested;
    _amountCtrl.text = _fmt(amount > 0 ? amount : widget.principal);

    if (widget.debt.bankId != null &&
        widget.banks.any((b) => b.id == widget.debt.bankId)) {
      _bankId = widget.debt.bankId;
    } else if (widget.banks.isNotEmpty) {
      _bankId = widget.banks.first.id;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  String _money(num v) {
    final neg = v < 0;
    final s = v.abs().round().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '${neg ? '−' : ''}$buf';
  }

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;

  void _setAmount(double v) {
    final clamped = v > widget.principal ? widget.principal : v;
    setState(() => _amountCtrl.text = _fmt(clamped < 0 ? 0 : clamped));
  }

  void _save() {
    if (_amount <= 0) {
      _snack('Введи сумму больше нуля');
      return;
    }
    if (_amount > widget.principal + 0.01) {
      _snack('Сумма больше остатка долга');
      return;
    }
    if (_bankId == null) {
      _snack('Выбери банк, с которого платишь');
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final t = Transaction(
      id: now.toString(),
      type: 'debt_payment',
      amount: _amount,
      categoryId: 'debt_payment',
      comment: _commentCtrl.text.trim(),
      nature: 'obligatory',
      date: _date,
      bankId: _bankId,
      debtId: widget.debt.id.toString(),
      updatedAt: now,
    );
    widget.onSave(t);
    Navigator.pop(context);
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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

    final extraPart = _amount - widget.minPayment;
    final closes = _amount >= widget.principal - 0.01;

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
              Text('Платёж по долгу',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.onSurface)),
              const SizedBox(height: 4),
              Text(widget.debt.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant, height: 1.3)),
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
                          Text('ОСТАТОК',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('${_money(widget.principal)} ₽',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.1)),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 36, color: cs.outline.withOpacity(0.4)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ПОСЛЕ ПЛАТЕЖА',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('${_money((widget.principal - _amount).clamp(0, double.infinity))} ₽',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: closes ? cs.tertiary : cs.primary,
                                height: 1.1,
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text('СУММА',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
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
                children: [
                  _chip(cs, 'Минимум ${_money(widget.minPayment)}', () => _setAmount(widget.minPayment)),
                  if (widget.extraMonthly > 0)
                    _chip(cs, '+ досрочка ${_money(widget.extraMonthly)}',
                        () => _setAmount(widget.minPayment + widget.extraMonthly)),
                  _chip(cs, 'Закрыть полностью', () => _setAmount(widget.principal), accent: true),
                ],
              ),

              if (_amount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: closes ? cs.tertiary.withOpacity(0.12) : cs.primary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: closes ? cs.tertiary.withOpacity(0.4) : cs.primary.withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(closes ? Icons.celebration_outlined : Icons.info_outline,
                          size: 16, color: closes ? cs.tertiary : cs.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          closes
                              ? 'Этот платёж полностью закрывает долг. Его минимальный платёж освободится для следующего.'
                              : extraPart > 0
                                  ? 'Минимум ${_money(widget.minPayment)} ₽ + досрочка ${_money(extraPart)} ₽'
                                  : 'Платёж меньше минимума на ${_money(widget.minPayment - _amount)} ₽ — проценты продолжат накапливаться.',
                          style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),

              Text('С КАКОГО СЧЁТА',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              if (widget.banks.isEmpty)
                Text('Сначала добавь банк в кошельке',
                    style: TextStyle(fontSize: 13, color: cs.error))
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

              Text('ДАТА',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  decoration: BoxDecoration(
                    color: cs.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today, size: 18, color: cs.primary),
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

              Text('КОММЕНТАРИЙ',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.7)),
              const SizedBox(height: 8),
              TextField(
                controller: _commentCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 15, color: cs.onSurface, height: 1.3),
                decoration: InputDecoration(
                  hintText: 'Например: досрочка с премии',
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
                      icon: const Icon(Icons.check, size: 20),
                      label: const Text('Внести платёж',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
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
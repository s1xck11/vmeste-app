// lib/widgets/add_debt_modal.dart

import 'package:flutter/material.dart';
import '../models/debt.dart';
import '../models/bank.dart';

class AddDebtModal extends StatefulWidget {
  final List<Bank> banks;
  final Debt? initialDebt;
  final void Function(Debt) onSave;

  const AddDebtModal({
    super.key,
    required this.banks,
    this.initialDebt,
    required this.onSave,
  });

  @override
  State<AddDebtModal> createState() => _AddDebtModalState();
}

class _AddDebtModalState extends State<AddDebtModal> {
  final _nameCtrl = TextEditingController();
  final _creditorCtrl = TextEditingController();
  final _principalCtrl = TextEditingController();
  final _rateCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  final _minAmountCtrl = TextEditingController();

  String _kind = 'credit_card';
  String? _bankId;
  int _paymentDay = 1;
  DateTime _startMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  List<MinPaymentChange> _history = [];

  static const _monthNames = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
  ];

  bool get _isEdit => widget.initialDebt != null;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDebt;
    if (d != null) {
      _nameCtrl.text = d.name;
      _creditorCtrl.text = d.creditorName ?? '';
      _principalCtrl.text = _fmt(d.startPrincipal);
      _rateCtrl.text = _fmt(d.annualRate);
      _notesCtrl.text = d.notes ?? '';
      _kind = d.kind;
      _bankId = d.bankId;
      _paymentDay = d.paymentDay;
      _startMonth = DateTime.tryParse('${d.startMonth}-01') ??
          DateTime(DateTime.now().year, DateTime.now().month, 1);
      _history = List<MinPaymentChange>.from(d.minHistory);
    } else if (widget.banks.isNotEmpty) {
      _bankId = widget.banks.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _creditorCtrl.dispose();
    _principalCtrl.dispose();
    _rateCtrl.dispose();
    _notesCtrl.dispose();
    _minAmountCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  String _monthKey(DateTime d) =>
      '${d.year}-${d.month < 10 ? '0${d.month}' : '${d.month}'}';

  String _monthLabel(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

  double _parse(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('Введи название долга');
      return;
    }
    final principal = _parse(_principalCtrl);
    if (principal <= 0) {
      _snack('Остаток должен быть больше нуля');
      return;
    }
    if (_kind == 'credit_card' && _bankId == null) {
      _snack('Выбери банк');
      return;
    }
    if (_kind == 'person' && _creditorCtrl.text.trim().isEmpty) {
      _snack('Укажи, кому должен');
      return;
    }

    var history = List<MinPaymentChange>.from(_history);
    final currentMin = _parse(_minAmountCtrl);
    final key = _monthKey(_startMonth);

    if (history.isEmpty) {
      if (currentMin <= 0) {
        _snack('Укажи минимальный платёж');
        return;
      }
      history.add(MinPaymentChange(fromMonth: key, amount: currentMin));
    } else if (currentMin > 0) {
      // обновляем самую раннюю запись, если пользователь правит базовый платёж
      history.sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
      if (history.first.amount != currentMin && !_isEdit) {
        history[0] = MinPaymentChange(fromMonth: history.first.fromMonth, amount: currentMin);
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final d = Debt(
      id: widget.initialDebt?.id ?? now,
      name: name,
      kind: _kind,
      bankId: _kind == 'credit_card' ? _bankId : null,
      creditorName: _kind == 'person' ? _creditorCtrl.text.trim() : null,
      startPrincipal: principal,
      startMonth: _monthKey(_startMonth),
      annualRate: _parse(_rateCtrl),
      paymentDay: _paymentDay,
      minHistory: history,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      archived: widget.initialDebt?.archived ?? false,
      createdAt: widget.initialDebt?.createdAt ?? now,
      updatedAt: now,
    );
    widget.onSave(d);
    Navigator.pop(context);
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickStartMonth() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        int year = _startMonth.year;
        return StatefulBuilder(
          builder: (ctx2, setSt) => AlertDialog(
            backgroundColor: cs.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text('Месяц отсчёта', style: TextStyle(color: cs.onSurface, fontSize: 18)),
            content: SizedBox(
              width: 300,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Предыдущий год',
                        onPressed: () => setSt(() => year--),
                        icon: Icon(Icons.chevron_left, color: cs.onSurface),
                      ),
                      Expanded(
                        child: Text('$year',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cs.onSurface)),
                      ),
                      IconButton(
                        tooltip: 'Следующий год',
                        onPressed: () => setSt(() => year++),
                        icon: Icon(Icons.chevron_right, color: cs.onSurface),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(12, (i) {
                      final sel = _startMonth.month == i + 1 && _startMonth.year == year;
                      return GestureDetector(
                        onTap: () => Navigator.pop(ctx, DateTime(year, i + 1, 1)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: sel ? cs.primary : cs.surfaceVariant,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(_monthNames[i].substring(0, 3),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: sel ? cs.onPrimary : cs.onSurface,
                              )),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            ],
          ),
        );
      },
    );
    if (picked != null) setState(() => _startMonth = picked);
  }

  Future<void> _addMinChange() async {
    final amountCtrl = TextEditingController();
    DateTime month = DateTime(DateTime.now().year, DateTime.now().month, 1);

    final result = await showDialog<MinPaymentChange>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return StatefulBuilder(
          builder: (ctx2, setSt) => Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx2).viewInsets.bottom),
            child: AlertDialog(
              backgroundColor: cs.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text('Новый минимальный платёж',
                  style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w700)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Действует с месяца',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Предыдущий месяц',
                        onPressed: () => setSt(() => month = DateTime(month.year, month.month - 1, 1)),
                        icon: Icon(Icons.chevron_left, color: cs.onSurface),
                      ),
                      Expanded(
                        child: Text(_monthLabel(month),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface)),
                      ),
                      IconButton(
                        tooltip: 'Следующий месяц',
                        onPressed: () => setSt(() => month = DateTime(month.year, month.month + 1, 1)),
                        icon: Icon(Icons.chevron_right, color: cs.onSurface),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Платёж',
                      suffixText: '₽/мес',
                      filled: true,
                      fillColor: cs.surfaceVariant,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Изменение затронет только месяцы начиная с выбранного. Прошлые расчёты останутся прежними.',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
                ElevatedButton(
                  onPressed: () {
                    final v = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0;
                    if (v <= 0) return;
                    Navigator.pop(ctx, MinPaymentChange(fromMonth: _monthKey(month), amount: v));
                  },
                  child: const Text('Добавить'),
                ),
              ],
            ),
          ),
        );
      },
    );
    amountCtrl.dispose();

    if (result != null) {
      setState(() {
        _history.removeWhere((e) => e.fromMonth == result.fromMonth);
        _history.add(result);
        _history.sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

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
              Text(_isEdit ? 'Редактировать долг' : 'Новый долг',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.onSurface)),
              const SizedBox(height: 20),

              _label(cs, 'Название'),
              const SizedBox(height: 8),
              _field(cs, _nameCtrl, hint: 'Тинькоф наша'),
              const SizedBox(height: 18),

              _label(cs, 'Тип долга'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _kindOption(cs, 'credit_card', 'Кредитка', Icons.credit_card)),
                  const SizedBox(width: 10),
                  Expanded(child: _kindOption(cs, 'person', 'Человеку', Icons.person_outline)),
                ],
              ),
              const SizedBox(height: 18),

              if (_kind == 'credit_card') ...[
                _label(cs, 'Банк'),
                const SizedBox(height: 8),
                if (widget.banks.isEmpty)
                  Text('Сначала добавь банк в кошельке',
                      style: TextStyle(fontSize: 13, color: cs.error))
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: cs.surfaceVariant,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: DropdownButtonFormField<String>(
                      value: _bankId,
                      isExpanded: true,
                      dropdownColor: cs.surface,
                      borderRadius: BorderRadius.circular(14),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      items: widget.banks
                          .map((b) => DropdownMenuItem(
                                value: b.id,
                                child: Text('${b.emoji} ${b.name}', overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _bankId = v),
                    ),
                  ),
              ] else ...[
                _label(cs, 'Кому должен'),
                const SizedBox(height: 8),
                _field(cs, _creditorCtrl, hint: 'Родители'),
              ],
              const SizedBox(height: 18),

              _label(cs, _isEdit ? 'Начальный остаток' : 'Остаток сейчас'),
              const SizedBox(height: 8),
              _field(cs, _principalCtrl, hint: '125047', suffix: '₽', numeric: true),
              const SizedBox(height: 8),
              Text(
                _isEdit
                    ? 'Текущий остаток считается от этой суммы по внесённым платежам. Для сверки с выпиской используй корректировку в детальном экране.'
                    : 'Дальше остаток будет уменьшаться сам при внесении платежей.',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 18),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label(cs, 'Ставка'),
                        const SizedBox(height: 8),
                        _field(cs, _rateCtrl, hint: '55', suffix: '% год', numeric: true),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label(cs, 'День платежа'),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: cs.surfaceVariant,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: DropdownButtonFormField<int>(
                            value: _paymentDay,
                            isExpanded: true,
                            dropdownColor: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                            items: List.generate(28, (i) => i + 1)
                                .map((d) => DropdownMenuItem(value: d, child: Text('$d')))
                                .toList(),
                            onChanged: (v) => setState(() => _paymentDay = v ?? 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              _label(cs, 'Месяц отсчёта'),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickStartMonth,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  decoration: BoxDecoration(
                    color: cs.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_month_outlined, size: 18, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_monthLabel(_startMonth),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface)),
                      ),
                      Icon(Icons.edit_outlined, size: 16, color: cs.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Минимальный платёж'),
              const SizedBox(height: 8),
              if (_history.isEmpty)
                _field(cs, _minAmountCtrl, hint: '8900', suffix: '₽/мес', numeric: true)
              else ...[
                ..._history.map((h) {
                  final d = DateTime.tryParse('${h.fromMonth}-01');
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: cs.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.outline.withOpacity(0.35)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.schedule, size: 16, color: cs.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('с ${d == null ? h.fromMonth : _monthLabel(d)}',
                              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                        ),
                        Text('${h.amount.toStringAsFixed(0)} ₽',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurface)),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            tooltip: 'Убрать изменение',
                            padding: EdgeInsets.zero,
                            icon: Icon(Icons.close, size: 18, color: cs.error),
                            onPressed: () => setState(
                                () => _history.removeWhere((e) => e.fromMonth == h.fromMonth)),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addMinChange,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Изменить платёж с месяца'),
                ),
              ),
              const SizedBox(height: 10),

              _label(cs, 'Заметки'),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                maxLines: 3,
                style: TextStyle(fontSize: 15, color: cs.onSurface, height: 1.35),
                decoration: InputDecoration(
                  hintText: 'Условия, договорённости...',
                  filled: true,
                  fillColor: cs.surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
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
                      label: const Text('Сохранить',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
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

  Widget _label(ColorScheme cs, String text) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: cs.onSurfaceVariant,
          letterSpacing: 0.7,
          height: 1.2,
        ),
      );

  Widget _field(
    ColorScheme cs,
    TextEditingController ctrl, {
    String? hint,
    String? suffix,
    bool numeric = false,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      textCapitalization: numeric ? TextCapitalization.none : TextCapitalization.sentences,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2),
      decoration: InputDecoration(
        hintText: hint,
        suffixText: suffix,
        suffixStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
        filled: true,
        fillColor: cs.surfaceVariant,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      ),
    );
  }

  Widget _kindOption(ColorScheme cs, String value, String title, IconData icon) {
    final sel = _kind == value;
    return GestureDetector(
      onTap: () => setState(() => _kind = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: sel ? cs.primaryContainer : cs.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? cs.primary : Colors.transparent, width: 1.6),
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: sel ? cs.onPrimaryContainer : cs.onSurfaceVariant),
            const SizedBox(height: 6),
            Text(title,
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
  }
}
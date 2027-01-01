// lib/widgets/add_income_source_modal.dart

import 'package:flutter/material.dart';
import '../models/income_source.dart';
import '../models/partner.dart';
import '../services/finance_planner.dart';

class AddIncomeSourceModal extends StatefulWidget {
  final List<Partner> partners;
  final IncomeSource? initialSource;
  final void Function(IncomeSource) onSave;

  const AddIncomeSourceModal({
    super.key,
    required this.partners,
    this.initialSource,
    required this.onSave,
  });

  @override
  State<AddIncomeSourceModal> createState() => _AddIncomeSourceModalState();
}

class _AddIncomeSourceModalState extends State<AddIncomeSourceModal> {
  final _labelCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '0');

  String _partnerId = '';
  String _kind = 'monthly_day';
  int _dayOfMonth = 20;
  int _weekday = 4;
  bool _shiftToWeekday = true;
  bool _isAnchor = false;

  static const _weekdayNames = [
    'Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'
  ];
  static const _weekdayShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  static const _monthNames = [
    'янв', 'фев', 'мар', 'апр', 'мая', 'июн',
    'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'
  ];

  bool get _isEdit => widget.initialSource != null;

  @override
  void initState() {
    super.initState();
    final s = widget.initialSource;
    if (s != null) {
      _labelCtrl.text = s.label;
      _amountCtrl.text = _fmt(s.expectedAmount);
      _partnerId = s.partnerId;
      _kind = s.kind;
      _dayOfMonth = s.dayOfMonth;
      _weekday = s.weekday;
      _shiftToWeekday = s.shiftToEarlierWeekday;
      _isAnchor = s.isHorizonAnchor;
    } else if (widget.partners.isNotEmpty) {
      _partnerId = widget.partners.first.id;
    }
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;

  String _money(num v) {
    final s = v.abs().round().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '${v < 0 ? '−' : ''}$buf';
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  IncomeSource get _draft {
    final now = DateTime.now().millisecondsSinceEpoch;
    return IncomeSource(
      id: widget.initialSource?.id ?? now,
      label: _labelCtrl.text.trim(),
      partnerId: _partnerId,
      kind: _kind,
      dayOfMonth: _dayOfMonth,
      weekday: _weekday,
      expectedAmount: _amount,
      shiftToEarlierWeekday: _shiftToWeekday,
      isHorizonAnchor: _isAnchor,
      enabled: widget.initialSource?.enabled ?? true,
      createdAt: widget.initialSource?.createdAt ?? now,
      updatedAt: now,
    );
  }

  void _save() {
    if (_labelCtrl.text.trim().isEmpty) {
      _snack('Введи название выплаты');
      return;
    }
    if (_partnerId.isEmpty) {
      _snack('Выбери, кто получает');
      return;
    }
    if (_amount <= 0) {
      _snack('Укажи ожидаемую сумму');
      return;
    }
    widget.onSave(_draft);
    Navigator.pop(context);
  }

  List<DateTime> get _previewDates {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day);
    final to = _kind == 'weekly'
        ? from.add(const Duration(days: 28))
        : DateTime(from.year, from.month + 4, 1);
    final dates = FinancePlanner.payDatesFor(_draft, from, to);
    return dates.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final preview = _previewDates;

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
              Text(_isEdit ? 'Редактировать выплату' : 'Новая выплата',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              const SizedBox(height: 6),
              Text(
                'Сумма здесь — ожидание для подсказки. В дневной лимит идут только фактически пришедшие деньги.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.4),
              ),
              const SizedBox(height: 20),

              _label(cs, 'Название'),
              const SizedBox(height: 8),
              _field(cs, _labelCtrl, hint: 'Основная / Аванс 1 / Недельная'),
              const SizedBox(height: 18),

              _label(cs, 'Кто получает'),
              const SizedBox(height: 8),
              if (widget.partners.isEmpty)
                Text('Сначала добавь партнёров в настройках',
                    style: TextStyle(fontSize: 13, color: cs.error))
              else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.partners.map((p) {
                  final sel = _partnerId == p.id;
                  return GestureDetector(
                    onTap: () => setState(() => _partnerId = p.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        color: sel ? cs.primaryContainer : cs.surfaceVariant,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.4), width: sel ? 1.6 : 1),
                      ),
                      child: Text(p.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                            color: sel ? cs.onPrimaryContainer : cs.onSurface,
                            height: 1.2,
                          )),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Как часто'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _kindOption(cs, 'monthly_day', 'День месяца', Icons.calendar_month_outlined, 'Зарплата, аванс')),
                  const SizedBox(width: 10),
                  Expanded(child: _kindOption(cs, 'weekly', 'День недели', Icons.view_week_outlined, 'Каждый четверг')),
                ],
              ),
              const SizedBox(height: 18),

              if (_kind == 'monthly_day') ...[
                _label(cs, 'Число месяца'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(31, (i) {
                    final d = i + 1;
                    final sel = _dayOfMonth == d;
                    return GestureDetector(
                      onTap: () => setState(() => _dayOfMonth = d),
                      child: Container(
                        width: 44, height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: sel ? cs.primary : cs.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.35)),
                        ),
                        child: Text('$d',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                              color: sel ? cs.onPrimary : cs.onSurface,
                              height: 1.0,
                            )),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 14),
                _toggleRow(
                  cs: cs,
                  title: 'Выходной → раньше, в будний',
                  subtitle: 'Если 12-е суббота, выплата придёт 11-го',
                  value: _shiftToWeekday,
                  onChanged: (v) => setState(() => _shiftToWeekday = v),
                ),
              ] else ...[
                _label(cs, 'День недели'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(7, (i) {
                    final wd = i + 1;
                    final sel = _weekday == wd;
                    return GestureDetector(
                      onTap: () => setState(() => _weekday = wd),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                        decoration: BoxDecoration(
                          color: sel ? cs.primary : cs.surfaceVariant,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.35)),
                        ),
                        child: Text(_weekdayShort[i],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                              color: sel ? cs.onPrimary : cs.onSurface,
                              height: 1.2,
                            )),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text('Выбрано: ${_weekdayNames[_weekday - 1]}',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3)),
              ],
              const SizedBox(height: 18),

              _label(cs, 'Ожидаемая сумма'),
              const SizedBox(height: 8),
              _field(cs, _amountCtrl, hint: '25000', suffix: '₽', numeric: true,
                  onChanged: (_) => setState(() {})),
              const SizedBox(height: 18),

              _toggleRow(
                cs: cs,
                title: 'Задаёт границы горизонта',
                subtitle: 'Дневной лимит считается от этой выплаты до следующей такой же',
                value: _isAnchor,
                onChanged: (v) => setState(() => _isAnchor = v),
              ),
              const SizedBox(height: 18),

              if (preview.isNotEmpty) ...[
                _label(cs, 'Ближайшие даты'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: preview.map((d) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: cs.primary.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cs.primary.withOpacity(0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.event_available, size: 14, color: cs.primary),
                          const SizedBox(width: 6),
                          Text('${d.day} ${_monthNames[d.month - 1]}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                          const SizedBox(width: 6),
                          Text(_weekdayShort[d.weekday - 1],
                              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.2)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
              ],

              if (_amount > 0 && _kind == 'weekly')
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.secondary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.secondary.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: cs.secondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Примерно ${_money(_amount * 4)} ₽ за 4 недели. В лимит пойдёт только то, что реально пришло.',
                          style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.35),
                        ),
                      ),
                    ],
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
                      label: const Text('Сохранить', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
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
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: ctrl,
      onChanged: onChanged,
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

  Widget _kindOption(ColorScheme cs, String value, String title, IconData icon, String subtitle) {
    final sel = _kind == value;
    return GestureDetector(
      onTap: () => setState(() => _kind = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: sel ? cs.primaryContainer : cs.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? cs.primary : Colors.transparent, width: 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: sel ? cs.onPrimaryContainer : cs.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w600,
                  color: sel ? cs.onPrimaryContainer : cs.onSurface,
                  height: 1.2,
                )),
            const SizedBox(height: 3),
            Text(subtitle,
                style: TextStyle(
                  fontSize: 10,
                  color: sel ? cs.onPrimaryContainer.withOpacity(0.8) : cs.onSurfaceVariant,
                  height: 1.3,
                )),
          ],
        ),
      ),
    );
  }

  Widget _toggleRow({
    required ColorScheme cs,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: value ? cs.primary.withOpacity(0.45) : cs.outline.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.25)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
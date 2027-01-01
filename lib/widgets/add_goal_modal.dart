// lib/widgets/add_goal_modal.dart

import 'package:flutter/material.dart';
import '../models/goal.dart';

class GoalIconOption {
  final String key;
  final IconData icon;
  final String label;
  const GoalIconOption(this.key, this.icon, this.label);
}

const List<GoalIconOption> kGoalIcons = [
  GoalIconOption('target', Icons.flag_outlined, 'Цель'),
  GoalIconOption('savings', Icons.savings_outlined, 'Копилка'),
  GoalIconOption('flight', Icons.flight_takeoff, 'Отпуск'),
  GoalIconOption('home', Icons.home_outlined, 'Дом'),
  GoalIconOption('car', Icons.directions_car_outlined, 'Машина'),
  GoalIconOption('laptop', Icons.laptop_mac_outlined, 'Техника'),
  GoalIconOption('phone', Icons.smartphone_outlined, 'Телефон'),
  GoalIconOption('watch', Icons.watch_outlined, 'Часы'),
  GoalIconOption('camera', Icons.photo_camera_outlined, 'Фото'),
  GoalIconOption('music', Icons.music_note_outlined, 'Музыка'),
  GoalIconOption('bike', Icons.pedal_bike_outlined, 'Велосипед'),
  GoalIconOption('sport', Icons.fitness_center_outlined, 'Спорт'),
  GoalIconOption('health', Icons.local_hospital_outlined, 'Здоровье'),
  GoalIconOption('school', Icons.school_outlined, 'Учёба'),
  GoalIconOption('child', Icons.child_friendly_outlined, 'Дети'),
  GoalIconOption('pet', Icons.pets_outlined, 'Питомец'),
  GoalIconOption('gift', Icons.card_giftcard_outlined, 'Подарок'),
  GoalIconOption('ring', Icons.diamond_outlined, 'Кольцо'),
  GoalIconOption('beach', Icons.beach_access_outlined, 'Море'),
  GoalIconOption('heart', Icons.favorite_border, 'Любовь'),
];

IconData goalIconFor(String key) {
  for (final o in kGoalIcons) {
    if (o.key == key) return o.icon;
  }
  return Icons.flag_outlined;
}

const List<String> kGoalColors = [
  '#5B8DEF', '#EC407A', '#26A69A', '#FFA726',
  '#7E57C2', '#66BB6A', '#EF5350', '#26C6DA',
  '#8D6E63', '#78909C', '#FF8FAB', '#9CCC65',
];

Color goalColorFor(String hex) {
  try {
    final h = hex.replaceAll('#', '');
    return Color(int.parse('FF$h', radix: 16));
  } catch (_) {
    return const Color(0xFF5B8DEF);
  }
}

class AddGoalModal extends StatefulWidget {
  final Goal? initialGoal;
  final double currentSaved;
  final void Function(Goal) onSave;

  const AddGoalModal({
    super.key,
    this.initialGoal,
    this.currentSaved = 0,
    required this.onSave,
  });

  @override
  State<AddGoalModal> createState() => _AddGoalModalState();
}

class _AddGoalModalState extends State<AddGoalModal> {
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _savedCtrl = TextEditingController(text: '0');
  final _monthlyCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();

  String _iconKey = 'savings';
  String _colorHex = '#5B8DEF';
  DateTime? _deadline;
  int _paymentDay = 1;

  static const _monthNames = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
  ];

  bool get _isEdit => widget.initialGoal != null;

  @override
  void initState() {
    super.initState();
    final g = widget.initialGoal;
    if (g != null) {
      _nameCtrl.text = g.name;
      _targetCtrl.text = _fmt(g.targetAmount);
      _savedCtrl.text = _fmt(g.startSaved);
      _monthlyCtrl.text = _fmt(g.plannedMonthly);
      _notesCtrl.text = g.notes ?? '';
      _iconKey = g.iconKey;
      _colorHex = g.colorHex;
      _paymentDay = g.paymentDay;
      if (g.deadline != null && g.deadline!.isNotEmpty) {
        _deadline = DateTime.tryParse(g.deadline!);
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _savedCtrl.dispose();
    _monthlyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  double _parse(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month < 10 ? '0${d.month}' : '${d.month}'}-${d.day < 10 ? '0${d.day}' : '${d.day}'}';

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  int get _monthsLeft {
    if (_deadline == null) return 0;
    final now = DateTime.now();
    final m = (_deadline!.year - now.year) * 12 + (_deadline!.month - now.month);
    return m < 0 ? 0 : m;
  }

  double get _suggestedMonthly {
    final target = _parse(_targetCtrl);
    final saved = _isEdit ? widget.currentSaved : _parse(_savedCtrl);
    final remaining = target - saved;
    if (remaining <= 0) return 0;
    if (_monthsLeft <= 0) return remaining;
    return remaining / _monthsLeft;
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('Введи название цели');
      return;
    }
    final target = _parse(_targetCtrl);
    if (target <= 0) {
      _snack('Сумма цели должна быть больше нуля');
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final g = Goal(
      id: widget.initialGoal?.id ?? now,
      name: name,
      iconKey: _iconKey,
      colorHex: _colorHex,
      targetAmount: target,
      startSaved: _parse(_savedCtrl),
      deadline: _deadline == null ? null : _dateKey(_deadline!),
      plannedMonthly: _parse(_monthlyCtrl),
      paymentDay: _paymentDay,
      archived: widget.initialGoal?.archived ?? false,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdAt: widget.initialGoal?.createdAt ?? now,
      updatedAt: now,
    );
    widget.onSave(g);
    Navigator.pop(context);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? DateTime(now.year, now.month + 6, 1),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 20),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final accent = goalColorFor(_colorHex);
    final suggested = _suggestedMonthly;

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
                    width: 52, height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withOpacity(0.5)),
                    ),
                    child: Icon(goalIconFor(_iconKey), color: accent, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(_isEdit ? 'Редактировать цель' : 'Новая цель',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              _label(cs, 'Название'),
              const SizedBox(height: 8),
              _field(cs, _nameCtrl, hint: 'Отпуск на море'),
              const SizedBox(height: 18),

              _label(cs, 'Сколько нужно'),
              const SizedBox(height: 8),
              _field(cs, _targetCtrl, hint: '120000', suffix: '₽', numeric: true,
                  onChanged: (_) => setState(() {})),
              const SizedBox(height: 18),

              if (!_isEdit) ...[
                _label(cs, 'Уже накоплено'),
                const SizedBox(height: 8),
                _field(cs, _savedCtrl, hint: '0', suffix: '₽', numeric: true,
                    onChanged: (_) => setState(() {})),
                const SizedBox(height: 6),
                Text('Стартовый остаток. Дальше копилка пополняется через транзакции.',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35)),
                const SizedBox(height: 18),
              ],

              _label(cs, 'К какой дате'),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDeadline,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  decoration: BoxDecoration(
                    color: cs.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_outlined, size: 18, color: accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _deadline == null
                              ? 'Без срока'
                              : '${_deadline!.day} ${_monthNames[_deadline!.month - 1]} ${_deadline!.year}',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface),
                        ),
                      ),
                      if (_deadline != null)
                        SizedBox(
                          width: 40, height: 40,
                          child: IconButton(
                            tooltip: 'Убрать срок',
                            padding: EdgeInsets.zero,
                            icon: Icon(Icons.close, size: 18, color: cs.onSurfaceVariant),
                            onPressed: () => setState(() => _deadline = null),
                          ),
                        )
                      else
                        Icon(Icons.edit_outlined, size: 16, color: cs.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Откладываю в месяц'),
              const SizedBox(height: 8),
              _field(cs, _monthlyCtrl, hint: '10000', suffix: '₽/мес', numeric: true),
              if (suggested > 0) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setState(() => _monthlyCtrl.text = suggested.toStringAsFixed(0)),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: accent.withOpacity(0.35)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 15, color: accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _monthsLeft > 0
                                ? 'Чтобы успеть за $_monthsLeft мес — ${suggested.toStringAsFixed(0)} ₽/мес'
                                : 'Срок уже прошёл — нужно ${suggested.toStringAsFixed(0)} ₽',
                            style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.3),
                          ),
                        ),
                        Text('Взять', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),

              _label(cs, 'День пополнения'),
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
                      .map((d) => DropdownMenuItem(value: d, child: Text('$d число')))
                      .toList(),
                  onChanged: (v) => setState(() => _paymentDay = v ?? 1),
                ),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Иконка'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kGoalIcons.map((o) {
                  final sel = o.key == _iconKey;
                  return GestureDetector(
                    onTap: () => setState(() => _iconKey = o.key),
                    child: Container(
                      width: 48, height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sel ? accent.withOpacity(0.18) : cs.surfaceVariant,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: sel ? accent : cs.outline.withOpacity(0.35),
                          width: sel ? 1.8 : 1,
                        ),
                      ),
                      child: Icon(o.icon, size: 22, color: sel ? accent : cs.onSurfaceVariant),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Цвет'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kGoalColors.map((hex) {
                  final sel = hex.toLowerCase() == _colorHex.toLowerCase();
                  final c = goalColorFor(hex);
                  return GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel ? cs.onSurface : Colors.white.withOpacity(0.2),
                          width: sel ? 3 : 1,
                        ),
                      ),
                      child: sel ? const Icon(Icons.check, size: 20, color: Colors.white) : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),

              _label(cs, 'Заметки'),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 15, color: cs.onSurface, height: 1.35),
                decoration: InputDecoration(
                  hintText: 'На что копим, детали...',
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
}
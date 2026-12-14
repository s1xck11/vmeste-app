import 'package:flutter/material.dart';

import '../models/partner.dart';
import '../models/shift_type.dart';

// Хелперы шелла Вместе OS — адаптация мобильных утилит под read-only sync.

/// 'YYYY-MM-DD' → 'ДД.ММ'. Битые/пустые строки возвращаются как есть.
String shortDate(String dateStr) {
  final d = DateTime.tryParse(dateStr);
  if (d == null) return dateStr;
  return '${d.day}.${d.month}';
}

/// Сегодняшняя дата в 'YYYY-MM-DD' (для сравнения со строками date/deadline).
String todayStr() {
  final n = DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

String fmtMoney(double amount) => '${amount.toStringAsFixed(0)} ₽';
String fmtQty(double qty) => qty.toStringAsFixed(1);

/// Имя партнёра по id (sync.partners — List<Partner>).
String partnerName(List<Partner> partners, String? id) {
  if (id == null || id.isEmpty) return '—';
  for (final p in partners) {
    if (p.id == id) return p.name;
  }
  return id;
}

/// Стабильный цвет партнёра (partner1 — синий, partner2 — роза).
Color partnerColor(String? id) {
  switch (id) {
    case 'partner1':
      return const Color(0xFF38BDF8);
    case 'partner2':
      return const Color(0xFFE8A0B5);
    default:
      return const Color(0xFF94A3B8);
  }
}

/// Hex '#RRGGBB' / '#AARRGGBB' → Color; при ошибке — fallback.
Color hexColor(String hex, Color fallback) {
  try {
    var h = hex.replaceFirst('#', '');
    if (h.length == 6) h = 'FF$h';
    return Color(int.parse(h, radix: 16));
  } catch (_) {
    return fallback;
  }
}

/// Тип смены по id (sync.shiftTypes — List<ShiftType>).
ShiftType? findShiftType(List<ShiftType> types, String? id) {
  if (id == null) return null;
  for (final t in types) {
    if (t.id == id) return t;
  }
  return null;
}

/// Вес приоритета задачи для сортировки (меньше — выше).
int prioWeight(String priority) {
  switch (priority) {
    case 'high':
      return 0;
    case 'med':
      return 1;
    case 'low':
      return 2;
    default:
      return 1;
  }
}

/// Цвет приоритета задачи.
Color prioColor(String priority) {
  switch (priority) {
    case 'high':
      return const Color(0xFFEF5350);
    case 'med':
      return const Color(0xFFFFB74D);
    case 'low':
      return const Color(0xFF64B5F6);
    default:
      return const Color(0xFF6F6F6F);
  }
}

List<String> tvMonths = [
  'Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн',
  'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек',
];
List<String> tvWeekdaysShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
List<String> tvWeekdays = [
  'Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье',
];
import 'package:flutter/material.dart';

// Заглушки для методов из мобильной версии
String shortDate(DateTime date) => '${date.day}.${date.month}';
String fmtMoney(double amount) => '${amount.toStringAsFixed(0)} ₽';
String fmtQty(double qty) => qty.toStringAsFixed(1);
String partnerName(Map<String, dynamic> partners, String? id) => id ?? '—';
Color partnerColor(String? id) => Colors.blue;
Color hexColor(String hex, Color fallback) => fallback;
String? findShiftType(List<dynamic> types, String? id) => id;
List<String> tvMonths = ['Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн', 'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек'];
List<String> tvWeekdaysShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

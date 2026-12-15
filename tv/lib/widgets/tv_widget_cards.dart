// tv/lib/widgets/tv_widget_cards.dart
//
// Виджеты «Сегодня» на главном экране: задачи, покупки, смены, бюджет.
// Только чтение (данные из read-only sync). Обёрнуты в _CardShell
// (фокус + snow-эффект + единая рамка 380x250).

import 'package:flutter/material.dart';

import '../main.dart' show sync;
import '../services/snow_service.dart';
import '../theme/tv_theme.dart';
import '../utils/tv_helpers.dart';
import 'tv_focusable.dart';

class _CardShell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String badge;
  final List<Widget> children;
  final VoidCallback onTap;
  final bool autofocus;
  final String snowId;

  const _CardShell({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.badge,
    required this.children,
    required this.onTap,
    required this.snowId,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      autofocus: autofocus,
      scale: 1.02,
      radius: TvSpace.cardRadius,
      onFocusGained: () => SnowService.instance.shake(snowId),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 380,
            height: 250,
            padding: const EdgeInsets.all(20),
            decoration: TvDecor.card(radius: TvSpace.cardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor, size: 26),
                    const SizedBox(width: 10),
                    Text(title, style: TvText.cardTitle),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: iconColor.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: iconColor.withOpacity(0.35)),
                      ),
                      child: Text(
                        badge,
                        style: TvText.caption.copyWith(color: iconColor, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
                ),
              ],
            ),
          ),
          SnowPile(id: snowId, radius: TvSpace.cardRadius),
        ],
      ),
    );
  }
}

class TasksCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool autofocus;
  const TasksCard({super.key, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final active = sync.tasks.where((t) => !t.done && !t.archived).toList();
    final preview = active.take(3).toList();
    return _CardShell(
      icon: Icons.task_alt_rounded,
      iconColor: TvColors.accent,
      title: 'Задачи',
      badge: '${active.length}',
      onTap: onTap,
      autofocus: autofocus,
      snowId: 'tasks',
      children: [
        if (preview.isEmpty)
          const Text('Все задачи выполнены', style: TvText.bodyDim)
        else
          ...preview.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: prioColor(t.priority),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(t.text,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TvText.body),
                    ),
                  ],
                ),
              )),
      ],
    );
  }
}

class PurchasesCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool autofocus;
  const PurchasesCard({super.key, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final common =
        sync.purchases.where((p) => p.listId == 'common' && !p.done).toList();
    final preview = common.take(3).toList();
    return _CardShell(
      icon: Icons.shopping_cart_rounded,
      iconColor: const Color(0xFF2DD4BF),
      title: 'Покупки',
      badge: '${common.length}',
      onTap: onTap,
      autofocus: autofocus,
      snowId: 'purchases',
      children: [
        if (preview.isEmpty)
          const Text('Список пуст', style: TvText.bodyDim)
        else
          ...preview.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('• ${p.text}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TvText.body),
              )),
      ],
    );
  }
}

class ShiftsCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool autofocus;
  const ShiftsCard({super.key, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final today = todayStr();
    final upcoming = sync.shifts.where((s) => s.date.compareTo(today) >= 0).toList()
      ..sort((a, b) {
        final d = a.date.compareTo(b.date);
        return d != 0 ? d : a.startTime.compareTo(b.startTime);
      });
    Widget body;
    if (upcoming.isEmpty) {
      body = const Text('Ближайших смен нет', style: TvText.bodyDim);
    } else {
      final s = upcoming.first;
      final type = findShiftType(sync.shiftTypes, s.type);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(shortDate(s.date), style: TvText.cardTitle),
          const SizedBox(height: 6),
          Text('${s.startTime}–${s.endTime} • ${type?.label ?? 'Смена'}', style: TvText.body),
          const SizedBox(height: 6),
          Text(partnerName(sync.partners, s.partner), style: TvText.caption),
          if (upcoming.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('и ещё ${upcoming.length - 1}', style: TvText.caption),
            ),
        ],
      );
    }
    return _CardShell(
      icon: Icons.event_available_rounded,
      iconColor: const Color(0xFFF59E0B),
      title: 'Смены',
      badge: '${upcoming.length}',
      onTap: onTap,
      autofocus: autofocus,
      snowId: 'shifts',
      children: [body],
    );
  }
}

class BudgetCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool autofocus;
  const BudgetCard({super.key, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final month = sync.transactions
        .where((t) => t.date.year == now.year && t.date.month == now.month)
        .toList();
    double sum(String type) =>
        month.where((t) => t.type == type).fold<double>(0, (s, t) => s + t.amount);
    final income = sum('income');
    final expense = sum('expense');
    return _CardShell(
      icon: Icons.account_balance_wallet_rounded,
      iconColor: const Color(0xFF4ADE80),
      title: 'Бюджет',
      badge: fmtMoney(income),
      onTap: onTap,
      autofocus: autofocus,
      snowId: 'budget',
      children: [
        const Text('Доход за месяц', style: TvText.caption),
        const SizedBox(height: 6),
        Text(fmtMoney(income),
            style: TvText.heroNumber.copyWith(fontSize: 34, color: TvColors.success)),
        const SizedBox(height: 12),
        Text('Расход за месяц: ${fmtMoney(expense)}', style: TvText.bodyDim),
      ],
    );
  }
}
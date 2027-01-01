// lib/services/finance_planner.dart
//
// Чистая финансовая математика. Без Flutter и без обращений к хранилищу:
// на вход — данные, на выход — результат. Всё покрыто unit-тестами.

import '../models/debt.dart';
import '../models/goal.dart';
import '../models/income_source.dart';

enum PayoffStrategy { avalanche, snowball }

/// Долг + его текущий фактический остаток.
class DebtSnapshot {
  final Debt debt;
  final double principal;
  const DebtSnapshot(this.debt, this.principal);
}

/// Один месяц погашения по конкретному долгу.
class MonthStep {
  final DateTime month;
  final double interest;
  final double payment;
  final double balanceAfter;
  final bool closed;

  const MonthStep({
    required this.month,
    required this.interest,
    required this.payment,
    required this.balanceAfter,
    required this.closed,
  });
}

class DebtTimeline {
  final String debtId;
  final String name;
  final int priority; // 1..n в выбранной стратегии
  final DateTime? closeMonth;
  final int months;
  final double interestTotal;
  final List<MonthStep> steps;
  final bool neverCloses;

  const DebtTimeline({
    required this.debtId,
    required this.name,
    required this.priority,
    required this.closeMonth,
    required this.months,
    required this.interestTotal,
    required this.steps,
    required this.neverCloses,
  });
}

class PayoffPlan {
  final PayoffStrategy strategy;
  final List<DebtTimeline> timelines;
  final DateTime? freedomMonth;
  final int months;
  final double interestTotal;
  final double paidTotal;
  final double monthlyBudget;
  final bool neverEnds;

  const PayoffPlan({
    required this.strategy,
    required this.timelines,
    required this.freedomMonth,
    required this.months,
    required this.interestTotal,
    required this.paidTotal,
    required this.monthlyBudget,
    required this.neverEnds,
  });

  DebtTimeline? timelineFor(String id) {
    for (final t in timelines) {
      if (t.debtId == id) return t;
    }
    return null;
  }
}

class PlanComparison {
  final PayoffPlan avalanche;
  final PayoffPlan snowball;
  const PlanComparison(this.avalanche, this.snowball);

  double get interestSaved => snowball.interestTotal - avalanche.interestTotal;
  int get monthsSaved => snowball.months - avalanche.months;
}

/// Базовый сценарий «без плана»: только минимум, без досрочки.
class BaselinePayoff {
  final String debtId;
  final int months;
  final double interestTotal;
  final bool neverCloses;
  const BaselinePayoff(this.debtId, this.months, this.interestTotal, this.neverCloses);
}

/// Горизонт между двумя выплатами якорного партнёра (жены).
class IncomeHorizon {
  final DateTime start;
  final DateTime end; //exclusive
  final int daysTotal;
  final int daysLeft;
  final String startLabel;
  final String endLabel;

  const IncomeHorizon({
    required this.start,
    required this.end,
    required this.daysTotal,
    required this.daysLeft,
    required this.startLabel,
    required this.endLabel,
  });
}

/// Обязательство внутри горизонта.
class Obligation {
  final String label;
  final double amount;
  final DateTime dueDate;
  final bool paid;
  final double actualPaid;

  const Obligation({
    required this.label,
    required this.amount,
    required this.dueDate,
    this.paid = false,
    this.actualPaid = 0,
  });

  double get effective => paid ? actualPaid : amount;
}

class DailyLimitResult {
  final IncomeHorizon? horizon;
  final double incomeActual;
  final double incomeExpected; // ожидаемые, но ещё не пришедшие
  final double obligationsTotal;
  final double spentFree;
  final double available;
  final double perDay;
  final double dailyMinimum;
  final bool negative;
  final double shortfall;

  const DailyLimitResult({
    required this.horizon,
    required this.incomeActual,
    required this.incomeExpected,
    required this.obligationsTotal,
    required this.spentFree,
    required this.available,
    required this.perDay,
    required this.dailyMinimum,
    required this.negative,
    required this.shortfall,
  });
}

class GoalForecast {
  final double saved;
  final double remaining;
  final int monthsLeft;
  final double requiredMonthly;
  final double plannedMonthly;
  final bool onTrack;
  final double gapMonthly;
  final DateTime? projectedDate;

  const GoalForecast({
    required this.saved,
    required this.remaining,
    required this.monthsLeft,
    required this.requiredMonthly,
    required this.plannedMonthly,
    required this.onTrack,
    required this.gapMonthly,
    required this.projectedDate,
  });
}

class FinancePlanner {
  static const int maxMonths = 600;

  // ==================== ДАТЫ ====================

  static DateTime monthStart(DateTime d) => DateTime(d.year, d.month, 1);

  static DateTime addMonths(DateTime month, int n) =>
      DateTime(month.year, month.month + n, 1);

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month < 10 ? '0${d.month}' : '${d.month}'}';

  static DateTime? parseMonthKey(String? key) {
    if (key == null || key.isEmpty) return null;
    final p = key.split('-');
    if (p.length < 2) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    if (y == null || m == null) return null;
    return DateTime(y, m, 1);
  }

  static int monthsBetween(DateTime from, DateTime to) =>
      (to.year - from.year) * 12 + (to.month - from.month);

  /// Выплата в выходной → раньше, в будний день.
  static DateTime adjustPayDate(int year, int month, int day, {bool shift = true}) {
    final last = DateTime(year, month + 1, 0).day;
    var d = DateTime(year, month, day.clamp(1, last));
    if (!shift) return d;
    while (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  /// Все даты источника в интервале [from, to).
  static List<DateTime> payDatesFor(IncomeSource src, DateTime from, DateTime to) {
    final out = <DateTime>[];
    if (!src.enabled) return out;
    if (src.kind == 'weekly') {
      var d = DateTime(from.year, from.month, from.day);
      while (d.isBefore(to)) {
        if (d.weekday == src.weekday && !d.isBefore(from)) out.add(d);
        d = d.add(const Duration(days: 1));
      }
    } else {
      var m = DateTime(from.year, from.month, 1);
      for (var i = 0; i < 4 && !m.isAfter(to); i++) {
        final d = adjustPayDate(m.year, m.month, src.dayOfMonth,
            shift: src.shiftToEarlierWeekday);
        if (!d.isBefore(from) && d.isBefore(to)) out.add(d);
        m = addMonths(m, 1);
      }
    }
    out.sort();
    return out;
  }

  /// Текущий горизонт: от последней прошедшей якорной выплаты до следующей.
  static IncomeHorizon? currentHorizon(
    List<IncomeSource> sources,
    DateTime today,
  ) {
    final anchors = sources.where((s) => s.isHorizonAnchor && s.enabled).toList();
    if (anchors.isEmpty) return null;

    final t = DateTime(today.year, today.month, today.day);
    final from = DateTime(t.year, t.month - 2, 1);
    final to = DateTime(t.year, t.month + 3, 1);

    final all = <DateTime, String>{};
    for (final a in anchors) {
      for (final d in payDatesFor(a, from, to)) {
        all[d] = a.label;
      }
    }
    if (all.isEmpty) return null;

    final dates = all.keys.toList()..sort();
    DateTime? start;
    DateTime? end;
    for (final d in dates) {
      if (!d.isAfter(t)) {
        start = d;
      } else {
        end = d;
        break;
      }
    }
    if (start == null || end == null) return null;

    final daysTotal = end.difference(start).inDays;
    final daysLeft = end.difference(t).inDays;
    return IncomeHorizon(
      start: start,
      end: end,
      daysTotal: daysTotal < 1 ? 1 : daysTotal,
      daysLeft: daysLeft < 1 ? 1 : daysLeft,
      startLabel: all[start] ?? '',
      endLabel: all[end] ?? '',
    );
  }

  // ==================== ДОЛГИ ====================

  /// Минимальный платёж, действующий в данном месяце.
  static double minPaymentFor(Debt d, DateTime month) {
    if (d.minHistory.isEmpty) return 0;
    final sorted = List<MinPaymentChange>.from(d.minHistory)
      ..sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
    final key = monthKey(month);
    double result = sorted.first.amount;
    for (final c in sorted) {
      if (c.fromMonth.compareTo(key) <= 0) result = c.amount;
    }
    return result;
  }

  static double monthlyInterest(double balance, double annualRate) =>
      balance * (annualRate / 100.0 / 12.0);

  /// Фактический остаток: от startPrincipal вперёд, с процентами и платежами.
  /// paymentsByMonth: 'YYYY-MM' -> сумма платежей за месяц.
  static double currentPrincipal(
    Debt d,
    Map<String, double> paymentsByMonth,
    DateTime today,
  ) {
    final start = parseMonthKey(d.startMonth);
    if (start == null) return d.startPrincipal;
    var bal = d.startPrincipal;
    final target = monthStart(today);
    final n = monthsBetween(start, target);
    if (n <= 0) {
      final paid = paymentsByMonth[monthKey(start)] ?? 0;
      return (bal - paid).clamp(0, double.infinity);
    }
    for (var i = 0; i <= n; i++) {
      final m = addMonths(start, i);
      if (i > 0) bal += monthlyInterest(bal, d.annualRate);
      bal -= paymentsByMonth[monthKey(m)] ?? 0;
      if (bal <= 0) return 0;
    }
    return bal;
  }

  /// «Без плана»: только минимум, никакой досрочки.
  static BaselinePayoff simulateBaseline(DebtSnapshot s, DateTime startMonth) {
    var bal = s.principal;
    if (bal <= 0) return BaselinePayoff(s.debt.id.toString(), 0, 0, false);
    var interest = 0.0;
    for (var i = 1; i <= maxMonths; i++) {
      final m = addMonths(startMonth, i - 1);
      final inc = monthlyInterest(bal, s.debt.annualRate);
      bal += inc;
      interest += inc;
      final pay = minPaymentFor(s.debt, m);
      if (pay <= inc && s.debt.annualRate > 0) {
        return BaselinePayoff(s.debt.id.toString(), maxMonths, interest, true);
      }
      bal -= pay;
      if (bal <= 0) {
        return BaselinePayoff(s.debt.id.toString(), i, interest, false);
      }
    }
    return BaselinePayoff(s.debt.id.toString(), maxMonths, interest, true);
  }

  static List<DebtSnapshot> _ordered(List<DebtSnapshot> list, PayoffStrategy st) {
    final out = List<DebtSnapshot>.from(list);
    out.sort((a, b) {
      if (st == PayoffStrategy.avalanche) {
        final r = b.debt.annualRate.compareTo(a.debt.annualRate);
        if (r != 0) return r;
        return a.principal.compareTo(b.principal);
      }
      final p = a.principal.compareTo(b.principal);
      if (p != 0) return p;
      return b.debt.annualRate.compareTo(a.debt.annualRate);
    });
    return out;
  }

  /// План погашения: минимумы по всем + вся досрочка в цель.
  /// Освободившийся минимум закрытого долга идёт в общий котёл («ком»).
  static PayoffPlan buildPlan({
    required List<DebtSnapshot> debts,
    required double extra,
    required PayoffStrategy strategy,
    required DateTime startMonth,
  }) {
    final active = debts.where((d) => d.principal > 0).toList();
    if (active.isEmpty) {
      return PayoffPlan(
        strategy: strategy,
        timelines: const [],
        freedomMonth: null,
        months: 0,
        interestTotal: 0,
        paidTotal: 0,
        monthlyBudget: extra,
        neverEnds: false,
      );
    }

    final ordered = _ordered(active, strategy);
    final priority = <String, int>{};
    for (var i = 0; i < ordered.length; i++) {
      priority[ordered[i].debt.id.toString()] = i + 1;
    }

    final bal = <String, double>{};
    final steps = <String, List<MonthStep>>{};
    final interestSum = <String, double>{};
    final closeAt = <String, DateTime>{};
    for (final s in active) {
      final id = s.debt.id.toString();
      bal[id] = s.principal;
      steps[id] = [];
      interestSum[id] = 0;
    }

    var freed = 0.0;
    var paidTotal = 0.0;
    var firstMonthBudget = 0.0;
    var months = 0;

    for (var i = 1; i <= maxMonths; i++) {
      final m = addMonths(startMonth, i - 1);
      final open = active.where((s) => !closeAt.containsKey(s.debt.id.toString())).toList();
      if (open.isEmpty) break;
      months = i;

      // проценты
      final monthInterest = <String, double>{};
      for (final s in open) {
        final id = s.debt.id.toString();
        final inc = monthlyInterest(bal[id]!, s.debt.annualRate);
        bal[id] = bal[id]! + inc;
        monthInterest[id] = inc;
        interestSum[id] = interestSum[id]! + inc;
      }

      // бюджет месяца: минимумы открытых + досрочка + освобождённые минимумы
      var budget = extra + freed;
      final mins = <String, double>{};
      for (final s in open) {
        final id = s.debt.id.toString();
        final mp = minPaymentFor(s.debt, m);
        mins[id] = mp;
        budget += mp;
      }
      if (i == 1) firstMonthBudget = budget;

      final paidThis = <String, double>{};

      // 1) минимумы
      for (final s in open) {
        final id = s.debt.id.toString();
        final want = mins[id]!;
        final pay = want < bal[id]! ? want : bal[id]!;
        bal[id] = bal[id]! - pay;
        paidThis[id] = pay;
        budget -= pay;
      }

      // 2) остаток бюджета — по приоритету стратегии
      for (final s in ordered) {
        if (budget <= 0.0001) break;
        final id = s.debt.id.toString();
        if (closeAt.containsKey(id)) continue;
        if (bal[id]! <= 0) continue;
        final pay = budget < bal[id]! ? budget : bal[id]!;
        bal[id] = bal[id]! - pay;
        paidThis[id] = (paidThis[id] ?? 0) + pay;
        budget -= pay;
      }

      // 3) фиксируем шаги и закрытия
      for (final s in open) {
        final id = s.debt.id.toString();
        final pay = paidThis[id] ?? 0;
        paidTotal += pay;
        final closed = bal[id]! <= 0.0001;
        steps[id]!.add(MonthStep(
          month: m,
          interest: monthInterest[id] ?? 0,
          payment: pay,
          balanceAfter: bal[id]! < 0 ? 0 : bal[id]!,
          closed: closed,
        ));
        if (closed && !closeAt.containsKey(id)) {
          closeAt[id] = m;
          freed += mins[id]!;
        }
      }

      if (closeAt.length == active.length) break;
    }

    final neverEnds = closeAt.length < active.length;
    DateTime? freedom;
    for (final d in closeAt.values) {
      if (freedom == null || d.isAfter(freedom)) freedom = d;
    }

    final timelines = active.map((s) {
      final id = s.debt.id.toString();
      final closed = closeAt[id];
      return DebtTimeline(
        debtId: id,
        name: s.debt.name,
        priority: priority[id] ?? 0,
        closeMonth: closed,
        months: closed == null ? maxMonths : monthsBetween(startMonth, closed) + 1,
        interestTotal: interestSum[id] ?? 0,
        steps: steps[id] ?? const [],
        neverCloses: closed == null,
      );
    }).toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));

    var interestTotal = 0.0;
    for (final v in interestSum.values) {
      interestTotal += v;
    }

    return PayoffPlan(
      strategy: strategy,
      timelines: timelines,
      freedomMonth: neverEnds ? null : freedom,
      months: months,
      interestTotal: interestTotal,
      paidTotal: paidTotal,
      monthlyBudget: firstMonthBudget,
      neverEnds: neverEnds,
    );
  }

  static PlanComparison compare({
    required List<DebtSnapshot> debts,
    required double extra,
    required DateTime startMonth,
  }) =>
      PlanComparison(
        buildPlan(debts: debts, extra: extra, strategy: PayoffStrategy.avalanche, startMonth: startMonth),
        buildPlan(debts: debts, extra: extra, strategy: PayoffStrategy.snowball, startMonth: startMonth),
      );

  // ==================== ДНЕВНОЙ ЛИМИТ ====================

  static DailyLimitResult dailyLimit({
    required IncomeHorizon? horizon,
    required double incomeActual,
    required double incomeExpected,
    required List<Obligation> obligations,
    required double spentFree,
    required double dailyMinimum,
  }) {
    if (horizon == null) {
      return DailyLimitResult(
        horizon: null,
        incomeActual: incomeActual,
        incomeExpected: incomeExpected,
        obligationsTotal: 0,
        spentFree: spentFree,
        available: 0,
        perDay: 0,
        dailyMinimum: dailyMinimum,
        negative: false,
        shortfall: 0,
      );
    }

    var obl = 0.0;
    for (final o in obligations) {
      if (!o.dueDate.isBefore(horizon.start) && o.dueDate.isBefore(horizon.end)) {
        obl += o.effective;
      }
    }

    final available = incomeActual - obl - spentFree;
    final negative = available < 0;
    final perDay = negative ? 0.0 : available / horizon.daysLeft;

    return DailyLimitResult(
      horizon: horizon,
      incomeActual: incomeActual,
      incomeExpected: incomeExpected,
      obligationsTotal: obl,
      spentFree: spentFree,
      available: available,
      perDay: perDay,
      dailyMinimum: dailyMinimum,
      negative: negative,
      shortfall: negative ? -available : 0,
    );
  }

  /// Свободные деньги сверх дневного минимума до конца горизонта.
  static double freeMoney(DailyLimitResult r) {
    if (r.horizon == null || r.negative) return 0;
    final floor = r.dailyMinimum * r.horizon!.daysLeft;
    final surplus = r.available - floor;
    return surplus > 0 ? surplus : 0;
  }

  // ==================== ЦЕЛИ ====================

  static GoalForecast forecastGoal({
    required Goal goal,
    required double saved,
    required DateTime today,
  }) {
    final remaining = (goal.targetAmount - saved) < 0 ? 0.0 : goal.targetAmount - saved;
    DateTime? dl;
    if (goal.deadline != null && goal.deadline!.isNotEmpty) {
      dl = DateTime.tryParse(goal.deadline!);
    }
    var monthsLeft = 0;
    if (dl != null) {
      monthsLeft = monthsBetween(monthStart(today), monthStart(dl));
      if (monthsLeft < 0) monthsLeft = 0;
    }
    final required = monthsLeft > 0 ? remaining / monthsLeft : remaining;
    final planned = goal.plannedMonthly;
    final onTrack = planned >= required - 0.01;
    final gap = required - planned;

    DateTime? projected;
    if (planned > 0 && remaining > 0) {
      final need = (remaining / planned).ceil();
      projected = addMonths(monthStart(today), need);
    } else if (remaining <= 0) {
      projected = monthStart(today);
    }

    return GoalForecast(
      saved: saved,
      remaining: remaining,
      monthsLeft: monthsLeft,
      requiredMonthly: required,
      plannedMonthly: planned,
      onTrack: onTrack,
      gapMonthly: gap > 0 ? gap : 0,
      projectedDate: projected,
    );
  }
}
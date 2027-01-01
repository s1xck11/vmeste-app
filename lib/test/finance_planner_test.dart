import 'package:flutter_test/flutter_test.dart';
import 'package:vmeste_app/models/debt.dart';
import 'package:vmeste_app/models/goal.dart';
import 'package:vmeste_app/models/income_source.dart';
import 'package:vmeste_app/services/finance_planner.dart';

DebtSnapshot _debt({
  required int id,
  required String name,
  required double principal,
  required double rate,
  required double minPay,
  String kind = 'credit_card',
}) {
  final d = Debt(
    id: id,
    name: name,
    kind: kind,
    startPrincipal: principal,
    startMonth: '2026-12',
    annualRate: rate,
    paymentDay: 1,
    minHistory: [MinPaymentChange(fromMonth: '2026-12', amount: minPay)],
    createdAt: 0,
  );
  return DebtSnapshot(d, principal);
}

void main() {
  final start = DateTime(2026, 12, 1);

  group('Базовый сценарий «без плана» — сверка с референсом', () {
    test('Тинькоф наша: 125047 / 55% / 8900 → 24 мес', () {
      final r = FinancePlanner.simulateBaseline(
        _debt(id: 1, name: 'Тинькоф наша', principal: 125047, rate: 55, minPay: 8900),
        start,
      );
      expect(r.months, 24);
      expect(r.neverCloses, false);
    });

    test('Тинькоф Катя: 55000 / 55% / 4900 → 17 мес', () {
      final r = FinancePlanner.simulateBaseline(
        _debt(id: 2, name: 'Тинькоф Катя', principal: 55000, rate: 55, minPay: 4900),
        start,
      );
      expect(r.months, 17);
    });

    test('Сбербанк: 11000 / 0% / 500 → 22 мес', () {
      final r = FinancePlanner.simulateBaseline(
        _debt(id: 3, name: 'Сбербанк', principal: 11000, rate: 0, minPay: 500),
        start,
      );
      expect(r.months, 22);
    });

    test('Родители: 98000 / 0% / 10000 → 10 мес', () {
      final r = FinancePlanner.simulateBaseline(
        _debt(id: 4, name: 'Родители', principal: 98000, rate: 0, minPay: 10000, kind: 'person'),
        start,
      );
      expect(r.months, 10);
    });

    test('проценты первого месяца совпадают с ручным расчётом', () {
      expect(FinancePlanner.monthlyInterest(125047, 55), closeTo(5731.32, 0.5));
      expect(FinancePlanner.monthlyInterest(55000, 55), closeTo(2520.83, 0.5));
      expect(FinancePlanner.monthlyInterest(98000, 0), 0);
    });
  });

  group('Стратегии', () {
    final debts = [
      _debt(id: 1, name: 'Тинькоф наша', principal: 125047, rate: 55, minPay: 8900),
      _debt(id: 2, name: 'Тинькоф Катя', principal: 55000, rate: 55, minPay: 4900),
      _debt(id: 3, name: 'Сбербанк', principal: 11000, rate: 0, minPay: 500),
      _debt(id: 4, name: 'Родители', principal: 98000, rate: 0, minPay: 10000, kind: 'person'),
    ];

    test('лавина ставит 55% первыми, ком — маленький остаток первым', () {
      final av = FinancePlanner.buildPlan(
          debts: debts, extra: 0, strategy: PayoffStrategy.avalanche, startMonth: start);
      final sn = FinancePlanner.buildPlan(
          debts: debts, extra: 0, strategy: PayoffStrategy.snowball, startMonth: start);

      expect(av.timelineFor('3')!.priority, greaterThan(2));
      expect(sn.timelineFor('3')!.priority, 1);
    });

    test('досрочка сокращает срок и переплату', () {
      final base = FinancePlanner.buildPlan(
          debts: debts, extra: 0, strategy: PayoffStrategy.avalanche, startMonth: start);
      final fast = FinancePlanner.buildPlan(
          debts: debts, extra: 10000, strategy: PayoffStrategy.avalanche, startMonth: start);

      expect(fast.months, lessThan(base.months));
      expect(fast.interestTotal, lessThan(base.interestTotal));
    });

    test('лавина не дороже кома по процентам', () {
      final c = FinancePlanner.compare(debts: debts, extra: 5000, startMonth: start);
      expect(c.avalanche.interestTotal, lessThanOrEqualTo(c.snowball.interestTotal + 1));
    });

    test('снежный ком закрывает Сбербанк в первый месяц при досрочке', () {
      final sn = FinancePlanner.buildPlan(
          debts: debts, extra: 15000, strategy: PayoffStrategy.snowball, startMonth: start);
      expect(sn.timelineFor('3')!.months, 1);
    });

    test('все долги закрываются, дата свободы есть', () {
      final p = FinancePlanner.buildPlan(
          debts: debts, extra: 5000, strategy: PayoffStrategy.avalanche, startMonth: start);
      expect(p.neverEnds, false);
      expect(p.freedomMonth, isNotNull);
      for (final t in p.timelines) {
        expect(t.closeMonth, isNotNull);
      }
    });

    test('платёж меньше процентов → долг не закрывается, флаг поднят', () {
      final bad = [_debt(id: 9, name: 'Вечный', principal: 100000, rate: 60, minPay: 1000)];
      final p = FinancePlanner.buildPlan(
          debts: bad, extra: 0, strategy: PayoffStrategy.avalanche, startMonth: start);
      expect(p.neverEnds, true);
      expect(p.freedomMonth, isNull);
    });
  });

  group('Минимальный платёж с историей', () {
    test('уменьшение действует только на будущие месяцы', () {
      final d = Debt(
        id: 1,
        name: 'Карта',
        startPrincipal: 100000,
        startMonth: '2026-12',
        annualRate: 55,
        minHistory: [
          MinPaymentChange(fromMonth: '2026-12', amount: 8900),
          MinPaymentChange(fromMonth: '2027-03', amount: 6000),
        ],
        createdAt: 0,
      );
      expect(FinancePlanner.minPaymentFor(d, DateTime(2026, 12)), 8900);
      expect(FinancePlanner.minPaymentFor(d, DateTime(2027, 2)), 8900);
      expect(FinancePlanner.minPaymentFor(d, DateTime(2027, 3)), 6000);
      expect(FinancePlanner.minPaymentFor(d, DateTime(2028, 1)), 6000);
    });
  });

  group('Даты выплат', () {
    test('суббота → пятница', () {
      // 12 дек 2026 — суббота
      final d = FinancePlanner.adjustPayDate(2026, 12, 12);
      expect(d.weekday, DateTime.friday);
      expect(d.day, 11);
    });

    test('воскресенье → пятница', () {
      // 13 дек 2026 — воскресенье
      final d = FinancePlanner.adjustPayDate(2026, 12, 13);
      expect(d.weekday, DateTime.friday);
      expect(d.day, 11);
    });

    test('будний не сдвигается', () {
      final d = FinancePlanner.adjustPayDate(2026, 12, 10); // четверг
      expect(d.day, 10);
    });

    test('день за пределами месяца прижимается к последнему', () {
      final d = FinancePlanner.adjustPayDate(2027, 2, 31, shift: false);
      expect(d.day, 28);
    });
  });

  group('Горизонт по выплатам жены', () {
    final wife = [
      IncomeSource(
        id: 1, label: 'Аванс 1', partnerId: 'wife',
        kind: 'monthly_day', dayOfMonth: 5, isHorizonAnchor: true, createdAt: 0),
      IncomeSource(
        id: 2, label: 'Основная', partnerId: 'wife',
        kind: 'monthly_day', dayOfMonth: 20, isHorizonAnchor: true, createdAt: 0),
      IncomeSource(
        id: 3, label: 'Аванс 2', partnerId: 'wife',
        kind: 'monthly_day', dayOfMonth: 28, isHorizonAnchor: true, createdAt: 0),
    ];

    test('горизонт между соседними выплатами', () {
      final h = FinancePlanner.currentHorizon(wife, DateTime(2026, 12, 10));
      expect(h, isNotNull);
      expect(h!.start.day, 5);
      expect(h.end.day, 20);
      expect(h.daysLeft, 10);
    });

    test('без якорей горизонта нет', () {
      final h = FinancePlanner.currentHorizon([], DateTime(2026, 12, 10));
      expect(h, isNull);
    });
  });

  group('Дневной лимит', () {
    final h = IncomeHorizon(
      start: DateTime(2026, 12, 5),
      end: DateTime(2026, 12, 20),
      daysTotal: 15,
      daysLeft: 10,
      startLabel: 'Аванс 1',
      endLabel: 'Основная',
    );

    test('делит остаток на оставшиеся дни, а не на весь месяц', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 30000,
        incomeExpected: 8000,
        obligations: [
          Obligation(label: 'Аренда', amount: 12000, dueDate: DateTime(2026, 12, 10)),
        ],
        spentFree: 3000,
        dailyMinimum: 500,
      );
      // 30000 − 12000 − 3000 = 15000, делим на 10 дней
      expect(r.available, 15000);
      expect(r.perDay, 1500);
      expect(r.negative, false);
    });

    test('обязательство вне горизонта не резервируется', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 10000,
        incomeExpected: 0,
        obligations: [
          Obligation(label: 'Вне', amount: 9000, dueDate: DateTime(2026, 12, 25)),
        ],
        spentFree: 0,
        dailyMinimum: 500,
      );
      expect(r.obligationsTotal, 0);
      expect(r.perDay, 1000);
    });

    test('оплаченное обязательство учитывается по факту', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 20000,
        incomeExpected: 0,
        obligations: [
          Obligation(label: 'Платёж', amount: 5000, dueDate: DateTime(2026, 12, 8),
              paid: true, actualPaid: 4800),
        ],
        spentFree: 0,
        dailyMinimum: 500,
      );
      expect(r.obligationsTotal, 4800);
    });

    test('перерасход → лимит 0 и красный флаг с суммой нехватки', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 5000,
        incomeExpected: 0,
        obligations: [
          Obligation(label: 'Аренда', amount: 12000, dueDate: DateTime(2026, 12, 10)),
        ],
        spentFree: 1000,
        dailyMinimum: 500,
      );
      expect(r.negative, true);
      expect(r.perDay, 0);
      expect(r.shortfall, 8000);
    });

    test('свободные деньги — сверх дневного минимума', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 30000,
        incomeExpected: 0,
        obligations: const [],
        spentFree: 0,
        dailyMinimum: 500,
      );
      // available 30000, floor 500*10=5000 → surplus 25000
      expect(FinancePlanner.freeMoney(r), 25000);
    });

    test('при отрицательном лимите свободных денег нет', () {
      final r = FinancePlanner.dailyLimit(
        horizon: h,
        incomeActual: 0,
        incomeExpected: 0,
        obligations: const [],
        spentFree: 1000,
        dailyMinimum: 500,
      );
      expect(FinancePlanner.freeMoney(r), 0);
    });
  });

  group('Цели', () {
    test('нужный взнос считается от дедлайна', () {
      final g = Goal(
        id: 1, name: 'Отпуск', targetAmount: 120000,
        deadline: '2027-06-01', plannedMonthly: 10000, createdAt: 0);
      final f = FinancePlanner.forecastGoal(
          goal: g, saved: 60000, today: DateTime(2026, 12, 11));
      expect(f.remaining, 60000);
      expect(f.monthsLeft, 6);
      expect(f.requiredMonthly, 10000);
      expect(f.onTrack, true);
    });

    test('отставание видно', () {
      final g = Goal(
        id: 1, name: 'Отпуск', targetAmount: 120000,
        deadline: '2027-06-01', plannedMonthly: 5000, createdAt: 0);
      final f = FinancePlanner.forecastGoal(
          goal: g, saved: 60000, today: DateTime(2026, 12, 11));
      expect(f.onTrack, false);
      expect(f.gapMonthly, 5000);
    });
  });
}
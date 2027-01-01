// lib/screens/debts_screen.dart

import 'package:flutter/material.dart';
import '../models/debt.dart';
import '../models/bank.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/finance_planner.dart';
import '../widgets/add_debt_modal.dart';
import 'debt_detail_screen.dart';

class DebtsScreen extends StatefulWidget {
  final StorageService storage;
  final SyncService sync;

  const DebtsScreen({super.key, required this.storage, required this.sync});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  List<Debt> _debts = [];
  List<DebtSnapshot> _snapshots = [];
  Map<String, BaselinePayoff> _baselines = {};
  PayoffPlan? _plan;
  PlanComparison? _comparison;

  String _strategy = 'avalanche';
  double _extra = 0;
  double _extraDraft = 0;
  bool _showExplanation = false;

  static const _monthNames = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
  ];

  @override
  void initState() {
    super.initState();
    _strategy = widget.storage.debtStrategy;
    _extra = widget.storage.debtExtraMonthly;
    _extraDraft = _extra;
    _load();
    widget.sync.addListener(_load);
  }

  @override
  void dispose() {
    widget.sync.removeListener(_load);
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    _debts = widget.storage.debts.where((d) => !d.archived).toList();
    _recompute();
    setState(() {});
  }

  void _recompute() {
    final now = DateTime.now();
    final startMonth = FinancePlanner.monthStart(now);

    _snapshots = _debts.map((d) {
      final principal = FinancePlanner.currentPrincipal(
        d,
        widget.storage.debtPaymentsByMonth(d.id.toString()),
        now,
      );
      return DebtSnapshot(d, principal);
    }).where((s) => s.principal > 0.01).toList();

    _baselines = {
      for (final s in _snapshots)
        s.debt.id.toString(): FinancePlanner.simulateBaseline(s, startMonth)
    };

    _plan = FinancePlanner.buildPlan(
      debts: _snapshots,
      extra: _extra,
      strategy: _strategy == 'snowball' ? PayoffStrategy.snowball : PayoffStrategy.avalanche,
      startMonth: startMonth,
    );

    _comparison = FinancePlanner.compare(
      debts: _snapshots,
      extra: _extra,
      startMonth: startMonth,
    );
  }

  // ==================== ФОРМАТИРОВАНИЕ ====================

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

  String _monthYear(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

  String _plural(int n, String one, String few, String many) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return one;
    if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return few;
    return many;
  }

  String _months(int n) => '$n ${_plural(n, 'мес.', 'мес.', 'мес.')}';

  double get _totalPrincipal {
    double s = 0;
    for (final x in _snapshots) {
      s += x.principal;
    }
    return s;
  }

  double get _totalMinPayment {
    final m = FinancePlanner.monthStart(DateTime.now());
    double s = 0;
    for (final x in _snapshots) {
      s += FinancePlanner.minPaymentFor(x.debt, m);
    }
    return s;
  }

  double get _firstMonthInterest {
    double s = 0;
    for (final x in _snapshots) {
      s += FinancePlanner.monthlyInterest(x.principal, x.debt.annualRate);
    }
    return s;
  }

  // ==================== ДЕЙСТВИЯ ====================

  void _setStrategy(String v) {
    setState(() {
      _strategy = v;
      _recompute();
    });
    widget.storage.debtStrategy = v;
    widget.storage.touchPlannerSettings();
    widget.sync.schedulePush();
  }

  void _commitExtra(double v) {
    setState(() {
      _extra = v;
      _extraDraft = v;
      _recompute();
    });
    widget.storage.debtExtraMonthly = v;
    widget.storage.touchPlannerSettings();
    widget.sync.schedulePush();
  }

  void _openAddDebt() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDebtModal(
        banks: widget.storage.banks,
        onSave: (d) {
          final list = widget.storage.debts.toList()..add(d);
          widget.storage.debts = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openDetail(Debt d) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DebtDetailScreen(
        storage: widget.storage,
        sync: widget.sync,
        debtId: d.id.toString(),
        strategy: _strategy,
        extra: _extra,
      ),
    )).then((_) => _load());
  }

  Future<void> _refresh() async {
    await widget.sync.forcePullNow();
    _load();
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final plan = _plan;

    return Scaffold(
      backgroundColor: cs.background,
      appBar: AppBar(title: const Text('Долги')),
      body: RefreshIndicator(
        color: cs.primary,
        backgroundColor: cs.surface,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            if (_snapshots.isEmpty)
              _buildEmpty(cs)
            else ...[
              _buildFreedomCard(cs, plan),
              const SizedBox(height: 16),
              _buildDebtsCard(cs, plan),
              const SizedBox(height: 16),
              _buildStrategyCard(cs),
              const SizedBox(height: 16),
              _buildExtraCard(cs),
              const SizedBox(height: 16),
              _buildComparisonCard(cs),
              const SizedBox(height: 16),
              _buildExplanation(cs, plan),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        children: [
          Icon(Icons.credit_card_off_outlined, size: 56, color: cs.onSurfaceVariant.withOpacity(0.6)),
          const SizedBox(height: 16),
          Text('Долгов нет',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface)),
          const SizedBox(height: 8),
          Text(
            'Добавь кредитку или долг человеку — посчитаем дату свободы и сравним стратегии погашения.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openAddDebt,
              icon: const Icon(Icons.add, size: 20),
              label: const Text('Добавить долг', style: TextStyle(fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFreedomCard(ColorScheme cs, PayoffPlan? plan) {
    final freedom = plan?.freedomMonth;
    final never = plan?.neverEnds ?? false;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: never
              ? [cs.error, cs.error.withOpacity(0.75)]
              : [cs.primary, cs.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (never ? cs.error : cs.primary).withOpacity(0.3),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(never ? Icons.warning_amber_rounded : Icons.lock_open_outlined,
                  color: cs.onPrimary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  never ? 'Долг не закрывается' : 'Свобода от долгов',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: cs.onPrimary.withOpacity(0.92),
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            never
                ? 'Платежа не хватает'
                : (freedom == null ? '—' : _monthYear(freedom)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: cs.onPrimary,
              letterSpacing: -1,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            never
                ? 'Минимальный платёж меньше начисляемых процентов. Увеличь платёж или досрочку.'
                : 'Осталось ${_months(plan?.months ?? 0)} · переплата ${_money(plan?.interestTotal ?? 0)} ₽',
            style: TextStyle(
              fontSize: 13,
              color: cs.onPrimary.withOpacity(0.9),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cs.onPrimary.withOpacity(0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.local_fire_department_outlined, size: 16, color: cs.onPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Сейчас ${_money(_firstMonthInterest)} ₽/мес сгорает в проценты',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onPrimary,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDebtsCard(ColorScheme cs, PayoffPlan? plan) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 14, offset: const Offset(0, 5)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text('Мои долги',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              ),
              const SizedBox(width: 10),
              Text('${_money(_totalPrincipal)} ₽',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant, height: 1.2)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Платежи ${_money(_totalMinPayment + _extra)} ₽/мес',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3),
          ),
          const SizedBox(height: 12),
          ..._snapshots.map((s) => _buildDebtRow(cs, s, plan)),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
            child: SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: _openAddDebt,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Добавить долг', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: cs.primary.withOpacity(0.08),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDebtRow(ColorScheme cs, DebtSnapshot s, PayoffPlan? plan) {
    final id = s.debt.id.toString();
    final tl = plan?.timelineFor(id);
    final base = _baselines[id];
    final minPay = FinancePlanner.minPaymentFor(s.debt, FinancePlanner.monthStart(DateTime.now()));
    final priority = tl?.priority ?? 0;
    final closeMonth = tl?.closeMonth;
    final never = tl?.neverCloses ?? false;

    final rateStr = s.debt.annualRate == s.debt.annualRate.roundToDouble()
        ? s.debt.annualRate.toStringAsFixed(0)
        : s.debt.annualRate.toStringAsFixed(1);

    return Column(
      children: [
        InkWell(
          onTap: () => _openDetail(s.debt),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('$priority',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cs.primary, height: 1.0)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.debt.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                      const SizedBox(height: 4),
                      Text(
                        '${_money(s.principal)} ₽ · $rateStr% · ${_money(minPay)} ₽/мес',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.3),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: never ? cs.error.withOpacity(0.14) : cs.tertiary.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(never ? Icons.close : Icons.check,
                                    size: 13, color: never ? cs.error : cs.tertiary),
                                const SizedBox(width: 5),
                                Text(
                                  never ? 'не закроется' : (closeMonth == null ? '—' : _monthYear(closeMonth)),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: never ? cs.error : cs.tertiary,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (base != null && !base.neverCloses)
                            Text('без плана: ${_months(base.months)}',
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.2)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, color: cs.onSurfaceVariant, size: 22),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: cs.outline.withOpacity(0.25)),
      ],
    );
  }

  Widget _buildStrategyCard(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Стратегия погашения',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _strategyOption(cs, 'avalanche', 'Лавина', 'Сначала дорогая ставка')),
              const SizedBox(width: 10),
              Expanded(child: _strategyOption(cs, 'snowball', 'Снежный ком', 'Сначала мелкий долг')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _strategyOption(ColorScheme cs, String value, String title, String subtitle) {
    final sel = _strategy == value;
    return GestureDetector(
      onTap: () => _setStrategy(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: sel ? cs.primaryContainer : cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.5), width: sel ? 1.6 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(sel ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    size: 18, color: sel ? cs.primary : cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: sel ? cs.onPrimaryContainer : cs.onSurface,
                        height: 1.2,
                      )),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: sel ? cs.onPrimaryContainer.withOpacity(0.8) : cs.onSurfaceVariant,
                  height: 1.3,
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraCard(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Добавляю сверху',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              ),
              Text('${_money(_extraDraft)} ₽',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.primary, height: 1.2)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Сверх минимальных платежей ${_money(_totalMinPayment)} ₽/мес',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3),
          ),
          Slider(
            value: _extraDraft.clamp(0, 50000),
            min: 0,
            max: 50000,
            divisions: 100,
            label: '${_money(_extraDraft)} ₽',
            onChanged: (v) => setState(() => _extraDraft = v),
            onChangeEnd: _commitExtra,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [0, 3000, 5000, 10000, 20000].map((v) {
              final sel = _extra == v.toDouble();
              return GestureDetector(
                onTap: () => _commitExtra(v.toDouble()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: sel ? cs.primary : cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.5)),
                  ),
                  child: Text(v == 0 ? 'Без досрочки' : '+${_money(v)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: sel ? cs.onPrimary : cs.onSurface,
                        height: 1.2,
                      )),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(ColorScheme cs) {
    final c = _comparison;
    if (c == null) return const SizedBox.shrink();

    final av = c.avalanche;
    final sn = c.snowball;
    final saved = c.interestSaved;
    final monthsSaved = c.monthsSaved;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Сравнение на ваших данных',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _compareCol(cs, 'Лавина', av, _strategy == 'avalanche')),
              const SizedBox(width: 12),
              Expanded(child: _compareCol(cs, 'Снежный ком', sn, _strategy == 'snowball')),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.tertiary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.tertiary.withOpacity(0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.insights_outlined, size: 18, color: cs.tertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    saved.abs() < 1 && monthsSaved == 0
                        ? 'При текущей досрочке обе стратегии дают одинаковый результат.'
                        : 'Лавина экономит ${_money(saved.abs())} ₽'
                            '${monthsSaved > 0 ? ' и $monthsSaved ${_plural(monthsSaved, 'месяц', 'месяца', 'месяцев')}' : ''}'
                            '. Снежный ком быстрее закрывает мелкие счета — это легче психологически.',
                    style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _compareCol(ColorScheme cs, String title, PayoffPlan p, bool active) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? cs.primary : cs.outline.withOpacity(0.4), width: active ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 8),
          Text(p.neverEnds ? 'не закроется' : (p.freedomMonth == null ? '—' : _monthYear(p.freedomMonth!)),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: cs.primary, height: 1.2)),
          const SizedBox(height: 8),
          Text('переплата', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, height: 1.2)),
          Text('${_money(p.interestTotal)} ₽',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 6),
          Text('${_months(p.months)}',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.2)),
        ],
      ),
    );
  }

  Widget _buildExplanation(ColorScheme cs, PayoffPlan? plan) {
    if (plan == null || plan.timelines.isEmpty) return const SizedBox.shrink();

    final ordered = List<DebtTimeline>.from(plan.timelines)
      ..sort((a, b) => a.priority.compareTo(b.priority));
    final target = ordered.first;
    final firstSteps = <DebtTimeline, MonthStep>{};
    for (final t in plan.timelines) {
      if (t.steps.isNotEmpty) firstSteps[t] = t.steps.first;
    }

    final closures = plan.timelines.where((t) => t.closeMonth != null).toList()
      ..sort((a, b) => a.closeMonth!.compareTo(b.closeMonth!));

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _showExplanation = !_showExplanation),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Icon(Icons.school_outlined, size: 20, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Как это работает',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                  ),
                  Icon(_showExplanation ? Icons.expand_less : Icons.expand_more,
                      color: cs.onSurfaceVariant, size: 22),
                ],
              ),
            ),
          ),
          if (_showExplanation)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _strategy == 'avalanche'
                        ? 'Лавина: платим минимум по всем долгам, а всю досрочку отправляем в долг с самой высокой ставкой. Так меньше всего денег сгорает в проценты.'
                        : 'Снежный ком: платим минимум по всем долгам, а всю досрочку отправляем в самый маленький долг. Он закрывается быстро, и его платёж освобождается для следующего.',
                    style: TextStyle(fontSize: 13, color: cs.onSurface, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  Text('ПЕРВЫЙ МЕСЯЦ',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                  const SizedBox(height: 8),
                  ...plan.timelines.map((t) {
                    final st = firstSteps[t];
                    if (st == null) return const SizedBox.shrink();
                    final isTarget = t.debtId == target.debtId;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isTarget ? cs.primary.withOpacity(0.10) : cs.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isTarget ? cs.primary.withOpacity(0.45) : cs.outline.withOpacity(0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${t.priority}. ${t.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                              ),
                              if (isTarget)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: cs.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text('цель',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onPrimary, height: 1.2)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'проценты +${_money(st.interest)} ₽ · платёж ${_money(st.payment)} ₽ · остаток ${_money(st.balanceAfter)} ₽',
                            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (closures.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('КАК ОСВОБОЖДАЮТСЯ ПЛАТЕЖИ',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.6)),
                    const SizedBox(height: 8),
                    ...closures.map((t) {
                      final debt = _snapshots.firstWhere(
                        (s) => s.debt.id.toString() == t.debtId,
                        orElse: () => _snapshots.first,
                      );
                      final minPay = FinancePlanner.minPaymentFor(
                          debt.debt, FinancePlanner.monthStart(DateTime.now()));
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle, size: 16, color: cs.tertiary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_monthYear(t.closeMonth!)} — «${t.name}» закрыт, его ${_money(minPay)} ₽/мес уходят на следующий долг',
                                style: TextStyle(fontSize: 12, color: cs.onSurface, height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
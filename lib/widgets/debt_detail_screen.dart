// lib/screens/debt_detail_screen.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/debt.dart';
import '../models/transaction.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/finance_planner.dart';
import '../widgets/add_debt_modal.dart';
import '../widgets/debt_payment_modal.dart';

class DebtDetailScreen extends StatefulWidget {
  final StorageService storage;
  final SyncService sync;
  final String debtId;
  final String strategy;
  final double extra;

  const DebtDetailScreen({
    super.key,
    required this.storage,
    required this.sync,
    required this.debtId,
    required this.strategy,
    required this.extra,
  });

  @override
  State<DebtDetailScreen> createState() => _DebtDetailScreenState();
}

class _DebtDetailScreenState extends State<DebtDetailScreen> {
  Debt? _debt;
  double _principal = 0;
  DebtTimeline? _timeline;
  BaselinePayoff? _baseline;
  List<Transaction> _payments = [];
  bool _showAllSteps = false;

  static const _monthNames = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
  ];
  static const _monthShort = [
    'янв', 'фев', 'мар', 'апр', 'май', 'июн',
    'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'
  ];

  @override
  void initState() {
    super.initState();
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
    final all = widget.storage.debts;
    final found = all.where((d) => d.id.toString() == widget.debtId).toList();
    _debt = found.isEmpty ? null : found.first;

    _payments = widget.storage.transactions
        .where((t) => t.type == 'debt_payment' && t.debtId == widget.debtId)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    _recompute();
    setState(() {});
  }

  void _recompute() {
    final d = _debt;
    if (d == null) return;
    final now = DateTime.now();
    final startMonth = FinancePlanner.monthStart(now);

    _principal = FinancePlanner.currentPrincipal(
      d,
      widget.storage.debtPaymentsByMonth(d.id.toString()),
      now,
    );

    if (_principal <= 0.01) {
      _timeline = null;
      _baseline = null;
      return;
    }

    final snap = DebtSnapshot(d, _principal);
    _baseline = FinancePlanner.simulateBaseline(snap, startMonth);

    final plan = FinancePlanner.buildPlan(
      debts: [snap],
      extra: widget.extra,
      strategy: widget.strategy == 'snowball' ? PayoffStrategy.snowball : PayoffStrategy.avalanche,
      startMonth: startMonth,
    );
    _timeline = plan.timelines.isEmpty ? null : plan.timelines.first;
  }

  // ==================== ФОРМАТ ====================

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
  String _monthShortYear(DateTime d) => '${_monthShort[d.month - 1]} ${d.year % 100}';

  double get _minPayment {
    final d = _debt;
    if (d == null) return 0;
    return FinancePlanner.minPaymentFor(d, FinancePlanner.monthStart(DateTime.now()));
  }

  double get _paidTotal {
    final d = _debt;
    if (d == null) return 0;
    final paid = d.startPrincipal - _principal;
    return paid < 0 ? 0 : paid;
  }

  double get _progress {
    final d = _debt;
    if (d == null || d.startPrincipal <= 0) return 0;
    return (_paidTotal / d.startPrincipal).clamp(0.0, 1.0);
  }

  // ==================== ДЕЙСТВИЯ ====================

  void _openPayment() {
    final d = _debt;
    if (d == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtPaymentModal(
        debt: d,
        principal: _principal,
        banks: widget.storage.banks,
        minPayment: _minPayment,
        extraMonthly: widget.extra,
        onSave: (t) {
          final list = widget.storage.transactions.toList()..add(t);
          widget.storage.transactions = list;
          _load();
          widget.sync.schedulePush();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Платёж ${_money(t.amount)} ₽ внесён')),
          );
        },
      ),
    );
  }

  void _openEdit() {
    final d = _debt;
    if (d == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDebtModal(
        banks: widget.storage.banks,
        initialDebt: d,
        onSave: (updated) {
          final list = widget.storage.debts.toList();
          final i = list.indexWhere((e) => e.id == updated.id);
          if (i >= 0) list[i] = updated;
          widget.storage.debts = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  Future<void> _openCorrection() async {
    final d = _debt;
    if (d == null) return;
    final ctrl = TextEditingController(text: _principal.toStringAsFixed(0));

    final actual = await showDialog<double>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: AlertDialog(
            backgroundColor: cs.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text('Сверка с выпиской',
                style: TextStyle(color: cs.onSurface, fontSize: 18, fontWeight: FontWeight.w700)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Мы считаем остаток ${_money(_principal)} ₽. Введи остаток из выписки банка — разница запишется корректировкой.',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.4)),
                const SizedBox(height: 16),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cs.onSurface),
                  decoration: InputDecoration(
                    labelText: 'Остаток по выписке',
                    suffixText: '₽',
                    filled: true,
                    fillColor: cs.surfaceVariant,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                Text('Деньги на счетах не меняются — корректировка влияет только на долг.',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
              ElevatedButton(
                onPressed: () {
                  final v = double.tryParse(ctrl.text.replaceAll(',', '.'));
                  if (v == null || v < 0) return;
                  Navigator.pop(ctx, v);
                },
                child: const Text('Сверить'),
              ),
            ],
          ),
        );
      },
    );
    ctrl.dispose();

    if (actual == null) return;
    final diff = _principal - actual;
    if (diff.abs() < 0.01) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Остаток уже совпадает')));
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final t = Transaction(
      id: now.toString(),
      type: 'debt_payment',
      amount: diff,
      categoryId: 'debt_payment',
      comment: 'Корректировка остатка по выписке',
      nature: 'obligatory',
      date: DateTime.now(),
      bankId: null,
      debtId: d.id.toString(),
      updatedAt: now,
    );
    final list = widget.storage.transactions.toList()..add(t);
    widget.storage.transactions = list;
    _load();
    widget.sync.schedulePush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Корректировка ${_money(diff)} ₽ записана')),
    );
  }

  Future<void> _deleteDebt() async {
    final d = _debt;
    if (d == null) return;
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cs.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Удалить долг?', style: TextStyle(color: cs.onSurface)),
        content: Text('«${d.name}» исчезнет у обоих. Внесённые платежи останутся в истории операций.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Удалить', style: TextStyle(color: cs.error)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    widget.storage.addTombstone('debts', d.id.toString(), now, widget.storage.myPartnerId ?? 'unknown');
    final list = widget.storage.debts.toList()..removeWhere((e) => e.id == d.id);
    widget.storage.debts = list;
    widget.sync.schedulePush();
    if (!mounted) return;
    Navigator.pop(context);
  }

  void _deletePayment(Transaction t) {
    final now = DateTime.now().millisecondsSinceEpoch;
    widget.storage.addTombstone('transactions', t.id, now, widget.storage.myPartnerId ?? 'unknown');
    final list = widget.storage.transactions.toList()..removeWhere((e) => e.id == t.id);
    widget.storage.transactions = list;
    _load();
    widget.sync.schedulePush();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Платёж ${_money(t.amount)} ₽ удалён')),
    );
  }

  Future<void> _refresh() async {
    await widget.sync.forcePullNow();
    _load();
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = _debt;

    if (d == null) {
      return Scaffold(
        backgroundColor: cs.background,
        appBar: AppBar(title: const Text('Долг')),
        body: Center(
          child: Text('Долг не найден', style: TextStyle(color: cs.onSurfaceVariant)),
        ),
      );
    }

    final closed = _principal <= 0.01;

    return Scaffold(
      backgroundColor: cs.background,
      appBar: AppBar(
        title: Text(d.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Сверить с выпиской',
            onPressed: _openCorrection,
            icon: Icon(Icons.fact_check_outlined, color: cs.primary),
          ),
          IconButton(
            tooltip: 'Редактировать',
            onPressed: _openEdit,
            icon: Icon(Icons.edit_outlined, color: cs.primary),
          ),
          IconButton(
            tooltip: 'Удалить долг',
            onPressed: _deleteDebt,
            icon: Icon(Icons.delete_outline, color: cs.error),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: cs.primary,
        backgroundColor: cs.surface,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            _buildHero(cs, d, closed),
            const SizedBox(height: 16),
            if (!closed) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openPayment,
                  icon: const Icon(Icons.payments_outlined, size: 20),
                  label: const Text('Внести платёж',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 17),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildFacts(cs, d),
              const SizedBox(height: 16),
              if (_timeline != null && _timeline!.steps.isNotEmpty) ...[
                _buildChart(cs),
                const SizedBox(height: 16),
                _buildTimeline(cs),
                const SizedBox(height: 16),
              ],
            ],
            _buildMinHistory(cs, d),
            const SizedBox(height: 16),
            _buildPayments(cs),
            if (d.notes != null && d.notes!.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildNotes(cs, d),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHero(ColorScheme cs, Debt d, bool closed) {
    final rateStr = d.annualRate == d.annualRate.roundToDouble()
        ? d.annualRate.toStringAsFixed(0)
        : d.annualRate.toStringAsFixed(1);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: closed ? [cs.tertiary, cs.tertiary.withOpacity(0.7)] : [cs.primary, cs.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (closed ? cs.tertiary : cs.primary).withOpacity(0.3),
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
              Icon(closed ? Icons.celebration_outlined : Icons.credit_card,
                  color: cs.onPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  closed ? 'Долг закрыт' : (d.isPerson ? 'Долг человеку' : 'Кредитная карта'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onPrimary.withOpacity(0.92),
                    height: 1.2,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.onPrimary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('$rateStr% годовых',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onPrimary, height: 1.2)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('${_money(_principal)} ₽',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: cs.onPrimary,
                letterSpacing: -1.2,
                height: 1.0,
              )),
          const SizedBox(height: 6),
          Text(
            d.isPerson ? 'Кому: ${d.creditorName ?? d.name}' : 'Остаток на сегодня',
            style: TextStyle(fontSize: 13, color: cs.onPrimary.withOpacity(0.9), height: 1.3),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              backgroundColor: cs.onPrimary.withOpacity(0.22),
              color: cs.onPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Выплачено ${_money(_paidTotal)} ₽ из ${_money(d.startPrincipal)} ₽ · ${(_progress * 100).round()}%',
            style: TextStyle(fontSize: 12, color: cs.onPrimary.withOpacity(0.92), height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _buildFacts(ColorScheme cs, Debt d) {
    final tl = _timeline;
    final base = _baseline;
    final never = tl?.neverCloses ?? false;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        children: [
          _factRow(cs, 'Минимальный платёж', '${_money(_minPayment)} ₽/мес'),
          const SizedBox(height: 12),
          _factRow(cs, 'День списания', '${d.paymentDay}-е число'),
          const SizedBox(height: 12),
          _factRow(cs, 'Проценты в месяц', '${_money(FinancePlanner.monthlyInterest(_principal, d.annualRate))} ₽'),
          const SizedBox(height: 12),
          _factRow(
            cs,
            'Закрытие по плану',
            never ? 'не закроется' : (tl?.closeMonth == null ? '—' : _monthYear(tl!.closeMonth!)),
            valueColor: never ? cs.error : cs.tertiary,
          ),
          const SizedBox(height: 12),
          _factRow(cs, 'Осталось месяцев', '${tl?.months ?? 0}'),
          const SizedBox(height: 12),
          _factRow(cs, 'Переплата по плану', '${_money(tl?.interestTotal ?? 0)} ₽'),
          if (base != null && !base.neverCloses) ...[
            const SizedBox(height: 12),
            _factRow(cs, 'Без досрочки', '${base.months} мес · ${_money(base.interestTotal)} ₽',
                valueColor: cs.onSurfaceVariant),
          ],
        ],
      ),
    );
  }

  Widget _factRow(ColorScheme cs, String label, String value, {Color? valueColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.3)),
        ),
        const SizedBox(width: 12),
        Text(value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor ?? cs.onSurface,
              height: 1.3,
            )),
      ],
    );
  }

  Widget _buildChart(ColorScheme cs) {
    final steps = _timeline!.steps;
    final points = <double>[_principal, ...steps.map((s) => s.balanceAfter)];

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
          Text('Как тает долг',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 4),
          Text('${_monthShortYear(steps.first.month)} → ${_monthShortYear(steps.last.month)}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3)),
          const SizedBox(height: 14),
          SizedBox(
            height: 120,
            width: double.infinity,
            child: CustomPaint(
              painter: _BalanceChartPainter(
                points: points,
                line: cs.primary,
                fill: cs.primary.withOpacity(0.18),
                grid: cs.outline.withOpacity(0.3),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(ColorScheme cs) {
    final steps = _timeline!.steps;
    final visible = _showAllSteps ? steps : steps.take(12).toList();

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _showAllSteps = !_showAllSteps),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Icon(Icons.timeline, size: 20, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('График платежей',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                  ),
                  Text('${steps.length} мес',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  const SizedBox(width: 6),
                  Icon(_showAllSteps ? Icons.expand_less : Icons.expand_more,
                      color: cs.onSurfaceVariant, size: 22),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Column(
              children: visible.map((s) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: s.closed ? cs.tertiary.withOpacity(0.12) : cs.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: s.closed ? cs.tertiary.withOpacity(0.45) : cs.outline.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 62,
                        child: Text(_monthShortYear(s.month),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('платёж ${_money(s.payment)} ₽',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.25)),
                            const SizedBox(height: 2),
                            Text('проценты +${_money(s.interest)} ₽',
                                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.25)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${_money(s.balanceAfter)} ₽',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: s.closed ? cs.tertiary : cs.onSurface,
                                height: 1.2,
                              )),
                          if (s.closed)
                            Text('закрыт',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.tertiary, height: 1.2)),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          if (!_showAllSteps && steps.length > 12)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: TextButton(
                onPressed: () => setState(() => _showAllSteps = true),
                child: Text('Показать все ${steps.length} месяцев'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMinHistory(ColorScheme cs, Debt d) {
    if (d.minHistory.isEmpty) return const SizedBox.shrink();
    final sorted = List<MinPaymentChange>.from(d.minHistory)
      ..sort((a, b) => a.fromMonth.compareTo(b.fromMonth));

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
          Text('История минимального платежа',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 4),
          Text('Каждое значение действует со своего месяца — прошлые расчёты не переписываются.',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.35)),
          const SizedBox(height: 12),
          ...sorted.map((h) {
            final dt = DateTime.tryParse('${h.fromMonth}-01');
            final isCurrent = dt != null &&
                !FinancePlanner.monthStart(DateTime.now()).isBefore(dt);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(isCurrent ? Icons.play_arrow : Icons.schedule,
                      size: 16, color: isCurrent ? cs.primary : cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(dt == null ? h.fromMonth : 'с ${_monthYear(dt)}',
                        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.3)),
                  ),
                  Text('${_money(h.amount)} ₽',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? cs.primary : cs.onSurface,
                        height: 1.2,
                      )),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPayments(ColorScheme cs) {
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
                child: Text('Внесённые платежи',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              ),
              Text('${_payments.length}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 12),
          if (_payments.isEmpty)
            Text('Платежей пока не было',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.3))
          else
            ..._payments.map((t) {
              final bank = t.bankId == null
                  ? null
                  : widget.storage.banks.where((b) => b.id == t.bankId).toList();
              final bankName = (bank == null || bank.isEmpty) ? null : bank.first.name;
              final isCorrection = t.bankId == null;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outline.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (isCorrection ? cs.secondary : cs.tertiary).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(isCorrection ? Icons.tune : Icons.check,
                          size: 17, color: isCorrection ? cs.secondary : cs.tertiary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${t.date.day}.${t.date.month}.${t.date.year}${bankName != null ? ' · $bankName' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.25)),
                          if (t.comment.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(t.comment,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.25)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${_money(t.amount)} ₽',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: IconButton(
                        tooltip: 'Удалить платёж',
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.close, size: 17, color: cs.error),
                        onPressed: () => _deletePayment(t),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildNotes(ColorScheme cs, Debt d) {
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
          Text('Заметки',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
          const SizedBox(height: 8),
          Text(d.notes!, style: TextStyle(fontSize: 13, color: cs.onSurface, height: 1.45)),
        ],
      ),
    );
  }
}

class _BalanceChartPainter extends CustomPainter {
  final List<double> points;
  final Color line;
  final Color fill;
  final Color grid;

  _BalanceChartPainter({
    required this.points,
    required this.line,
    required this.fill,
    required this.grid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    double maxV = points.first;
    for (final p in points) {
      if (p > maxV) maxV = p;
    }
    if (maxV <= 0) maxV = 1;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final fillPath = Path();
    final stepX = size.width / (points.length - 1);

    for (int i = 0; i < points.length; i++) {
      final x = stepX * i;
      final y = size.height - (points[i] / maxV) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = Join.round,
    );

    final lastX = size.width;
    final lastY = size.height - (points.last / maxV) * size.height;
    canvas.drawCircle(Offset(lastX, lastY), 4, Paint()..color = line);

    final firstY = size.height - (points.first / maxV) * size.height;
    canvas.drawCircle(Offset(0, firstY), 3.4, Paint()..color = line);

    final arc = math.pi;
    if (arc < 0) canvas.drawCircle(Offset.zero, 0, Paint());
  }

  @override
  bool shouldRepaint(covariant _BalanceChartPainter old) =>
      old.points != points || old.line != line || old.fill != fill || old.grid != grid;
}
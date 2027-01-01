// lib/screens/budget_screen.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/transaction.dart';
import '../models/budget_category.dart';
import '../models/bank.dart';
import '../models/debt.dart';
import '../models/goal.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/theme_service.dart';
import '../services/finance_planner.dart';
import '../widgets/modern_app_bar.dart';
import '../widgets/add_transaction_modal.dart';
import '../widgets/add_income_modal.dart';
import '../widgets/add_transfer_modal.dart';
import '../widgets/add_goal_modal.dart';
import 'banks_editor_screen.dart';
import 'recurring_payments_screen.dart';
import 'budget_categories_editor_screen.dart';
import 'debts_screen.dart';
import 'debt_detail_screen.dart';
import 'goals_screen.dart';

class BudgetScreen extends StatefulWidget {
  final StorageService storage;
  final SyncService sync;
  final ThemeService themeService;
  final VoidCallback onAvatarTap;

  const BudgetScreen({
    super.key,
    required this.storage,
    required this.sync,
    required this.themeService,
    required this.onAvatarTap,
  });

  @override
  State<BudgetScreen> createState() => BudgetScreenState();
}

class BudgetScreenState extends State<BudgetScreen> {
  DateTime _currentMonth = DateTime.now();
  String _tab = 'overview';
  List<Transaction> _transactions = [];
  List<BudgetCategory> _categories = [];
  List<Bank> _banks = [];
  String? _displayBankId;

  // Сводка по долгам
  double _debtTotal = 0;
  int _debtCount = 0;
  DateTime? _freedomMonth;
  bool _debtNever = false;

  // Сводка по целям
  int _goalCount = 0;
  double _goalSavedTotal = 0;
  double _goalTargetTotal = 0;
  Goal? _nearestGoal;
  double _nearestSaved = 0;

  static const _monthNamesFull = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'
  ];
  static const _monthNamesLower = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
  ];

  @override
  void initState() {
    super.initState();
    _displayBankId = widget.storage.walletDisplayBankId;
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
    setState(() {
      _transactions = widget.storage.transactions;
      _categories = widget.storage.budgetCategories;
      _banks = widget.storage.banks;
      if (_displayBankId != null && !_banks.any((b) => b.id == _displayBankId)) {
        _displayBankId = null;
        widget.storage.walletDisplayBankId = null;
      }
      _recomputeDebts();
      _recomputeGoals();
    });
  }

  void _recomputeDebts() {
    final now = DateTime.now();
    final startMonth = FinancePlanner.monthStart(now);
    final debts = widget.storage.debts.where((d) => !d.archived).toList();

    final snaps = <DebtSnapshot>[];
    for (final d in debts) {
      final p = FinancePlanner.currentPrincipal(
        d,
        widget.storage.debtPaymentsByMonth(d.id.toString()),
        now,
      );
      if (p > 0.01) snaps.add(DebtSnapshot(d, p));
    }

    _debtCount = snaps.length;
    _debtTotal = snaps.fold(0.0, (s, e) => s + e.principal);

    if (snaps.isEmpty) {
      _freedomMonth = null;
      _debtNever = false;
      return;
    }

    final plan = FinancePlanner.buildPlan(
      debts: snaps,
      extra: widget.storage.debtExtraMonthly,
      strategy: widget.storage.debtStrategy == 'snowball'
          ? PayoffStrategy.snowball
          : PayoffStrategy.avalanche,
      startMonth: startMonth,
    );
    _freedomMonth = plan.freedomMonth;
    _debtNever = plan.neverEnds;
  }

  void _recomputeGoals() {
    final goals = widget.storage.goals.where((g) => !g.archived).toList();
    _goalCount = goals.length;
    _goalSavedTotal = 0;
    _goalTargetTotal = 0;
    _nearestGoal = null;
    _nearestSaved = 0;

    DateTime? nearestDate;
    Goal? fallback;
    double fallbackSaved = 0;

    for (final g in goals) {
      final saved = widget.storage.goalSavedAmount(g);
      _goalSavedTotal += saved;
      _goalTargetTotal += g.targetAmount;
      final remaining = g.targetAmount - saved;
      if (remaining <= 0.01) continue;

      if (g.deadline != null && g.deadline!.isNotEmpty) {
        final d = DateTime.tryParse(g.deadline!);
        if (d != null) {
          if (nearestDate == null || d.isBefore(nearestDate)) {
            nearestDate = d;
            _nearestGoal = g;
            _nearestSaved = saved;
          }
          continue;
        }
      }
      if (fallback == null) {
        fallback = g;
        fallbackSaved = saved;
      }
    }
    if (_nearestGoal == null && fallback != null) {
      _nearestGoal = fallback;
      _nearestSaved = fallbackSaved;
    }
  }

  Future<void> _refresh() async {
    await widget.sync.forcePullNow();
    _load();
  }

  List<Transaction> get _monthTransactions {
    final start = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final end = DateTime(_currentMonth.year, _currentMonth.month + 1, 0, 23, 59);
    return _transactions.where((t) =>
        t.date.isAfter(start.subtract(const Duration(seconds: 1))) &&
        t.date.isBefore(end.add(const Duration(seconds: 1)))).toList();
  }

  double get _incomes => _monthTransactions.where((t) => t.type == 'income').fold(0.0, (s, t) => s + t.amount);
  double get _expenses => _monthTransactions.where((t) => t.type == 'expense').fold(0.0, (s, t) => s + t.amount);

  double _bankBalance(String bankId) => widget.storage.bankBalance(bankId);

  double get _totalBanksBalance {
    double total = 0;
    for (final b in _banks) {
      total += _bankBalance(b.id);
    }
    return total;
  }

  double get _displayBalance => _displayBankId == null ? _totalBanksBalance : _bankBalance(_displayBankId!);

  String get _displayLabel {
    if (_displayBankId == null) return 'Общий баланс';
    final b = _banks.firstWhere((x) => x.id == _displayBankId, orElse: () => Bank(id: '', name: 'Банк'));
    return b.name;
  }

  Map<String, double> _breakdown() {
    final map = <String, double>{};
    for (final t in _monthTransactions.where((t) => t.type == 'expense')) {
      map[t.categoryId] = (map[t.categoryId] ?? 0) + t.amount;
    }
    return map;
  }

  Map<String, double> _health() {
    double obligatory = 0, conscious = 0, impulsive = 0;
    for (final t in _monthTransactions.where((t) => t.type == 'expense')) {
      if (t.nature == 'obligatory') {
        obligatory += t.amount;
      } else if (t.nature == 'impulsive') {
        impulsive += t.amount;
      } else {
        conscious += t.amount;
      }
    }
    final total = obligatory + conscious + impulsive;
    if (total == 0) return {'obligatory': 0, 'conscious': 0, 'impulsive': 0};
    return {
      'obligatory': obligatory / total * 100,
      'conscious': conscious / total * 100,
      'impulsive': impulsive / total * 100,
    };
  }

  void _changeMonth(int delta) {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + delta, 1);
    });
  }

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

  void openAddModal() => _openAddExpenseModal();
  void openAddIncomeModal() => _openAddIncomeModal();
  void openAddTransferModal() => _openAddTransferModal();

  void _openAddExpenseModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddTransactionModal(
        categories: _categories.where((c) => c.type == 'expense').toList(),
        banks: _banks,
        onSave: (t) {
          final list = List<Transaction>.from(_transactions)..add(t);
          widget.storage.transactions = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openAddIncomeModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddIncomeModal(
        categories: _categories.where((c) => c.type == 'income').toList(),
        banks: _banks,
        onSave: (t) {
          final list = List<Transaction>.from(_transactions)..add(t);
          widget.storage.transactions = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openAddTransferModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddTransferModal(
        banks: _banks,
        onSave: (t) {
          final list = List<Transaction>.from(_transactions)..add(t);
          widget.storage.transactions = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openEditModal(Transaction t) {
    if (t.type == 'debt_payment') {
      final id = t.debtId;
      if (id == null) {
        _openTransactionActions(t);
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DebtDetailScreen(
          storage: widget.storage,
          sync: widget.sync,
          debtId: id,
          strategy: widget.storage.debtStrategy,
          extra: widget.storage.debtExtraMonthly,
        ),
      )).then((_) => _load());
      return;
    }
    if (t.type == 'goal_deposit' || t.type == 'goal_withdraw') {
      _openTransactionActions(t);
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        if (t.type == 'income') {
          return AddIncomeModal(
            categories: _categories.where((c) => c.type == 'income').toList(),
            banks: _banks,
            initialTransaction: t,
            onSave: (updated) {
              final list = List<Transaction>.from(_transactions);
              final i = list.indexWhere((e) => e.id == updated.id);
              if (i >= 0) list[i] = updated;
              widget.storage.transactions = list;
              _load();
              widget.sync.schedulePush();
            },
          );
        } else if (t.type == 'transfer') {
          return _TransferActionsSheet(
            transaction: t,
            banks: _banks,
            onDelete: () {
              Navigator.pop(context);
              _deleteTransaction(t);
            },
          );
        } else {
          return AddTransactionModal(
            categories: _categories.where((c) => c.type == 'expense').toList(),
            banks: _banks,
            initialTransaction: t,
            onSave: (updated) {
              final list = List<Transaction>.from(_transactions);
              final i = list.indexWhere((e) => e.id == updated.id);
              if (i >= 0) list[i] = updated;
              widget.storage.transactions = list;
              _load();
              widget.sync.schedulePush();
            },
          );
        }
      },
    );
  }

  void _deleteTransaction(Transaction t) {
    final now = DateTime.now().millisecondsSinceEpoch;
    widget.storage.addTombstone('transactions', t.id, now, widget.storage.myPartnerId ?? 'unknown');
    final list = List<Transaction>.from(_transactions)..removeWhere((e) => e.id == t.id);
    widget.storage.transactions = list;
    _load();
    widget.sync.schedulePush();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Операция ${_money(t.amount)} ₽ удалена')),
    );
  }

  void _openTransactionActions(Transaction t) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final meta = _txMeta(t, cs);
        final bank = t.bankId == null
            ? null
            : _banks.where((b) => b.id == t.bankId).toList();
        final bankName = (bank == null || bank.isEmpty) ? null : bank.first.name;

        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      width: 46, height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: meta.color.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: meta.icon != null
                          ? Icon(meta.icon, color: meta.color, size: 22)
                          : Text(meta.emoji ?? '📦', style: const TextStyle(fontSize: 20, height: 1.0)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(meta.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.25)),
                          const SizedBox(height: 3),
                          Text('${t.date.day}.${t.date.month}.${t.date.year}${bankName != null ? ' · $bankName' : ''}',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3)),
                        ],
                      ),
                    ),
                    Text('${meta.sign}${_money(t.amount)} ₽',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: meta.color, height: 1.2)),
                  ],
                ),
                if (t.comment.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(t.comment, style: TextStyle(fontSize: 14, color: cs.onSurface, height: 1.4)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _deleteTransaction(t);
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Удалить операцию'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cs.error,
                      side: BorderSide(color: cs.error),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openBanksEditor() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BanksEditorScreen(storage: widget.storage, sync: widget.sync),
    )).then((_) => _load());
  }

  void _openRecurring() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RecurringPaymentsScreen(storage: widget.storage, sync: widget.sync),
    )).then((_) => _load());
  }

  void _openCategoriesEditor() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BudgetCategoriesEditorScreen(storage: widget.storage, sync: widget.sync),
    )).then((_) => _load());
  }

  void _openDebts() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DebtsScreen(storage: widget.storage, sync: widget.sync),
    )).then((_) => _load());
  }

  void _openGoals() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GoalsScreen(storage: widget.storage, sync: widget.sync),
    )).then((_) => _load());
  }

  void _setDisplayBank(String? id) {
    setState(() => _displayBankId = id);
    widget.storage.walletDisplayBankId = id;
  }

  String _monthName(int m) => _monthNamesFull[m - 1];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          ModernAppBar(
            title: 'Кошелёк',
            onAvatarTap: widget.onAvatarTap,
            avatarEmoji: widget.storage.myAvatar,
            actions: [
              IconButton(
                tooltip: 'Категории',
                icon: Icon(Icons.tune, color: cs.primary, size: 22),
                onPressed: _openCategoriesEditor,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Предыдущий месяц',
                  onPressed: () => _changeMonth(-1),
                  icon: Icon(Icons.chevron_left, color: cs.onSurface),
                ),
                Expanded(
                  child: Text('${_monthName(_currentMonth.month)} ${_currentMonth.year}',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2)),
                ),
                IconButton(
                  tooltip: 'Следующий месяц',
                  onPressed: () => _changeMonth(1),
                  icon: Icon(Icons.chevron_right, color: cs.onSurface),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: cs.primary,
              backgroundColor: cs.surface,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                children: [
                  _buildTotalBalanceCard(cs),
                  const SizedBox(height: 16),
                  _buildBanksList(cs),
                  const SizedBox(height: 16),
                  _buildEntriesRow(cs),
                  const SizedBox(height: 20),
                  _buildTabs(cs),
                  const SizedBox(height: 16),
                  if (_tab == 'overview') _buildOverview(cs),
                  if (_tab == 'transactions') _buildTransactions(cs),
                  if (_tab == 'categories') _buildCategories(cs),
                  if (_tab == 'banks_stats') _buildBanksStats(cs),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== МИНИ-КАРТОЧКИ ВХОДЫ ====================

  Widget _buildEntriesRow(ColorScheme cs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _buildDebtsEntry(cs)),
        const SizedBox(width: 12),
        Expanded(child: _buildGoalsEntry(cs)),
      ],
    );
  }

  Widget _buildDebtsEntry(ColorScheme cs) {
    final hasDebts = _debtCount > 0;
    final accent = _debtNever ? cs.error : cs.primary;

    String subtitle;
    if (!hasDebts) {
      subtitle = 'Долгов нет';
    } else if (_debtNever) {
      subtitle = 'Платежа не хватает';
    } else if (_freedomMonth != null) {
      subtitle = 'Свобода ${_monthNamesLower[_freedomMonth!.month - 1]} ${_freedomMonth!.year}';
    } else {
      subtitle = '$_debtCount в работе';
    }

    return _entryCard(
      cs: cs,
      accent: accent,
      icon: hasDebts ? Icons.credit_card : Icons.credit_card_off_outlined,
      title: 'Долги',
      value: hasDebts ? '${_money(_debtTotal)} ₽' : '—',
      subtitle: subtitle,
      onTap: _openDebts,
    );
  }

  Widget _buildGoalsEntry(ColorScheme cs) {
    final hasGoals = _goalCount > 0;
    final g = _nearestGoal;
    final accent = g != null ? goalColorFor(g.colorHex) : cs.secondary;

    String subtitle;
    if (!hasGoals) {
      subtitle = 'Создай копилку';
    } else if (g != null) {
      final p = g.targetAmount > 0 ? (_nearestSaved / g.targetAmount * 100).round() : 0;
      subtitle = '${g.name} · $p%';
    } else {
      subtitle = 'Все цели достигнуты';
    }

    return _entryCard(
      cs: cs,
      accent: accent,
      icon: g != null ? goalIconFor(g.iconKey) : Icons.savings_outlined,
      title: 'Цели',
      value: hasGoals ? '${_money(_goalSavedTotal)} ₽' : '—',
      subtitle: subtitle,
      onTap: _openGoals,
    );
  }

  Widget _entryCard({
    required ColorScheme cs,
    required Color accent,
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [accent.withOpacity(0.14), cs.surfaceVariant],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36, height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, color: accent, size: 19),
                  ),
                  const Spacer(),
                  Icon(Icons.chevron_right, color: cs.onSurfaceVariant, size: 18),
                ],
              ),
              const SizedBox(height: 10),
              Text(title,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              const SizedBox(height: 4),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: accent, height: 1.15)),
              const SizedBox(height: 4),
              SizedBox(
                height: 30,
                child: Text(subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.3)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTotalBalanceCard(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [cs.primary, cs.secondary], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: cs.primary.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_displayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: cs.onPrimary.withOpacity(0.9), fontWeight: FontWeight.w500, height: 1.2)),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openBanksEditor,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.onPrimary.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.onPrimary.withOpacity(0.3)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 14, color: cs.onPrimary),
                    const SizedBox(width: 6),
                    Text('Банки', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onPrimary, height: 1.2)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('${_displayBalance.toStringAsFixed(0)} ₽',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: cs.onPrimary, letterSpacing: -1.2, height: 1.0)),
          const SizedBox(height: 16),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _balanceChip(cs, null, 'Общий'),
                const SizedBox(width: 8),
                ..._banks.map((b) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _balanceChip(cs, b.id, '${b.emoji} ${b.name}'),
                )),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _miniStat('Доходы', _incomes, cs.onPrimary),
              _miniStat('Расходы', _expenses, cs.onPrimary.withOpacity(0.85)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balanceChip(ColorScheme cs, String? id, String label) {
    final sel = _displayBankId == id;
    return GestureDetector(
      onTap: () => _setDisplayBank(id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? cs.onPrimary.withOpacity(0.25) : cs.onPrimary.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? cs.onPrimary : cs.onPrimary.withOpacity(0.3)),
        ),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, height: 1.2, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: cs.onPrimary)),
      ),
    );
  }

  Widget _miniStat(String label, double amount, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: color.withOpacity(0.85), height: 1.2)),
        const SizedBox(height: 4),
        Text('${amount.toStringAsFixed(0)} ₽', maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color, height: 1.2)),
      ],
    );
  }

  Widget _buildBanksList(ColorScheme cs) {
    if (_banks.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _banks.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (ctx, i) {
          final b = _banks[i];
          final balance = _bankBalance(b.id);
          final sel = _displayBankId == b.id;
          return GestureDetector(
            onTap: () => _setDisplayBank(b.id),
            child: Container(
              width: 164,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [cs.surfaceVariant, cs.surfaceVariant.withOpacity(0.7)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: sel ? cs.primary : cs.outline.withOpacity(0.5), width: sel ? 2 : 1),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32, height: 32, alignment: Alignment.center,
                        decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                        child: Text(b.emoji, style: const TextStyle(fontSize: 16, height: 1.0)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(b.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Баланс', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.2)),
                      const SizedBox(height: 2),
                      Text('${balance.toStringAsFixed(0)} ₽',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: balance >= 0 ? cs.primary : cs.error, height: 1.1)),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTabs(ColorScheme cs) {
    final tabs = [('overview', 'Обзор'), ('transactions', 'Транзакции'), ('banks_stats', 'Банки'), ('categories', 'Категории')];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(14), border: Border.all(color: cs.outline.withOpacity(0.5))),
      child: Row(
        children: tabs.map((t) {
          final sel = t.$1 == _tab;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _tab = t.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                decoration: BoxDecoration(
                  color: sel ? cs.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: sel ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))] : null,
                ),
                child: Center(
                  child: Text(t.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, height: 1.2, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: sel ? cs.onSurface : cs.onSurfaceVariant)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBanksStats(ColorScheme cs) {
    if (_banks.isEmpty) {
      return Padding(padding: const EdgeInsets.all(32), child: Center(child: Text('Нет банков', style: TextStyle(color: cs.onSurfaceVariant))));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: GestureDetector(
            onTap: _openRecurring,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.outline.withOpacity(0.5))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.repeat, size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Text('Регулярные платежи', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2)),
              ]),
            ),
          ),
        ),
        ..._banks.map((b) {
          final bankTx = _monthTransactions.where((t) => t.bankId == b.id || t.toBankId == b.id).toList();
          final income = bankTx.where((t) => t.type == 'income' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final expense = bankTx.where((t) => t.type == 'expense' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final inTransfer = bankTx.where((t) => t.type == 'transfer' && t.toBankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final outTransfer = bankTx.where((t) => t.type == 'transfer' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final debtPay = bankTx.where((t) => t.type == 'debt_payment' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final goalOut = bankTx.where((t) => t.type == 'goal_deposit' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);
          final goalIn = bankTx.where((t) => t.type == 'goal_withdraw' && t.bankId == b.id).fold(0.0, (s, t) => s + t.amount);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40, height: 40, alignment: Alignment.center,
                      decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                      child: Text(b.emoji, style: const TextStyle(fontSize: 20, height: 1.0)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2))),
                    const SizedBox(width: 8),
                    Text('${_bankBalance(b.id).toStringAsFixed(0)} ₽', maxLines: 1, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.primary, height: 1.1)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _statChip('Доход', income, cs.tertiary, cs)),
                    Expanded(child: _statChip('Расход', expense, cs.error, cs)),
                    Expanded(child: _statChip('Перевод +', inTransfer, cs.secondary, cs)),
                    Expanded(child: _statChip('Перевод −', outTransfer, cs.tertiary, cs)),
                  ],
                ),
                if (debtPay > 0 || goalOut > 0 || goalIn > 0) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _statChip('Долги', debtPay, cs.primary, cs)),
                      Expanded(child: _statChip('В цели', goalOut, cs.secondary, cs)),
                      Expanded(child: _statChip('Из целей', goalIn, cs.tertiary, cs)),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _statChip(String label, double amount, Color color, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.2)),
        const SizedBox(height: 4),
        Text('${amount.toStringAsFixed(0)} ₽', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color, height: 1.2)),
      ],
    );
  }

  Widget _buildDashboard(ColorScheme cs) {
    final income = _incomes;
    final expense = _expenses;
    final net = income - expense;
    final savingsRate = income > 0 ? (net / income).clamp(0.0, 1.0) : 0.0;
    final percent = (savingsRate * 100).round();

    final entries = _breakdown().entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cs.primaryContainer.withOpacity(0.5), cs.surfaceVariant],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: savingsRate),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return CustomPaint(
                    size: const Size(74, 74),
                    painter: _DonutPainter(
                      progress: value,
                      track: cs.surface.withOpacity(0.7),
                      color: net >= 0 ? cs.tertiary : cs.error,
                    ),
                    child: SizedBox(
                      width: 74,
                      height: 74,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('$percent%', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.0)),
                            const SizedBox(height: 2),
                            Text('сбереж.', style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant, height: 1.0)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Сводка месяца', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
                    const SizedBox(height: 6),
                    Text('${net >= 0 ? '+' : '−'}${net.abs().toStringAsFixed(0)} ₽',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: net >= 0 ? cs.tertiary : cs.error, letterSpacing: -0.5, height: 1.1)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: _dashStat('Доходы', income, cs.tertiary, cs)),
                        const SizedBox(width: 8),
                        Expanded(child: _dashStat('Расходы', expense, cs.error, cs)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Топ расходов', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.4)),
            const SizedBox(height: 10),
            ...top.map((e) {
              final cat = _categories.firstWhere(
                (c) => c.id == e.key,
                orElse: () => BudgetCategory(id: e.key, name: 'Другое', emoji: '📦', type: 'expense'),
              );
              final share = expense > 0 ? e.value / expense : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 32, height: 32, alignment: Alignment.center,
                      decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(9)),
                      child: Text(cat.emoji, style: const TextStyle(fontSize: 15, height: 1.0)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2))),
                              const SizedBox(width: 8),
                              Text('${e.value.toStringAsFixed(0)} ₽', maxLines: 1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(value: share, minHeight: 5, backgroundColor: cs.surface, color: cs.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _dashStat(String label, double amount, Color color, ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.35))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, height: 1.2)),
          const SizedBox(height: 2),
          Text('${amount.toStringAsFixed(0)} ₽', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color, height: 1.2)),
        ],
      ),
    );
  }

  Widget _buildOverview(ColorScheme cs) {
    final health = _health();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDashboard(cs),
        const SizedBox(height: 24),
        Text('Финансовое здоровье', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2, letterSpacing: 0.2)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cs.surfaceVariant,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outline.withOpacity(0.5)),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Column(
            children: [
              _healthBar('Обязательные', health['obligatory'] ?? 0, cs.error, cs),
              const SizedBox(height: 14),
              _healthBar('Осознанные', health['conscious'] ?? 0, cs.secondary, cs),
              const SizedBox(height: 14),
              _healthBar('Импульсивные', health['impulsive'] ?? 0, cs.tertiary, cs),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _buildLimitsSection(cs),
        const SizedBox(height: 24),
        Text('Расходы по категориям', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2, letterSpacing: 0.2)),
        const SizedBox(height: 10),
        if (_breakdown().isEmpty)
          Container(
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.pie_chart_outline, size: 48, color: cs.onSurfaceVariant.withOpacity(0.5)),
                  const SizedBox(height: 12),
                  Text('Нет расходов за этот месяц', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14, height: 1.3)),
                ],
              ),
            ),
          )
        else
          ...(_breakdown().entries.map((e) {
            final cat = _categories.firstWhere(
              (c) => c.id == e.key,
              orElse: () => BudgetCategory(id: e.key, name: 'Другое', emoji: '📦', type: 'expense'),
            );
            final percent = _expenses > 0 ? e.value / _expenses * 100 : 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
              child: Row(
                children: [
                  Container(
                    width: 40, height: 40, alignment: Alignment.center,
                    decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                    child: Text(cat.emoji, style: const TextStyle(fontSize: 20, height: 1.0)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2))),
                            const SizedBox(width: 8),
                            Text('${e.value.toStringAsFixed(0)} ₽', maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(value: percent / 100, minHeight: 6, backgroundColor: cs.surface, color: cs.primary),
                        ),
                        const SizedBox(height: 6),
                        Text('${percent.toStringAsFixed(0)}% от расходов', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.2)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          })),
      ],
    );
  }

  Map<String, double> get _spentByCategory => _breakdown();

  List<BudgetCategory> get _categoriesWithLimits =>
      _categories.where((c) => c.type == 'expense' && c.monthlyLimit > 0).toList();

  Widget _buildLimitsSection(ColorScheme cs) {
    final limits = _categoriesWithLimits;
    final spent = _spentByCategory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Лимиты', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2, letterSpacing: 0.2))),
            GestureDetector(
              onTap: _addLimitModal,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: cs.primary.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.add, size: 16, color: cs.primary),
                  const SizedBox(width: 4),
                  Text('Добавить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary, height: 1.2)),
                ]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (limits.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
            child: Column(
              children: [
                Icon(Icons.flag_outlined, size: 36, color: cs.onSurfaceVariant.withOpacity(0.5)),
                const SizedBox(height: 8),
                Text('Лимитов пока нет', style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant, height: 1.3)),
                const SizedBox(height: 4),
                Text('Установите лимиты на категории,\nчтобы контролировать расходы', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant.withOpacity(0.7), height: 1.4)),
              ],
            ),
          )
        else
          ...limits.map((cat) {
            final spentAmount = spent[cat.id] ?? 0;
            final percent = spentAmount / cat.monthlyLimit;
            final isOver = percent > 1.0;
            final isWarning = percent >= 0.7 && percent <= 1.0;
            Color barColor;
            if (isOver) {
              barColor = cs.error;
            } else if (isWarning) {
              barColor = const Color(0xFFFFA726);
            } else {
              barColor = const Color(0xFF4CAF50);
            }
            return GestureDetector(
              onTap: () => _editLimitModal(cat),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: isOver ? cs.error.withOpacity(0.5) : cs.outline.withOpacity(0.5), width: isOver ? 1.5 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40, height: 40, alignment: Alignment.center,
                          decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                          child: Text(cat.emoji, style: const TextStyle(fontSize: 18, height: 1.0)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2))),
                        if (isOver) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(color: cs.error.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.warning_amber_rounded, size: 12, color: cs.error),
                              const SizedBox(width: 4),
                              Text('Превышен', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.error, height: 1.2)),
                            ]),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: percent.clamp(0.0, 1.0), minHeight: 8, backgroundColor: cs.surface, color: barColor),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${spentAmount.toStringAsFixed(0)} ₽', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: barColor, height: 1.2)),
                        Text('${cat.monthlyLimit.toStringAsFixed(0)} ₽', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant, height: 1.2)),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _editLimitModal(BudgetCategory cat) {
    final controller = TextEditingController(text: cat.monthlyLimit.toStringAsFixed(0));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            decoration: BoxDecoration(color: cs.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: cs.outline.withOpacity(0.5), borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(cat.emoji, style: const TextStyle(fontSize: 24, height: 1.0)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Лимит: ${cat.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2))),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.2),
                  decoration: InputDecoration(
                    labelText: 'Сумма в месяц',
                    hintText: 'Например, 15000',
                    suffixText: '₽',
                    suffixStyle: TextStyle(fontSize: 16, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    filled: true,
                    fillColor: cs.surfaceVariant,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          final updated = cat.copyWith(monthlyLimit: 0, updatedAt: DateTime.now().millisecondsSinceEpoch);
                          _saveCategory(updated);
                          Navigator.pop(ctx);
                        },
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), foregroundColor: cs.error, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: const Text('Убрать лимит', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () {
                          final val = double.tryParse(controller.text.replaceAll(',', '.')) ?? 0;
                          if (val <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Введите сумму больше 0')));
                            return;
                          }
                          final updated = cat.copyWith(monthlyLimit: val, updatedAt: DateTime.now().millisecondsSinceEpoch);
                          _saveCategory(updated);
                          Navigator.pop(ctx);
                        },
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: const Text('Сохранить'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _addLimitModal() {
    final categoriesWithoutLimit = _categories.where((c) => c.type == 'expense' && c.monthlyLimit == 0).toList();
    if (categoriesWithoutLimit.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('У всех категорий уже есть лимиты')));
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          decoration: BoxDecoration(color: cs.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: cs.outline.withOpacity(0.5), borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Text('Выберите категорию для лимита', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
              const SizedBox(height: 16),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: categoriesWithoutLimit.map((cat) {
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 2),
                      leading: Container(
                        width: 40, height: 40, alignment: Alignment.center,
                        decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                        child: Text(cat.emoji, style: const TextStyle(fontSize: 18, height: 1.0)),
                      ),
                      title: Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2)),
                      onTap: () {
                        Navigator.pop(ctx);
                        _editLimitModal(cat);
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _saveCategory(BudgetCategory updated) {
    final list = List<BudgetCategory>.from(_categories);
    final i = list.indexWhere((e) => e.id == updated.id);
    if (i >= 0) list[i] = updated;
    widget.storage.budgetCategories = list;
    _load();
    widget.sync.schedulePush();
  }

  Widget _healthBar(String label, double percent, Color color, ColorScheme cs) {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2))),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: percent / 100, minHeight: 10, backgroundColor: cs.surface, color: color),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 44, child: Text('${percent.toStringAsFixed(0)}%', textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color, height: 1.2))),
      ],
    );
  }

  _TxMeta _txMeta(Transaction t, ColorScheme cs) {
    if (t.type == 'transfer') {
      final bank = t.bankId != null ? _banks.where((b) => b.id == t.bankId).toList() : [];
      final toBank = t.toBankId != null ? _banks.where((b) => b.id == t.toBankId).toList() : [];
      final from = bank.isEmpty ? '?' : bank.first.name;
      final to = toBank.isEmpty ? '?' : toBank.first.name;
      return _TxMeta('Перевод: $from → $to', Icons.swap_horiz, cs.secondary, '');
    }
    if (t.type == 'debt_payment') {
      final d = widget.storage.debts.where((x) => x.id.toString() == t.debtId).toList();
      final name = d.isEmpty ? 'долг' : d.first.name;
      return _TxMeta(
        t.bankId == null ? 'Корректировка: $name' : 'Платёж по долгу: $name',
        t.bankId == null ? Icons.tune : Icons.credit_card,
        cs.primary,
        '−',
      );
    }
    if (t.type == 'goal_deposit') {
      final g = widget.storage.goals.where((x) => x.id.toString() == t.goalId).toList();
      final name = g.isEmpty ? 'цель' : g.first.name;
      return _TxMeta('В цель: $name', Icons.savings_outlined, cs.secondary, '−');
    }
    if (t.type == 'goal_withdraw') {
      final g = widget.storage.goals.where((x) => x.id.toString() == t.goalId).toList();
      final name = g.isEmpty ? 'цель' : g.first.name;
      return _TxMeta('Из цели: $name', Icons.savings_outlined, cs.tertiary, '+');
    }

    final cat = _categories.firstWhere(
      (c) => c.id == t.categoryId,
      orElse: () => BudgetCategory(id: t.categoryId, name: 'Другое', emoji: '📦', type: t.type),
    );
    final isIncome = t.type == 'income';
    return _TxMeta(
      t.comment.isEmpty ? cat.name : t.comment,
      null,
      isIncome ? cs.tertiary : cs.error,
      isIncome ? '+' : '−',
      emoji: cat.emoji,
    );
  }

  Widget _buildTransactions(ColorScheme cs) {
    final list = List<Transaction>.from(_monthTransactions)..sort((a, b) => b.date.compareTo(a.date));
    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.receipt_long_outlined, size: 48, color: cs.onSurfaceVariant.withOpacity(0.5)),
              const SizedBox(height: 12),
              Text('Нет транзакций за этот месяц', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14, height: 1.3)),
            ],
          ),
        ),
      );
    }
    return Column(
      children: list.map((t) {
        final meta = _txMeta(t, cs);
        final bank = t.bankId != null ? _banks.where((b) => b.id == t.bankId).toList() : [];
        final bankName = bank.isEmpty ? null : bank.first.name;
        final showBank = t.type != 'transfer' && bankName != null;

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openEditModal(t),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
                child: Row(
                  children: [
                    Container(
                      width: 44, height: 44, alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: meta.color.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: meta.icon != null
                          ? Icon(meta.icon, size: 21, color: meta.color)
                          : Text(meta.emoji ?? '📦', style: const TextStyle(fontSize: 20, height: 1.0)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(meta.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                          const SizedBox(height: 4),
                          Text(
                            '${t.date.day}.${t.date.month}.${t.date.year}${showBank ? ' · $bankName' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${meta.sign}${t.amount.abs().toStringAsFixed(0)} ₽',
                        maxLines: 1,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.2, color: meta.color)),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCategories(ColorScheme cs) {
    final expenses = _categories.where((c) => c.type == 'expense').toList();
    final incomes = _categories.where((c) => c.type == 'income' && c.id.startsWith('income_')).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Расходы', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.4, height: 1.2)),
        const SizedBox(height: 10),
        ...expenses.map((c) => _categoryTile(c, cs)),
        const SizedBox(height: 20),
        Text('Доходы', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, letterSpacing: 0.4, height: 1.2)),
        const SizedBox(height: 10),
        ...incomes.map((c) => _categoryTile(c, cs)),
      ],
    );
  }

  Widget _categoryTile(BudgetCategory c, ColorScheme cs) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withOpacity(0.5))),
      child: Row(
        children: [
          Container(
            width: 40, height: 40, alignment: Alignment.center,
            decoration: BoxDecoration(color: c.type == 'income' ? cs.tertiary.withOpacity(0.1) : cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
            child: Text(c.emoji, style: const TextStyle(fontSize: 18, height: 1.0)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.2))),
          if (c.monthlyLimit > 0) ...[
            const SizedBox(width: 8),
            Text('${c.monthlyLimit.toStringAsFixed(0)} ₽/мес', maxLines: 1, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600, height: 1.2)),
          ],
        ],
      ),
    );
  }
}

class _TxMeta {
  final String title;
  final IconData? icon;
  final Color color;
  final String sign;
  final String? emoji;
  const _TxMeta(this.title, this.icon, this.color, this.sign, {this.emoji});
}

class _TransferActionsSheet extends StatelessWidget {
  final Transaction transaction;
  final List<Bank> banks;
  final VoidCallback onDelete;

  const _TransferActionsSheet({
    required this.transaction,
    required this.banks,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final from = banks.where((b) => b.id == transaction.bankId).toList();
    final to = banks.where((b) => b.id == transaction.toBankId).toList();

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(color: cs.outline.withOpacity(0.5), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 46, height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.secondary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.swap_horiz, color: cs.secondary, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Перевод',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.2)),
                      const SizedBox(height: 3),
                      Text(
                        '${from.isEmpty ? '?' : from.first.name} → ${to.isEmpty ? '?' : to.first.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3),
                      ),
                    ],
                  ),
                ),
                Text('${transaction.amount.toStringAsFixed(0)} ₽',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Редактирование перевода не поддерживается — удали и создай заново.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.4),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Удалить перевод'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.error,
                  side: BorderSide(color: cs.error),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final double progress;
  final Color track;
  final Color color;

  _DonutPainter({required this.progress, required this.track, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 9) / 2;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.track != track || oldDelegate.color != color;
}
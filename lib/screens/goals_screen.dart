// lib/screens/goals_screen.dart

import 'package:flutter/material.dart';
import '../models/goal.dart';
import '../models/transaction.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/finance_planner.dart';
import '../widgets/add_goal_modal.dart';
import '../widgets/goal_contribution_modal.dart';

class GoalsScreen extends StatefulWidget {
  final StorageService storage;
  final SyncService sync;

  const GoalsScreen({super.key, required this.storage, required this.sync});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  List<Goal> _goals = [];
  bool _showArchived = false;

  static const _monthNames = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
    'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'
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
    setState(() {
      _goals = widget.storage.goals;
    });
  }

  List<Goal> get _visible {
    final list = _goals.where((g) => g.archived == _showArchived).toList();
    list.sort((a, b) {
      final da = a.deadline;
      final db = b.deadline;
      if (da == null && db == null) return a.createdAt.compareTo(b.createdAt);
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return list;
  }

  String _money(num v) {
    final s = v.abs().round().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '${v < 0 ? '−' : ''}$buf';
  }

  String _moneyShort(num v) {
    if (v.abs() >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}М';
    if (v.abs() >= 10000) return '${(v / 1000).toStringAsFixed(0)}к';
    return _money(v);
  }

  String _plural(int n, String one, String few, String many) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return one;
    if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return few;
    return many;
  }

  double _saved(Goal g) => widget.storage.goalSavedAmount(g);

  GoalForecast _forecast(Goal g) => FinancePlanner.forecastGoal(
        goal: g,
        saved: _saved(g),
        today: DateTime.now(),
      );

  double get _totalSaved {
    double s = 0;
    for (final g in _goals) {
      if (g.archived) continue;
      s += _saved(g);
    }
    return s;
  }

  double get _totalTarget {
    double s = 0;
    for (final g in _goals) {
      if (g.archived) continue;
      s += g.targetAmount;
    }
    return s;
  }

  double get _totalMonthly {
    double s = 0;
    for (final g in _goals) {
      if (g.archived) continue;
      final f = _forecast(g);
      s += f.requiredMonthly;
    }
    return s;
  }

  // ==================== ДЕЙСТВИЯ ====================

  void _openAdd() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddGoalModal(
        onSave: (g) {
          final list = widget.storage.goals.toList()..add(g);
          widget.storage.goals = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openEdit(Goal g) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddGoalModal(
        initialGoal: g,
        currentSaved: _saved(g),
        onSave: (updated) {
          final list = widget.storage.goals.toList();
          final i = list.indexWhere((e) => e.id == updated.id);
          if (i >= 0) list[i] = updated;
          widget.storage.goals = list;
          _load();
          widget.sync.schedulePush();
        },
      ),
    );
  }

  void _openContribution(Goal g, {bool withdraw = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoalContributionModal(
        goal: g,
        saved: _saved(g),
        banks: widget.storage.banks,
        withdraw: withdraw,
        onSave: (t) {
          final list = widget.storage.transactions.toList()..add(t);
          widget.storage.transactions = list;
          _load();
          widget.sync.schedulePush();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(withdraw
                  ? 'Забрали ${_money(t.amount)} ₽ из копилки'
                  : 'Копилка пополнена на ${_money(t.amount)} ₽'),
            ),
          );
        },
      ),
    );
  }

  void _toggleArchive(Goal g) {
    final list = widget.storage.goals.toList();
    final i = list.indexWhere((e) => e.id == g.id);
    if (i < 0) return;
    list[i] = g.copyWith(
      archived: !g.archived,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    widget.storage.goals = list;
    _load();
    widget.sync.schedulePush();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(g.archived ? 'Цель возвращена' : 'Цель в архиве')),
    );
  }

  Future<void> _delete(Goal g) async {
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cs.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Удалить цель?', style: TextStyle(color: cs.onSurface)),
        content: Text(
          '«${g.name}» исчезнет у обоих. Накопленные ${_money(_saved(g))} ₽ останутся в истории операций — верни их на счёт вручную, если нужно.',
          style: TextStyle(color: cs.onSurfaceVariant, height: 1.4),
        ),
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
    widget.storage.addTombstone('goals', g.id.toString(), now, widget.storage.myPartnerId ?? 'unknown');
    final list = widget.storage.goals.toList()..removeWhere((e) => e.id == g.id);
    widget.storage.goals = list;
    _load();
    widget.sync.schedulePush();
  }

  void _showHistory(Goal g) {
    final txs = widget.storage.transactions
        .where((t) => t.goalId == g.id.toString() && (t.type == 'goal_deposit' || t.type == 'goal_withdraw'))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final accent = goalColorFor(g.colorHex);
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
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
                  Icon(goalIconFor(g.iconKey), color: accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('История: ${g.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (txs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text('Операций пока не было',
                        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (g.startSaved > 0)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                            color: cs.surfaceVariant,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.flag_outlined, size: 16, color: cs.onSurfaceVariant),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text('Начальный остаток',
                                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                              ),
                              Text('${_money(g.startSaved)} ₽',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface)),
                            ],
                          ),
                        ),
                      ...txs.map((t) {
                        final isDeposit = t.type == 'goal_deposit';
                        final bank = t.bankId == null
                            ? null
                            : widget.storage.banks.where((b) => b.id == t.bankId).toList();
                        final bankName = (bank == null || bank.isEmpty) ? null : bank.first.name;
                        final color = isDeposit ? cs.tertiary : cs.secondary;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: cs.surfaceVariant,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: cs.outline.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34, height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(isDeposit ? Icons.arrow_downward : Icons.arrow_upward,
                                    size: 17, color: color),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${t.date.day}.${t.date.month}.${t.date.year}${bankName != null ? ' · $bankName' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.25),
                                    ),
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
                              Text('${isDeposit ? '+' : '−'}${_money(t.amount)} ₽',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color, height: 1.2)),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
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
    final list = _visible;
    final archivedCount = _goals.where((g) => g.archived).length;

    return Scaffold(
      backgroundColor: cs.background,
      appBar: AppBar(
        title: const Text('Цели'),
        actions: [
          if (archivedCount > 0 || _showArchived)
            IconButton(
              tooltip: _showArchived ? 'Активные цели' : 'Архив',
              onPressed: () => setState(() => _showArchived = !_showArchived),
              icon: Icon(_showArchived ? Icons.unarchive_outlined : Icons.archive_outlined, color: cs.primary),
            ),
          IconButton(
            tooltip: 'Новая цель',
            onPressed: _openAdd,
            icon: Icon(Icons.add, color: cs.primary),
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
            if (!_showArchived && _goals.any((g) => !g.archived)) ...[
              _buildSummary(cs),
              const SizedBox(height: 16),
            ],
            if (list.isEmpty)
              _buildEmpty(cs)
            else
              ...list.map((g) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildGoalCard(cs, g),
                  )),
            if (!list.isEmpty && !_showArchived) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _openAdd,
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Добавить цель', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    backgroundColor: cs.primary.withOpacity(0.08),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(ColorScheme cs) {
    final progress = _totalTarget > 0 ? (_totalSaved / _totalTarget).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cs.primary, cs.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: cs.primary.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.savings_outlined, color: cs.onPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Накоплено по всем целям',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onPrimary.withOpacity(0.92), height: 1.2)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('${_money(_totalSaved)} ₽',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: cs.onPrimary, letterSpacing: -1.2, height: 1.0)),
          const SizedBox(height: 6),
          Text('из ${_money(_totalTarget)} ₽ · ${(progress * 100).round()}%',
              style: TextStyle(fontSize: 13, color: cs.onPrimary.withOpacity(0.9), height: 1.3)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: cs.onPrimary.withOpacity(0.22),
              color: cs.onPrimary,
            ),
          ),
          if (_totalMonthly > 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.onPrimary.withOpacity(0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule, size: 15, color: cs.onPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Чтобы успеть в срок — ${_money(_totalMonthly)} ₽/мес на все цели',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onPrimary, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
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
          Icon(_showArchived ? Icons.archive_outlined : Icons.savings_outlined,
              size: 56, color: cs.onSurfaceVariant.withOpacity(0.6)),
          const SizedBox(height: 16),
          Text(_showArchived ? 'Архив пуст' : 'Целей пока нет',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface)),
          const SizedBox(height: 8),
          Text(
            _showArchived
                ? 'Завершённые цели можно убирать сюда, чтобы не мешали.'
                : 'Создай копилку: отпуск, техника, подушка безопасности. Посчитаем, сколько откладывать в месяц.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.4),
          ),
          if (!_showArchived) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openAdd,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Создать цель', style: TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGoalCard(ColorScheme cs, Goal g) {
    final accent = goalColorFor(g.colorHex);
    final saved = _saved(g);
    final f = _forecast(g);
    final progress = g.targetAmount > 0 ? (saved / g.targetAmount).clamp(0.0, 1.0) : 0.0;
    final done = f.remaining <= 0.01;
    final deadline = g.deadline == null ? null : DateTime.tryParse(g.deadline!);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: done ? cs.tertiary.withOpacity(0.5) : accent.withOpacity(0.35), width: done ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46, height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(goalIconFor(g.iconKey), color: accent, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.2)),
                    const SizedBox(height: 3),
                    Text(
                      deadline == null
                          ? 'Без срока'
                          : 'до ${deadline.day} ${_monthNames[deadline.month - 1]} ${deadline.year}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.3),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 44, height: 44,
                child: PopupMenuButton<String>(
                  tooltip: 'Действия',
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant, size: 20),
                  color: cs.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onSelected: (v) {
                    switch (v) {
                      case 'edit': _openEdit(g); break;
                      case 'withdraw': _openContribution(g, withdraw: true); break;
                      case 'history': _showHistory(g); break;
                      case 'archive': _toggleArchive(g); break;
                      case 'delete': _delete(g); break;
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Редактировать')),
                    if (saved > 0)
                      const PopupMenuItem(value: 'withdraw', child: Text('Забрать деньги')),
                    const PopupMenuItem(value: 'history', child: Text('История операций')),
                    PopupMenuItem(value: 'archive', child: Text(g.archived ? 'Вернуть из архива' : 'В архив')),
                    const PopupMenuItem(value: 'delete', child: Text('Удалить')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text('${_money(saved)} ₽',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: cs.onSurface, letterSpacing: -0.5, height: 1.1)),
              ),
              const SizedBox(width: 8),
              Text('из ${_moneyShort(g.targetAmount)} ₽',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.2)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: cs.surface,
              color: done ? cs.tertiary : accent,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${(progress * 100).round()}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: done ? cs.tertiary : accent, height: 1.2)),
              const Spacer(),
              if (!done)
                Text('осталось ${_money(f.remaining)} ₽',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.2)),
            ],
          ),

          const SizedBox(height: 12),
          if (done)
            _badge(cs, Icons.celebration_outlined, 'Цель достигнута', cs.tertiary)
          else if (deadline != null && f.monthsLeft <= 0)
            _badge(cs, Icons.warning_amber_rounded, 'Срок прошёл — нужно ${_money(f.remaining)} ₽', cs.error)
          else if (g.plannedMonthly > 0 && f.onTrack)
            _badge(cs, Icons.trending_up, 'Успеваем · ${_money(g.plannedMonthly)} ₽/мес', cs.tertiary)
          else if (g.plannedMonthly > 0 && !f.onTrack)
            _badge(cs, Icons.trending_down,
                'Отстаём на ${_money(f.gapMonthly)} ₽/мес · нужно ${_money(f.requiredMonthly)}', cs.error)
          else if (f.requiredMonthly > 0)
            _badge(cs, Icons.schedule, 'Нужно ${_money(f.requiredMonthly)} ₽/мес за ${f.monthsLeft} ${_plural(f.monthsLeft, 'месяц', 'месяца', 'месяцев')}', accent),

          if (!done && f.projectedDate != null && g.plannedMonthly > 0) ...[
            const SizedBox(height: 8),
            Text(
              'При текущем темпе накопим к ${_monthNames[f.projectedDate!.month - 1]} ${f.projectedDate!.year}',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.3),
            ),
          ],

          if (!_showArchived) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _openContribution(g),
                icon: const Icon(Icons.add, size: 18),
                label: Text(done ? 'Пополнить ещё' : 'Пополнить',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],

          if (g.notes != null && g.notes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(g.notes!,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _badge(ColorScheme cs, IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.3)),
          ),
        ],
      ),
    );
  }
}
import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/purchase.dart';
import '../models/purchase_list.dart';
import '../models/purchase_category.dart';
import '../models/task.dart';
import '../models/task_category.dart';
import '../models/shift.dart';
import '../models/shift_type.dart';
import '../models/partner.dart';
import '../models/transaction.dart';
import '../models/budget_category.dart';
import '../models/bank.dart';
import '../models/recurring_payment.dart';
import '../models/purchase_template.dart';
import '../models/purchase_history_entry.dart';
import '../models/debt.dart';
import '../models/goal.dart';
import '../models/income_source.dart';

class StorageService {
  late Box _box;
  late Box _outboxBox;
  late Box _tombstonesBox;

  Map<String, int> _vectorClock = {};

  Box get box => _box;

  String? get coupleCode => _box.get('coupleCode') as String?;
  set coupleCode(String? v) => _box.put('coupleCode', v);

  String? get myKey => _box.get('myKey') as String?;
  set myKey(String? v) => _box.put('myKey', v);

  String? get myPartnerId => _box.get('myPartnerId') as String?;
  set myPartnerId(String? v) => _box.put('myPartnerId', v);

  String get myName => _box.get('myName', defaultValue: '') as String;
  set myName(String v) => _box.put('myName', v);

  String get partnerName => _box.get('partnerName', defaultValue: '') as String;
  set partnerName(String v) => _box.put('partnerName', v);

  String? get currentUserId => _box.get('currentUserId') as String?;
  set currentUserId(String? v) => _box.put('currentUserId', v);

  int get serverVersion => _box.get('serverVersion', defaultValue: 0) as int;
  set serverVersion(int v) => _box.put('serverVersion', v);

  List<String> get members => List<String>.from(_box.get('members', defaultValue: <String>[]) as List);
  set members(List<String> v) => _box.put('members', v);

  String get myAvatar => _box.get('myAvatar', defaultValue: '🐻') as String;
  set myAvatar(String v) => _box.put('myAvatar', v);

  bool get isConfigured => coupleCode != null && myKey != null;

  // ===== ФОН И УВЕДОМЛЕНИЯ =====
  String? get bgImagePath => _box.get('bgImagePath') as String?;
  set bgImagePath(String? v) => _box.put('bgImagePath', v);

  double get bgBlur => (_box.get('bgBlur') as num?)?.toDouble() ?? 0.0;
  set bgBlur(double v) => _box.put('bgBlur', v);

  bool get notificationsEnabled => _box.get('notificationsEnabled', defaultValue: true) as bool;
  set notificationsEnabled(bool v) => _box.put('notificationsEnabled', v);

  int get notificationTiming => (_box.get('notificationTiming') as num?)?.toInt() ?? 15;
  set notificationTiming(int v) => _box.put('notificationTiming', v);

  // ===== КОШЕЛЁК (локальная настройка просмотра) =====
  String? get walletDisplayBankId => _box.get('walletDisplayBankId') as String?;
  set walletDisplayBankId(String? v) => _box.put('walletDisplayBankId', v);

  // ===== НОВОЕ: ПЛАНИРОВЩИК (общие настройки пары) =====

  /// Дневной минимум «ниже не опускаемся»
  double get dailyMinimum => (_box.get('dailyMinimum') as num?)?.toDouble() ?? 500.0;
  set dailyMinimum(double v) => _box.put('dailyMinimum', v);

  /// Стратегия погашения: 'avalanche' | 'snowball'
  String get debtStrategy => _box.get('debtStrategy', defaultValue: 'avalanche') as String;
  set debtStrategy(String v) => _box.put('debtStrategy', v);

  /// Сколько добавляем сверх минимальных платежей каждый месяц
  double get debtExtraMonthly => (_box.get('debtExtraMonthly') as num?)?.toDouble() ?? 0.0;
  set debtExtraMonthly(double v) => _box.put('debtExtraMonthly', v);

  /// Чей график задаёт границы горизонта (по умолчанию — жены)
  String? get incomeAnchorPartnerId => _box.get('incomeAnchorPartnerId') as String?;
  set incomeAnchorPartnerId(String? v) => _box.put('incomeAnchorPartnerId', v);

  /// Куда по умолчанию направляем свободные деньги: 'debts' | 'goals' | 'limit'
  String get freeMoneyDefault => _box.get('freeMoneyDefault', defaultValue: 'debts') as String;
  set freeMoneyDefault(String v) => _box.put('freeMoneyDefault', v);

  // ===== ПОГОДА / ВИДЖЕТ ЧАСОВ =====
  String get weatherCity => _box.get('weatherCity', defaultValue: '') as String;
  set weatherCity(String v) => _box.put('weatherCity', v);

  bool get weatherAutoGeo => _box.get('weatherAutoGeo', defaultValue: false) as bool;
  set weatherAutoGeo(bool v) => _box.put('weatherAutoGeo', v);

  String get cachedWeatherTemp => _box.get('wx_temp', defaultValue: '--°') as String;
  String get cachedWeatherCond => _box.get('wx_cond', defaultValue: '') as String;
  String get cachedWeatherCity => _box.get('wx_city', defaultValue: '') as String;
  int get cachedWeatherTs => (_box.get('wx_ts', defaultValue: 0) as num).toInt();

  void cacheWeather({required String temp, required String cond, required String city}) {
    _box.put('wx_temp', temp);
    _box.put('wx_cond', cond);
    _box.put('wx_city', city);
    _box.put('wx_ts', DateTime.now().millisecondsSinceEpoch);
  }

  // ===== VECTOR CLOCK =====
  Map<String, int> get vectorClock => Map<String, int>.from(_vectorClock);
  set vectorClock(Map<String, int> v) {
    _vectorClock = Map<String, int>.from(v);
    _box.put('vectorClock', v);
  }

  int incrementClock(String partnerId) {
    final current = _vectorClock[partnerId] ?? 0;
    _vectorClock[partnerId] = current + 1;
    _box.put('vectorClock', _vectorClock);
    return current + 1;
  }

  void applyRemoteClock(Map<String, int> remoteClock) {
    for (final entry in remoteClock.entries) {
      final current = _vectorClock[entry.key] ?? 0;
      if (entry.value > current) {
        _vectorClock[entry.key] = entry.value;
      }
    }
    _box.put('vectorClock', _vectorClock);
  }

  Future<void> init() async {
    await Hive.initFlutter();
    _box = await Hive.openBox('vmeste_data');
    _outboxBox = await Hive.openBox('vmeste_outbox');
    _tombstonesBox = await Hive.openBox('vmeste_tombstones');

    final savedClock = _box.get('vectorClock');
    if (savedClock != null) {
      _vectorClock = Map<String, int>.from(savedClock as Map);
    }
  }

  // ===== OUTBOX =====
  void addToOutbox(String type, String entityId, String operation, Map<String, dynamic>? data) {
    final id = '${DateTime.now().millisecondsSinceEpoch}_$entityId';
    _outboxBox.put(id, {
      'id': id,
      'type': type,
      'entityId': entityId,
      'operation': operation,
      'data': data,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'status': 'pending',
      'attempts': 0,
    });
  }

  List<Map<String, dynamic>> getPendingOperations() {
    return _outboxBox.values
        .where((v) => v['status'] == 'pending')
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList()
      ..sort((a, b) => (a['timestamp'] as int).compareTo(b['timestamp'] as int));
  }

  void markOperationSent(String id) {
    final op = _outboxBox.get(id);
    if (op != null) {
      final updated = Map<String, dynamic>.from(op as Map);
      updated['status'] = 'sent';
      _outboxBox.put(id, updated);
    }
  }

  void markOperationFailed(String id) {
    final op = _outboxBox.get(id);
    if (op != null) {
      final updated = Map<String, dynamic>.from(op as Map);
      updated['status'] = 'failed';
      updated['attempts'] = (updated['attempts'] as int? ?? 0) + 1;
      _outboxBox.put(id, updated);
    }
  }

  void clearSentOperations() {
    final keysToDelete = _outboxBox.keys
        .where((k) => _outboxBox.get(k)?['status'] == 'sent')
        .toList();
    for (final key in keysToDelete) {
      _outboxBox.delete(key);
    }
  }

  // ===== TOMBSTONES =====
  void addTombstone(String entityType, String entityId, int deletedAt, String deletedBy) {
    _tombstonesBox.put('${entityType}_$entityId', {
      'entityType': entityType,
      'entityId': entityId,
      'deletedAt': deletedAt,
      'deletedBy': deletedBy,
    });
  }

  bool isTombstoned(String entityType, String entityId) {
    return _tombstonesBox.containsKey('${entityType}_$entityId');
  }

  Map<String, dynamic>? getTombstone(String entityType, String entityId) {
    final data = _tombstonesBox.get('${entityType}_$entityId');
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }

  Map<String, Map<String, dynamic>> getAllTombstones() {
    final result = <String, Map<String, dynamic>>{};
    for (final key in _tombstonesBox.keys) {
      final data = _tombstonesBox.get(key);
      if (data != null) {
        result[key.toString()] = Map<String, dynamic>.from(data as Map);
      }
    }
    return result;
  }

  void removeTombstone(String entityType, String entityId) {
    _tombstonesBox.delete('${entityType}_$entityId');
  }

  void cleanupOldTombstones() {
    final cutoff = DateTime.now().millisecondsSinceEpoch - (90 * 24 * 60 * 60 * 1000);
    final keysToDelete = <String>[];
    for (final key in _tombstonesBox.keys) {
      final data = _tombstonesBox.get(key);
      if (data != null) {
        final deletedAt = data['deletedAt'] as int? ?? 0;
        if (deletedAt < cutoff) {
          keysToDelete.add(key.toString());
        }
      }
    }
    for (final key in keysToDelete) {
      _tombstonesBox.delete(key);
    }
  }

  // ===== ДАННЫЕ =====
  List<Purchase> get purchases {
    final raw = _box.get('purchases');
    if (raw == null) return [];
    return (raw as List).map((e) => Purchase.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set purchases(List<Purchase> v) => _box.put('purchases', v.map((e) => e.toJson()).toList());

  List<PurchaseList> get purchaseLists {
    final raw = _box.get('purchaseLists');
    if (raw == null) return [];
    return (raw as List).map((e) => PurchaseList.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set purchaseLists(List<PurchaseList> v) => _box.put('purchaseLists', v.map((e) => e.toJson()).toList());

  List<PurchaseCategory> get purchaseCategories {
    final raw = _box.get('purchaseCategories');
    if (raw == null) return [];
    return (raw as List).map((e) => PurchaseCategory.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set purchaseCategories(List<PurchaseCategory> v) => _box.put('purchaseCategories', v.map((e) => e.toJson()).toList());

  List<Task> get tasks {
    final raw = _box.get('tasks');
    if (raw == null) return [];
    return (raw as List).map((e) => Task.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set tasks(List<Task> v) => _box.put('tasks', v.map((e) => e.toJson()).toList());

  List<TaskCategory> get taskCategories {
    final raw = _box.get('taskCategories');
    if (raw == null) return [];
    return (raw as List).map((e) => TaskCategory.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set taskCategories(List<TaskCategory> v) => _box.put('taskCategories', v.map((e) => e.toJson()).toList());

  List<Shift> get shifts {
    final raw = _box.get('shifts');
    if (raw == null) return [];
    return (raw as List).map((e) => Shift.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set shifts(List<Shift> v) => _box.put('shifts', v.map((e) => e.toJson()).toList());

  List<ShiftType> get shiftTypes {
    final raw = _box.get('shiftTypes');
    if (raw == null) return [];
    return (raw as List).map((e) => ShiftType.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set shiftTypes(List<ShiftType> v) => _box.put('shiftTypes', v.map((e) => e.toJson()).toList());

  List<Partner> get partners {
    final raw = _box.get('partners');
    if (raw == null) return [];
    return (raw as List).map((e) => Partner.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set partners(List<Partner> v) => _box.put('partners', v.map((e) => e.toJson()).toList());

  List<Transaction> get transactions {
    final raw = _box.get('transactions');
    if (raw == null) return [];
    return (raw as List).map((e) => Transaction.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set transactions(List<Transaction> v) => _box.put('transactions', v.map((e) => e.toJson()).toList());

  List<BudgetCategory> get budgetCategories {
    final raw = _box.get('budgetCategories');
    if (raw == null) return [];
    return (raw as List).map((e) => BudgetCategory.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set budgetCategories(List<BudgetCategory> v) => _box.put('budgetCategories', v.map((e) => e.toJson()).toList());

  List<Bank> get banks {
    final raw = _box.get('banks');
    if (raw == null) return [];
    return (raw as List).map((e) => Bank.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set banks(List<Bank> v) => _box.put('banks', v.map((e) => e.toJson()).toList());

  List<RecurringPayment> get recurringPayments {
    final raw = _box.get('recurringPayments');
    if (raw == null) return [];
    return (raw as List).map((e) => RecurringPayment.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set recurringPayments(List<RecurringPayment> v) => _box.put('recurringPayments', v.map((e) => e.toJson()).toList());

  List<PurchaseTemplate> get purchaseTemplates {
    final raw = _box.get('purchaseTemplates');
    if (raw == null) return [];
    return (raw as List).map((e) => PurchaseTemplate.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set purchaseTemplates(List<PurchaseTemplate> v) => _box.put('purchaseTemplates', v.map((e) => e.toJson()).toList());

  List<PurchaseHistoryEntry> get purchaseHistory {
    final raw = _box.get('purchaseHistory');
    if (raw == null) return [];
    return (raw as List).map((e) => PurchaseHistoryEntry.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set purchaseHistory(List<PurchaseHistoryEntry> v) => _box.put('purchaseHistory', v.map((e) => e.toJson()).toList());

  // ===== НОВОЕ: ДОЛГИ / ЦЕЛИ / ГРАФИК ДОХОДОВ =====

  List<Debt> get debts {
    final raw = _box.get('debts');
    if (raw == null) return [];
    return (raw as List).map((e) => Debt.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set debts(List<Debt> v) => _box.put('debts', v.map((e) => e.toJson()).toList());

  List<Goal> get goals {
    final raw = _box.get('goals');
    if (raw == null) return [];
    return (raw as List).map((e) => Goal.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set goals(List<Goal> v) => _box.put('goals', v.map((e) => e.toJson()).toList());

  List<IncomeSource> get incomeSources {
    final raw = _box.get('incomeSources');
    if (raw == null) return [];
    return (raw as List).map((e) => IncomeSource.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
  set incomeSources(List<IncomeSource> v) => _box.put('incomeSources', v.map((e) => e.toJson()).toList());

  // ===== АГРЕГАТОРЫ ДЛЯ ПЛАНИРОВЩИКА =====

  String _monthKeyOf(DateTime d) =>
      '${d.year}-${d.month < 10 ? '0${d.month}' : '${d.month}'}';

  /// Платежи по долгу, сгруппированные по месяцам: 'YYYY-MM' -> сумма
  Map<String, double> debtPaymentsByMonth(String debtId) {
    final map = <String, double>{};
    for (final t in transactions) {
      if (t.type != 'debt_payment') continue;
      if (t.debtId != debtId) continue;
      final k = _monthKeyOf(t.date);
      map[k] = (map[k] ?? 0) + t.amount;
    }
    return map;
  }

  /// Всего внесено в цель (депозиты минус изъятия) + стартовый остаток
  double goalSavedAmount(Goal g) {
    double sum = g.startSaved;
    for (final t in transactions) {
      if (t.goalId != g.id.toString()) continue;
      if (t.type == 'goal_deposit') sum += t.amount;
      if (t.type == 'goal_withdraw') sum -= t.amount;
    }
    return sum < 0 ? 0 : sum;
  }

  /// Баланс банка с учётом ВСЕХ типов транзакций.
  /// Единый источник истины — экраны должны использовать его.
  double bankBalance(String bankId) {
    final b = banks.firstWhere(
      (x) => x.id == bankId,
      orElse: () => Bank(id: bankId, name: '?'),
    );
    double balance = b.initialBalance;
    for (final t in transactions) {
      if (t.type == 'transfer') {
        if (t.bankId == bankId) balance -= t.amount;
        if (t.toBankId == bankId) balance += t.amount;
        continue;
      }
      if (t.bankId != bankId) continue;
      if (t.isInflow) balance += t.amount;
      if (t.isOutflow) balance -= t.amount;
    }
    return balance;
  }

  double get totalBanksBalance {
    double sum = 0;
    for (final b in banks) {
      sum += bankBalance(b.id);
    }
    return sum;
  }

  /// Сумма всех копилок (отдельные счета, вне банков)
  double get totalGoalsSaved {
    double sum = 0;
    for (final g in goals) {
      if (g.archived) continue;
      sum += goalSavedAmount(g);
    }
    return sum;
  }

  Map<String, dynamic> snapshot() {
    return {
      'purchases': {for (final p in purchases) p.id.toString(): p.toJson()},
      'purchaseLists': {for (final l in purchaseLists) l.id.toString(): l.toJson()},
      'purchaseCategories': {for (final c in purchaseCategories) c.id.toString(): c.toJson()},
      'tasks': {for (final t in tasks) t.id.toString(): t.toJson()},
      'taskCategories': {for (final c in taskCategories) c.id.toString(): c.toJson()},
      'shifts': {for (final s in shifts) s.id.toString(): s.toJson()},
      'shiftTypes': {for (final t in shiftTypes) t.id.toString(): t.toJson()},
      'partners': {for (final p in partners) p.id.toString(): p.toJson()},
      'transactions': {for (final t in transactions) t.id.toString(): t.toJson()},
      'budgetCategories': {for (final c in budgetCategories) c.id.toString(): c.toJson()},
      'banks': {for (final b in banks) b.id.toString(): b.toJson()},
      'recurringPayments': {for (final r in recurringPayments) r.id.toString(): r.toJson()},
      'purchaseTemplates': {for (final t in purchaseTemplates) t.id.toString(): t.toJson()},
      'purchaseHistory': purchaseHistory.map((e) => e.toJson()).toList(),
      // НОВОЕ
      'debts': {for (final d in debts) d.id.toString(): d.toJson()},
      'goals': {for (final g in goals) g.id.toString(): g.toJson()},
      'incomeSources': {for (final s in incomeSources) s.id.toString(): s.toJson()},
      'plannerSettings': {
        'dailyMinimum': dailyMinimum,
        'debtStrategy': debtStrategy,
        'debtExtraMonthly': debtExtraMonthly,
        'incomeAnchorPartnerId': incomeAnchorPartnerId,
        'freeMoneyDefault': freeMoneyDefault,
        'updatedAt': (_box.get('plannerSettingsUpdatedAt') as num?)?.toInt() ?? 0,
      },
      'tombstones': getAllTombstones(),
      'vectorClock': vectorClock,
    };
  }

  /// Отметить изменение настроек планировщика (для merge по времени)
  void touchPlannerSettings() {
    _box.put('plannerSettingsUpdatedAt', DateTime.now().millisecondsSinceEpoch);
  }

  int get plannerSettingsUpdatedAt =>
      (_box.get('plannerSettingsUpdatedAt') as num?)?.toInt() ?? 0;

  void applyPlannerSettings(Map<String, dynamic> json) {
    if (json['dailyMinimum'] != null) {
      _box.put('dailyMinimum', (json['dailyMinimum'] as num).toDouble());
    }
    if (json['debtStrategy'] != null) {
      _box.put('debtStrategy', json['debtStrategy'] as String);
    }
    if (json['debtExtraMonthly'] != null) {
      _box.put('debtExtraMonthly', (json['debtExtraMonthly'] as num).toDouble());
    }
    _box.put('incomeAnchorPartnerId', json['incomeAnchorPartnerId'] as String?);
    if (json['freeMoneyDefault'] != null) {
      _box.put('freeMoneyDefault', json['freeMoneyDefault'] as String);
    }
    _box.put('plannerSettingsUpdatedAt', (json['updatedAt'] as num?)?.toInt() ?? 0);
  }

  Future<void> clearAll() async {
    await _box.clear();
    await _outboxBox.clear();
    await _tombstonesBox.clear();
    _vectorClock = {};
  }
}
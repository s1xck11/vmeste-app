/// Изменение минимального платежа с датой вступления в силу.
/// Нужно, чтобы уменьшение платежа по запросу в банке
/// действовало только на будущие месяцы, не переписывая прошлое.
class MinPaymentChange {
  final String fromMonth; // 'YYYY-MM'
  final double amount;

  const MinPaymentChange({required this.fromMonth, required this.amount});

  Map<String, dynamic> toJson() => {'fromMonth': fromMonth, 'amount': amount};

  factory MinPaymentChange.fromJson(Map<String, dynamic> json) => MinPaymentChange(
        fromMonth: json['fromMonth'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
      );
}

/// Долг: кредитная карта или долг человеку.
class Debt {
  final int id;
  String name;
  String kind; // 'credit_card' | 'person'
  String? bankId; // для кредитки
  String? creditorName; // для долга человеку («Родители»)
  double startPrincipal; // остаток на момент ввода
  String startMonth; // 'YYYY-MM' — с этого месяца идёт симуляция
  double annualRate; // годовая ставка, % (0 для беспроцентных)
  int paymentDay; // день списания минимального платежа
  List<MinPaymentChange> minHistory;
  String? notes;
  bool archived;
  int createdAt;
  int updatedAt;
  String? updatedBy;
  int? deletedAt;

  Debt({
    required this.id,
    required this.name,
    this.kind = 'credit_card',
    this.bankId,
    this.creditorName,
    this.startPrincipal = 0,
    required this.startMonth,
    this.annualRate = 0,
    this.paymentDay = 1,
    this.minHistory = const [],
    this.notes,
    this.archived = false,
    required this.createdAt,
    int? updatedAt,
    this.updatedBy,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  bool get isPerson => kind == 'person';

  String get displayCreditor =>
      isPerson ? (creditorName ?? name) : (bankId ?? name);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        if (bankId != null) 'bankId': bankId,
        if (creditorName != null) 'creditorName': creditorName,
        'startPrincipal': startPrincipal,
        'startMonth': startMonth,
        'annualRate': annualRate,
        'paymentDay': paymentDay,
        'minHistory': minHistory.map((e) => e.toJson()).toList(),
        if (notes != null) 'notes': notes,
        'archived': archived,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (updatedBy != null) 'updatedBy': updatedBy,
        if (deletedAt != null) 'deletedAt': deletedAt,
      };

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        kind: json['kind'] as String? ?? 'credit_card',
        bankId: json['bankId'] as String?,
        creditorName: json['creditorName'] as String?,
        startPrincipal: (json['startPrincipal'] as num?)?.toDouble() ?? 0,
        startMonth: json['startMonth'] as String? ?? '',
        annualRate: (json['annualRate'] as num?)?.toDouble() ?? 0,
        paymentDay: (json['paymentDay'] as num?)?.toInt() ?? 1,
        minHistory: (json['minHistory'] as List? ?? [])
            .map((e) => MinPaymentChange.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notes: json['notes'] as String?,
        archived: json['archived'] as bool? ?? false,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt: (json['updatedAt'] as num?)?.toInt(),
        updatedBy: json['updatedBy'] as String?,
        deletedAt: (json['deletedAt'] as num?)?.toInt(),
      );

  Debt copyWith({
    String? name,
    String? kind,
    String? bankId,
    String? creditorName,
    double? startPrincipal,
    String? startMonth,
    double? annualRate,
    int? paymentDay,
    List<MinPaymentChange>? minHistory,
    String? notes,
    bool? archived,
    int? updatedAt,
    String? updatedBy,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      Debt(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        bankId: bankId ?? this.bankId,
        creditorName: creditorName ?? this.creditorName,
        startPrincipal: startPrincipal ?? this.startPrincipal,
        startMonth: startMonth ?? this.startMonth,
        annualRate: annualRate ?? this.annualRate,
        paymentDay: paymentDay ?? this.paymentDay,
        minHistory: minHistory ?? this.minHistory,
        notes: notes ?? this.notes,
        archived: archived ?? this.archived,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        updatedBy: updatedBy ?? this.updatedBy,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );
}
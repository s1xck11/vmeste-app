/// Источник дохода в графике.
/// kind: 'monthly_day' (жена: основная + 2 аванса) | 'weekly' (ты: четверг)
/// Сумма здесь — только ожидание для подсказки.
/// В расчёт лимита идёт ФАКТ (транзакции дохода).
class IncomeSource {
  final int id;
  String label;
  String partnerId;
  String kind;
  int dayOfMonth; // для monthly_day
  int weekday; // для weekly: 1=Пн … 7=Вс
  double expectedAmount;
  bool shiftToEarlierWeekday; // выходной → раньше, в будний
  bool isHorizonAnchor; // границы горизонта строим по этим
  bool enabled;
  int createdAt;
  int updatedAt;
  String? updatedBy;
  int? deletedAt;

  IncomeSource({
    required this.id,
    required this.label,
    required this.partnerId,
    this.kind = 'monthly_day',
    this.dayOfMonth = 1,
    this.weekday = 4,
    this.expectedAmount = 0,
    this.shiftToEarlierWeekday = true,
    this.isHorizonAnchor = false,
    this.enabled = true,
    required this.createdAt,
    int? updatedAt,
    this.updatedBy,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'partnerId': partnerId,
        'kind': kind,
        'dayOfMonth': dayOfMonth,
        'weekday': weekday,
        'expectedAmount': expectedAmount,
        'shiftToEarlierWeekday': shiftToEarlierWeekday,
        'isHorizonAnchor': isHorizonAnchor,
        'enabled': enabled,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (updatedBy != null) 'updatedBy': updatedBy,
        if (deletedAt != null) 'deletedAt': deletedAt,
      };

  factory IncomeSource.fromJson(Map<String, dynamic> json) => IncomeSource(
        id: (json['id'] as num).toInt(),
        label: json['label'] as String? ?? '',
        partnerId: json['partnerId'] as String? ?? '',
        kind: json['kind'] as String? ?? 'monthly_day',
        dayOfMonth: (json['dayOfMonth'] as num?)?.toInt() ?? 1,
        weekday: (json['weekday'] as num?)?.toInt() ?? 4,
        expectedAmount: (json['expectedAmount'] as num?)?.toDouble() ?? 0,
        shiftToEarlierWeekday: json['shiftToEarlierWeekday'] as bool? ?? true,
        isHorizonAnchor: json['isHorizonAnchor'] as bool? ?? false,
        enabled: json['enabled'] as bool? ?? true,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt: (json['updatedAt'] as num?)?.toInt(),
        updatedBy: json['updatedBy'] as String?,
        deletedAt: (json['deletedAt'] as num?)?.toInt(),
      );

  IncomeSource copyWith({
    String? label,
    String? partnerId,
    String? kind,
    int? dayOfMonth,
    int? weekday,
    double? expectedAmount,
    bool? shiftToEarlierWeekday,
    bool? isHorizonAnchor,
    bool? enabled,
    int? updatedAt,
    String? updatedBy,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      IncomeSource(
        id: id,
        label: label ?? this.label,
        partnerId: partnerId ?? this.partnerId,
        kind: kind ?? this.kind,
        dayOfMonth: dayOfMonth ?? this.dayOfMonth,
        weekday: weekday ?? this.weekday,
        expectedAmount: expectedAmount ?? this.expectedAmount,
        shiftToEarlierWeekday: shiftToEarlierWeekday ?? this.shiftToEarlierWeekday,
        isHorizonAnchor: isHorizonAnchor ?? this.isHorizonAnchor,
        enabled: enabled ?? this.enabled,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        updatedBy: updatedBy ?? this.updatedBy,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );
}
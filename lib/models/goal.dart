/// Цель-копилка. Отдельный счёт: пополнение уводит деньги с банка.
class Goal {
  final int id;
  String name;
  String iconKey; // ключ векторной иконки, не эмодзи
  String colorHex;
  double targetAmount;
  double startSaved; // остаток на момент ввода (если копилка уже была)
  String? deadline; // 'YYYY-MM-DD'
  double plannedMonthly; // плановый взнос (0 = считать от дедлайна)
  int paymentDay; // день взноса
  bool archived;
  String? notes;
  int createdAt;
  int updatedAt;
  String? updatedBy;
  int? deletedAt;

  Goal({
    required this.id,
    required this.name,
    this.iconKey = 'target',
    this.colorHex = '#5B8DEF',
    this.targetAmount = 0,
    this.startSaved = 0,
    this.deadline,
    this.plannedMonthly = 0,
    this.paymentDay = 1,
    this.archived = false,
    this.notes,
    required this.createdAt,
    int? updatedAt,
    this.updatedBy,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'iconKey': iconKey,
        'colorHex': colorHex,
        'targetAmount': targetAmount,
        'startSaved': startSaved,
        if (deadline != null) 'deadline': deadline,
        'plannedMonthly': plannedMonthly,
        'paymentDay': paymentDay,
        'archived': archived,
        if (notes != null) 'notes': notes,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (updatedBy != null) 'updatedBy': updatedBy,
        if (deletedAt != null) 'deletedAt': deletedAt,
      };

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        iconKey: json['iconKey'] as String? ?? 'target',
        colorHex: json['colorHex'] as String? ?? '#5B8DEF',
        targetAmount: (json['targetAmount'] as num?)?.toDouble() ?? 0,
        startSaved: (json['startSaved'] as num?)?.toDouble() ?? 0,
        deadline: json['deadline'] as String?,
        plannedMonthly: (json['plannedMonthly'] as num?)?.toDouble() ?? 0,
        paymentDay: (json['paymentDay'] as num?)?.toInt() ?? 1,
        archived: json['archived'] as bool? ?? false,
        notes: json['notes'] as String?,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt: (json['updatedAt'] as num?)?.toInt(),
        updatedBy: json['updatedBy'] as String?,
        deletedAt: (json['deletedAt'] as num?)?.toInt(),
      );

  Goal copyWith({
    String? name,
    String? iconKey,
    String? colorHex,
    double? targetAmount,
    double? startSaved,
    String? deadline,
    double? plannedMonthly,
    int? paymentDay,
    bool? archived,
    String? notes,
    int? updatedAt,
    String? updatedBy,
    int? deletedAt,
    bool clearDeletedAt = false,
    bool clearDeadline = false,
  }) =>
      Goal(
        id: id,
        name: name ?? this.name,
        iconKey: iconKey ?? this.iconKey,
        colorHex: colorHex ?? this.colorHex,
        targetAmount: targetAmount ?? this.targetAmount,
        startSaved: startSaved ?? this.startSaved,
        deadline: clearDeadline ? null : (deadline ?? this.deadline),
        plannedMonthly: plannedMonthly ?? this.plannedMonthly,
        paymentDay: paymentDay ?? this.paymentDay,
        archived: archived ?? this.archived,
        notes: notes ?? this.notes,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedBy != null ? updatedAt : this.updatedAt,
        updatedBy: updatedBy ?? this.updatedBy,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );
}
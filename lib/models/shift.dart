/// Компонент дохода смены: почасовой или сдельный.
class ShiftIncomeComponent {
  String typeId;
  String mode;   // 'hourly' | 'piecework'
  double hours;
  double rate;
  double amount;
  bool followTypeRate; // НОВОЕ: брать актуальную ставку типа смены

  ShiftIncomeComponent({
    required this.typeId,
    this.mode = 'hourly',
    this.hours = 0,
    this.rate = 0,
    this.amount = 0,
    this.followTypeRate = true, // НОВОЕ
  });

  Map<String, dynamic> toJson() => {
        'typeId': typeId,
        'mode': mode,
        'hours': hours,
        'rate': rate,
        'amount': amount,
        'followTypeRate': followTypeRate, // НОВОЕ
      };

  factory ShiftIncomeComponent.fromJson(Map<String, dynamic> json) => ShiftIncomeComponent(
        typeId: json['typeId'] as String? ?? '',
        mode: json['mode'] as String? ?? 'hourly',
        hours: (json['hours'] as num?)?.toDouble() ?? 0,
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        // Старые данные без флага → следуем ставке типа,
        // чтобы изменение ставки в настройках пересчитывало зарплату.
        followTypeRate: json['followTypeRate'] as bool? ?? true,
      );

  ShiftIncomeComponent copyWith({
    String? typeId,
    String? mode,
    double? hours,
    double? rate,
    double? amount,
    bool? followTypeRate,
  }) =>
      ShiftIncomeComponent(
        typeId: typeId ?? this.typeId,
        mode: mode ?? this.mode,
        hours: hours ?? this.hours,
        rate: rate ?? this.rate,
        amount: amount ?? this.amount,
        followTypeRate: followTypeRate ?? this.followTypeRate,
      );
}

/// Модель смены.
class Shift {
  final int id;
  String date;
  String partner;
  String type;
  double hours;
  String startTime;
  String endTime;
  String notes;
  int notification;
  double? pieceworkAmount;
  double? income;
  String? importedFrom;
  String? location;
  List<ShiftIncomeComponent> components;
  int createdAt;
  int updatedAt;
  String? updatedBy;
  int? deletedAt;

  Shift({
    required this.id,
    required this.date,
    required this.partner,
    required this.type,
    this.hours = 0,
    this.startTime = '10:00',
    this.endTime = '22:00',
    this.notes = '',
    this.notification = 60,
    this.pieceworkAmount,
    this.income,
    this.importedFrom,
    this.location,
    this.components = const [],
    required this.createdAt,
    int? updatedAt,
    this.updatedBy,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'partner': partner,
        'type': type,
        'hours': hours,
        'startTime': startTime,
        'endTime': endTime,
        'notes': notes,
        'notification': notification,
        if (pieceworkAmount != null) 'pieceworkAmount': pieceworkAmount,
        if (income != null) 'income': income,
        if (importedFrom != null) 'importedFrom': importedFrom,
        if (location != null) 'location': location,
        'components': components.map((c) => c.toJson()).toList(),
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (updatedBy != null) 'updatedBy': updatedBy,
        if (deletedAt != null) 'deletedAt': deletedAt,
      };

  factory Shift.fromJson(Map<String, dynamic> json) => Shift(
        id: (json['id'] as num).toInt(),
        date: json['date'] as String? ?? '',
        partner: json['partner'] as String? ?? 'partner1',
        type: json['type'] as String? ?? '',
        hours: (json['hours'] as num?)?.toDouble() ?? 0,
        startTime: json['startTime'] as String? ?? '10:00',
        endTime: json['endTime'] as String? ?? '22:00',
        notes: json['notes'] as String? ?? '',
        notification: (json['notification'] as num?)?.toInt() ?? 60,
        pieceworkAmount: (json['pieceworkAmount'] as num?)?.toDouble(),
        income: (json['income'] as num?)?.toDouble(),
        importedFrom: json['importedFrom'] as String?,
        location: json['location'] as String?,
        components: (json['components'] as List? ?? [])
            .map((e) => ShiftIncomeComponent.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt: (json['updatedAt'] as num?)?.toInt(),
        updatedBy: json['updatedBy'] as String?,
        deletedAt: (json['deletedAt'] as num?)?.toInt(),
      );

  Shift copyWith({
    String? date,
    String? partner,
    String? type,
    double? hours,
    String? startTime,
    String? endTime,
    String? notes,
    int? notification,
    double? pieceworkAmount,
    double? income,
    String? location,
    List<ShiftIncomeComponent>? components,
    bool clearComponents = false,
    int? updatedAt,
    String? updatedBy,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Shift(
      id: id,
      date: date ?? this.date,
      partner: partner ?? this.partner,
      type: type ?? this.type,
      hours: hours ?? this.hours,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      notes: notes ?? this.notes,
      notification: notification ?? this.notification,
      pieceworkAmount: pieceworkAmount ?? this.pieceworkAmount,
      income: income ?? this.income,
      importedFrom: importedFrom,
      location: location ?? this.location,
      components: clearComponents ? const [] : (components ?? this.components),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }
}
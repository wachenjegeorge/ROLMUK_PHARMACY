class ShiftReport {
  final int id;
  final int cashierId;
  final String? cashierName;
  final String? role;
  final DateTime openedAt;
  final DateTime? closedAt;
  final double openingFloat;
  final double totalSales;
  final double totalCashSales;
  final double totalMpesaSales;
  final double totalCardSales;
  final double totalOtherSales;
  final double totalVat;
  final double totalDiscount;
  final int transactionCount;
  final double refundsTotal;
  final double totalExpenses;   // NEW
  final double cashExpenses;    // NEW
  final double? expectedCash;
  final double? closingCashCounted;
  final double? overShort;
  final String? notes;
  final String status;

  ShiftReport({
    required this.id,
    required this.cashierId,
    this.cashierName,
    this.role,
    required this.openedAt,
    this.closedAt,
    required this.openingFloat,
    required this.totalSales,
    required this.totalCashSales,
    required this.totalMpesaSales,
    required this.totalCardSales,
    required this.totalOtherSales,
    required this.totalVat,
    required this.totalDiscount,
    required this.transactionCount,
    required this.refundsTotal,
    this.totalExpenses = 0,
    this.cashExpenses = 0,
    this.expectedCash,
    this.closingCashCounted,
    this.overShort,
    this.notes,
    required this.status,
  });

  bool get isOpen => status == 'OPEN';

  Duration get duration {
    final end = closedAt ?? DateTime.now();
    return end.difference(openedAt);
  }

  factory ShiftReport.fromJson(Map<String, dynamic> json) {
    return ShiftReport(
      id: json['id'],
      cashierId: json['cashier_id'],
      cashierName: json['cashier_name'],
      role: json['role'],
      openedAt: DateTime.parse(json['opened_at']),
      closedAt: json['closed_at'] != null
          ? DateTime.tryParse(json['closed_at'])
          : null,
      openingFloat: (json['opening_float'] as num?)?.toDouble() ?? 0,
      totalSales: (json['total_sales'] as num?)?.toDouble() ?? 0,
      totalCashSales: (json['total_cash_sales'] as num?)?.toDouble() ?? 0,
      totalMpesaSales: (json['total_mpesa_sales'] as num?)?.toDouble() ?? 0,
      totalCardSales: (json['total_card_sales'] as num?)?.toDouble() ?? 0,
      totalOtherSales: (json['total_other_sales'] as num?)?.toDouble() ?? 0,
      totalVat: (json['total_vat'] as num?)?.toDouble() ?? 0,
      totalDiscount: (json['total_discount'] as num?)?.toDouble() ?? 0,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      refundsTotal: (json['refunds_total'] as num?)?.toDouble() ?? 0,
      totalExpenses: (json['total_expenses'] as num?)?.toDouble() ?? 0,
      cashExpenses: (json['cash_expenses'] as num?)?.toDouble() ?? 0,
      expectedCash: (json['expected_cash'] as num?)?.toDouble(),
      closingCashCounted: (json['closing_cash_counted'] as num?)?.toDouble(),
      overShort: (json['over_short'] as num?)?.toDouble(),
      notes: json['notes'],
      status: json['status'] ?? 'OPEN',
    );
  }
}
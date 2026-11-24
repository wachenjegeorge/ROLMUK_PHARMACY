import 'shift_report.dart';

class RoleShiftSummary {
  final String role;
  final int shiftCount;
  final double totalSales;
  final double totalExpenses;
  final double totalExpectedCash;
  final double totalOverShort;

  RoleShiftSummary({
    required this.role,
    required this.shiftCount,
    required this.totalSales,
    required this.totalExpenses,
    required this.totalExpectedCash,
    required this.totalOverShort,
  });

  factory RoleShiftSummary.fromJson(Map<String, dynamic> j) {
    return RoleShiftSummary(
      role: j['role'] ?? 'unknown',
      shiftCount: (j['shift_count'] as num?)?.toInt() ?? 0,
      totalSales: (j['total_sales'] as num?)?.toDouble() ?? 0,
      totalExpenses: (j['total_expenses'] as num?)?.toDouble() ?? 0,
      totalExpectedCash: (j['total_expected_cash'] as num?)?.toDouble() ?? 0,
      totalOverShort: (j['total_over_short'] as num?)?.toDouble() ?? 0,
    );
  }
}

class OpenShiftSummary {
  final int id;
  final String? cashierName;
  final String? role;
  final DateTime openedAt;
  final double totalSales;
  final double totalExpenses;
  final double expectedCash;

  OpenShiftSummary({
    required this.id,
    this.cashierName,
    this.role,
    required this.openedAt,
    required this.totalSales,
    required this.totalExpenses,
    required this.expectedCash,
  });

  factory OpenShiftSummary.fromJson(Map<String, dynamic> j) {
    return OpenShiftSummary(
      id: j['id'],
      cashierName: j['cashier_name'],
      role: j['role'],
      openedAt: DateTime.parse(j['opened_at']),
      totalSales: (j['total_sales'] as num?)?.toDouble() ?? 0,
      totalExpenses: (j['total_expenses'] as num?)?.toDouble() ?? 0,
      expectedCash: (j['expected_cash'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SupervisorOverview {
  final String date;
  final int totalShiftsToday;
  final double totalSalesToday;
  final double totalExpensesToday;
  final List<RoleShiftSummary> byRole;
  final List<OpenShiftSummary> openShifts;
  final List<ShiftReport> recentClosed;

  SupervisorOverview({
    required this.date,
    required this.totalShiftsToday,
    required this.totalSalesToday,
    required this.totalExpensesToday,
    required this.byRole,
    required this.openShifts,
    required this.recentClosed,
  });

  factory SupervisorOverview.fromJson(Map<String, dynamic> j) {
    return SupervisorOverview(
      date: j['date'],
      totalShiftsToday: (j['total_shifts_today'] as num?)?.toInt() ?? 0,
      totalSalesToday: (j['total_sales_today'] as num?)?.toDouble() ?? 0,
      totalExpensesToday:
          (j['total_expenses_today'] as num?)?.toDouble() ?? 0,
      byRole: ((j['by_role'] as List?) ?? [])
          .map((e) => RoleShiftSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
      openShifts: ((j['open_shifts'] as List?) ?? [])
          .map((e) => OpenShiftSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentClosed: ((j['recent_closed'] as List?) ?? [])
          .map((e) => ShiftReport.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/supervisor_overview.dart';
import '../models/shift_report.dart';
import '../theme.dart';
import 'z_report_screen.dart';

class SupervisorDashboardScreen extends StatefulWidget {
  @override
  _SupervisorDashboardScreenState createState() =>
      _SupervisorDashboardScreenState();
}

class _SupervisorDashboardScreenState extends State<SupervisorDashboardScreen> {
  bool _loading = true;
  SupervisorOverview? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await ApiClient.fetchSupervisorOverview();
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load supervisor data: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Color _roleColor(String? role) {
    switch (role) {
      case 'cashier':
        return Colors.blue;
      case 'pharmacist':
        return Colors.teal;
      case 'agrovet':
        return Colors.brown;
      default:
        return Colors.grey;
    }
  }

  IconData _roleIcon(String? role) {
    switch (role) {
      case 'cashier':
        return Icons.point_of_sale;
      case 'pharmacist':
        return Icons.medication;
      case 'agrovet':
        return Icons.eco;
      default:
        return Icons.person;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Supervisor Dashboard'),
        actions: [IconButton(icon: Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _data == null
          ? Center(child: Text('No data'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.all(12),
                children: [
                  _buildTopStats(_data!),
                  SizedBox(height: 16),
                  Text(
                    'Shifts by Role (Today)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  if (_data!.byRole.isEmpty)
                    _emptyTile('No shifts started today yet')
                  else
                    ..._data!.byRole.map(_buildRoleCard),
                  SizedBox(height: 20),
                  Row(
                    children: [
                      Icon(
                        Icons.play_circle_outline,
                        color: Colors.green.shade700,
                        size: 20,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Currently Open Shifts (${_data!.openShifts.length})',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  if (_data!.openShifts.isEmpty)
                    _emptyTile('No shifts are open right now')
                  else
                    ..._data!.openShifts.map(_buildOpenShiftCard),
                  SizedBox(height: 20),
                  Text(
                    'Recent Closed Shifts',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  if (_data!.recentClosed.isEmpty)
                    _emptyTile('No closed shifts yet')
                  else
                    ..._data!.recentClosed.map(_buildClosedTile),
                ],
              ),
            ),
    );
  }

  Widget _buildTopStats(SupervisorOverview d) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.dashboard, color: AppTheme.primaryColor),
                SizedBox(width: 8),
                Text(
                  'Today — ${DateFormat('dd MMM yyyy').format(DateTime.parse(d.date))}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Divider(height: 20),
            Row(
              children: [
                _statTile(
                  'Shifts',
                  '${d.totalShiftsToday}',
                  Icons.schedule,
                  Colors.blue,
                ),
                _statTile(
                  'Sales',
                  'KSh ${d.totalSalesToday.toStringAsFixed(0)}',
                  Icons.trending_up,
                  AppTheme.primaryColor,
                ),
                _statTile(
                  'Expenses',
                  'KSh ${d.totalExpensesToday.toStringAsFixed(0)}',
                  Icons.money_off,
                  Colors.orange.shade700,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 26),
          SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[700])),
        ],
      ),
    );
  }

  Widget _buildRoleCard(RoleShiftSummary r) {
    final color = _roleColor(r.role);
    return Card(
      margin: EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(_roleIcon(r.role), color: color),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.role.toUpperCase(),
                    style: TextStyle(fontWeight: FontWeight.bold, color: color),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '${r.shiftCount} shift(s) • Sales KSh ${r.totalSales.toStringAsFixed(0)}',
                    style: TextStyle(fontSize: 12),
                  ),
                  if (r.totalExpenses > 0)
                    Text(
                      'Expenses KSh ${r.totalExpenses.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  if (r.totalOverShort.abs() > 0.01)
                    Text(
                      'Net over/short KSh ${r.totalOverShort.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: r.totalOverShort < 0 ? Colors.red : Colors.green,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenShiftCard(OpenShiftSummary s) {
    final color = _roleColor(s.role);
    final elapsed = DateTime.now().difference(s.openedAt);
    final h = elapsed.inHours;
    final m = elapsed.inMinutes.remainder(60);

    return Card(
      color: Colors.green.shade50,
      margin: EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color,
          child: Icon(_roleIcon(s.role), color: Colors.white, size: 20),
        ),
        title: Text(s.cashierName ?? 'Unknown'),
        subtitle: Text(
          '${s.role?.toUpperCase() ?? ""} • Started ${DateFormat("HH:mm").format(s.openedAt)} (${h}h ${m}m ago)\n'
          'Sales: KSh ${s.totalSales.toStringAsFixed(0)}'
          '${s.totalExpenses > 0 ? " • Expenses: KSh ${s.totalExpenses.toStringAsFixed(0)}" : ""}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'KSh ${s.expectedCash.toStringAsFixed(0)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryColor,
              ),
            ),
            Text(
              'in drawer',
              style: TextStyle(fontSize: 10, color: Colors.grey[700]),
            ),
          ],
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ZReportScreen()),
          ).then((_) => _load());
        },
      ),
    );
  }

  Widget _buildClosedTile(ShiftReport s) {
    final overShort = s.overShort ?? 0;
    final color = overShort.abs() < 0.01
        ? Colors.green
        : (overShort < 0 ? Colors.red : Colors.orange);

    return Card(
      margin: EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        dense: true,
        leading: CircleAvatar(
          backgroundColor: _roleColor(s.role).withOpacity(0.15),
          radius: 18,
          child: Icon(_roleIcon(s.role), color: _roleColor(s.role), size: 18),
        ),
        title: Text(
          '${s.cashierName ?? "?"} • Shift #${s.id}',
          style: TextStyle(fontSize: 13),
        ),
        subtitle: Text(
          '${DateFormat("dd MMM HH:mm").format(s.openedAt)} → '
          '${s.closedAt != null ? DateFormat("HH:mm").format(s.closedAt!) : "—"} '
          '• KSh ${s.totalSales.toStringAsFixed(0)}'
          '${s.totalExpenses > 0 ? " • Exp KSh ${s.totalExpenses.toStringAsFixed(0)}" : ""}',
          style: TextStyle(fontSize: 11),
        ),
        trailing: Text(
          overShort.abs() < 0.01
              ? 'OK'
              : '${overShort > 0 ? "+" : ""}${overShort.toStringAsFixed(0)}',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _emptyTile(String msg) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(msg, style: TextStyle(color: Colors.grey)),
      ),
    );
  }
}

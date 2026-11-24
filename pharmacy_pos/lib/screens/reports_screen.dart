import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../theme.dart';

class ReportsScreen extends StatefulWidget {
  @override
  _ReportsScreenState createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _loading = true;
  Map<String, dynamic>? _dailySummary;
  List<Map<String, dynamic>> _lowStock = [];
  List<Map<String, dynamic>> _agentSummary = [];

  @override
  void initState() {
    super.initState();
    _loadAllReports();
  }

  Future<void> _loadAllReports() async {
    setState(() => _loading = true);
    try {
      final daily = await ApiClient.fetchDailySummary();
      final lowStock = await ApiClient.fetchLowStock();
      final agentSummary = await ApiClient.fetchAgentSummary();
      setState(() {
        _dailySummary = daily;
        _lowStock = lowStock;
        _agentSummary = agentSummary;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load reports')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Reports')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAllReports,
              child: ListView(
                padding: EdgeInsets.all(16),
                children: [
                  // Daily summary cards
                  if (_dailySummary != null) ...[
                    _buildSummaryCard(
                      'Today\'s Sales',
                      'Ksh ${(_dailySummary!['total_sales'] as num).toStringAsFixed(2)}',
                      Icons.trending_up,
                      AppTheme.primaryColor,
                    ),
                    _buildSummaryCard(
                      'Transactions',
                      '${_dailySummary!['total_transactions']}',
                      Icons.receipt,
                      Colors.blue,
                    ),
                    _buildSummaryCard(
                      'Visits',
                      '${_dailySummary!['visits_today']}',
                      Icons.people,
                      Colors.orange,
                    ),
                    _buildSummaryCard(
                      'Low Stock Items',
                      '${_dailySummary!['low_stock_count']}',
                      Icons.warning,
                      Colors.red,
                    ),
                  ],
                  SizedBox(height: 20),
                  Text('Low Stock Products', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  if (_lowStock.isEmpty)
                    Text('No low stock items')
                  else
                    ..._lowStock.map((item) => ListTile(
                          leading: Icon(Icons.medication, color: Colors.red),
                          title: Text(item['name']),
                          subtitle: Text('Qty: ${item['quantity']} (reorder at ${item['reorder_level']})'),
                        )),
                  SizedBox(height: 20),
                  Text('Agent Transaction Summary', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  if (_agentSummary.isEmpty)
                    Text('No agent transactions')
                  else
                    ..._agentSummary.map((t) => ListTile(
                          leading: Icon(
                            t['provider'] == 'MPESA' ? Icons.phone_android : Icons.account_balance,
                            color: t['provider'] == 'MPESA' ? Colors.green : Colors.blue,
                          ),
                          title: Text('${t['transaction_type']} - ${t['provider']}'),
                          subtitle: Text('Count: ${t['count']}'),
                          trailing: Text('Ksh ${(t['total_amount'] as num).toStringAsFixed(2)}'),
                        )),
                ],
              ),
            ),
    );
  }

  Widget _buildSummaryCard(String title, String value, IconData icon, Color color) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color, size: 40),
        title: Text(title),
        subtitle: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
    );
  }
}
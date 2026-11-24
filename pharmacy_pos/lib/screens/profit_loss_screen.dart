import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../theme.dart';

class ProfitLossScreen extends StatefulWidget {
  @override
  _ProfitLossScreenState createState() => _ProfitLossScreenState();
}

class _ProfitLossScreenState extends State<ProfitLossScreen> {
  bool _loading = true;
  Map<String, dynamic>? _profitData;
  DateTime? _fromDate;
  DateTime? _toDate;

  @override
  void initState() {
    super.initState();
    _loadProfitLoss();
  }

  Future<void> _loadProfitLoss() async {
    setState(() => _loading = true);
    try {
      final data = await ApiClient.fetchProfitLoss(
        fromDate: _fromDate != null ? DateFormat('yyyy-MM-dd').format(_fromDate!) : null,
        toDate: _toDate != null ? DateFormat('yyyy-MM-dd').format(_toDate!) : null,
      );
      setState(() => _profitData = data);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load profit/loss data')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _fromDate != null && _toDate != null
          ? DateTimeRange(start: _fromDate!, end: _toDate!)
          : null,
    );
    if (picked != null) {
      setState(() {
        _fromDate = picked.start;
        _toDate = picked.end;
      });
      _loadProfitLoss();
    }
  }

  double _d(String key) => (_profitData![key] as num?)?.toDouble() ?? 0.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Profit & Loss')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _profitData == null
              ? Center(child: Text('No data available'))
              : RefreshIndicator(
                  onRefresh: _loadProfitLoss,
                  child: ListView(
                    padding: EdgeInsets.all(16),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ElevatedButton.icon(
                            icon: Icon(Icons.date_range),
                            label: Text('Select Date Range'),
                            onPressed: _selectDateRange,
                          ),
                          if (_fromDate != null && _toDate != null)
                            Text(
                              '${DateFormat('dd/MM/yyyy').format(_fromDate!)} - ${DateFormat('dd/MM/yyyy').format(_toDate!)}',
                              style: TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                      SizedBox(height: 20),
                      Card(
                        child: ListTile(
                          leading: Icon(Icons.trending_up, color: Colors.green),
                          title: Text('Revenue'),
                          trailing: Text(
                            'Ksh ${_d('revenue').toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading: Icon(Icons.trending_down, color: Colors.red),
                          title: Text('Cost of Goods'),
                          trailing: Text(
                            'Ksh ${_d('cost').toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading: Icon(Icons.attach_money, color: AppTheme.primaryColor),
                          title: Text('Gross Profit'),
                          trailing: Text(
                            'Ksh ${_d('gross_profit').toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading: Icon(Icons.money_off, color: Colors.orange),
                          title: Text('Operating Expenses'),
                          trailing: Text(
                            'Ksh ${_d('expenses').toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Card(
                        color: _d('net_profit') >= 0
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        child: ListTile(
                          leading: Icon(
                            Icons.account_balance_wallet,
                            color: AppTheme.primaryColor,
                          ),
                          title: Text(
                            'Net Profit',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          trailing: Text(
                            'Ksh ${_d('net_profit').toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: _d('net_profit') >= 0 ? Colors.green.shade800 : Colors.red.shade800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
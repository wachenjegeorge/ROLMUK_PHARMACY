import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../theme.dart';

class ExpiryAlertsScreen extends StatefulWidget {
  @override
  _ExpiryAlertsScreenState createState() => _ExpiryAlertsScreenState();
}

class _ExpiryAlertsScreenState extends State<ExpiryAlertsScreen> {
  bool _loading = true;
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _batches = [];
  String _filter = 'ALL'; // ALL | EXPIRED | CRITICAL | WARNING | WATCH

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final summary = await ApiClient.fetchExpirySummary();
      final batches = await ApiClient.fetchExpiryAlerts(days: 90);
      setState(() {
        _summary = summary;
        _batches = batches;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load expiry data: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'ALL') return _batches;
    return _batches.where((b) => b['severity'] == _filter).toList();
  }

  Color _severityColor(String severity) {
    switch (severity) {
      case 'EXPIRED':
        return Colors.red.shade700;
      case 'CRITICAL':
        return Colors.orange.shade700;
      case 'WARNING':
        return Colors.amber.shade700;
      case 'WATCH':
        return Colors.blue.shade600;
      default:
        return Colors.grey;
    }
  }

  Color _severityBg(String severity) {
    switch (severity) {
      case 'EXPIRED':
        return Colors.red.shade50;
      case 'CRITICAL':
        return Colors.orange.shade50;
      case 'WARNING':
        return Colors.amber.shade50;
      case 'WATCH':
        return Colors.blue.shade50;
      default:
        return Colors.grey.shade50;
    }
  }

  String _severityLabel(String severity) {
    switch (severity) {
      case 'EXPIRED':
        return 'EXPIRED';
      case 'CRITICAL':
        return '< 30 DAYS';
      case 'WARNING':
        return '30–60 DAYS';
      case 'WATCH':
        return '60–90 DAYS';
      default:
        return severity;
    }
  }

  Future<void> _writeOff(Map<String, dynamic> batch) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Write off batch?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Product: ${batch['product_name']}'),
            Text('Batch: ${batch['batch_number']}'),
            Text('Quantity: ${batch['quantity']}'),
            Text('Value: KSh ${(batch['stock_value'] as num).toStringAsFixed(2)}'),
            SizedBox(height: 12),
            Text(
              'This will remove the stock and log it as an expired write-off.',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Write Off'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ApiClient.stockOut(
        productId: batch['product_id'] as int,
        quantity: batch['quantity'] as int,
        note:
            'EXPIRED WRITE-OFF: batch ${batch['batch_number']} (exp ${batch['expiry_date']})',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Written off ${batch['product_name']}'),
          backgroundColor: Colors.green,
        ),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to write off: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Expiry Alerts'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.all(12),
                children: [
                  if (_summary != null) _buildSummaryCard(),
                  SizedBox(height: 12),
                  _buildFilterChips(),
                  SizedBox(height: 8),
                  if (_filtered.isEmpty)
                    _buildEmptyState()
                  else
                    ..._filtered.map(_buildBatchCard),
                ],
              ),
            ),
    );
  }

  // ------------------------------------------------------------
  // SUMMARY
  // ------------------------------------------------------------
  Widget _buildSummaryCard() {
    final s = _summary!;
    final expired = s['expired'] as Map? ?? {};
    final w30 = s['within_30'] as Map? ?? {};
    final w60 = s['within_60'] as Map? ?? {};
    final w90 = s['within_90'] as Map? ?? {};
    final totalAtRisk = (s['total_at_risk_value'] as num?)?.toDouble() ?? 0;

    return Card(
      elevation: 2,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: Colors.red.shade700, size: 28),
                SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Stock at Risk',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(
                        'Total value: KSh ${totalAtRisk.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(height: 24),
            Row(
              children: [
                _summaryTile(
                  'Expired',
                  expired['count'] ?? 0,
                  expired['value'] ?? 0.0,
                  Colors.red.shade700,
                ),
                _summaryTile(
                  '< 30d',
                  w30['count'] ?? 0,
                  w30['value'] ?? 0.0,
                  Colors.orange.shade700,
                ),
                _summaryTile(
                  '30–60d',
                  w60['count'] ?? 0,
                  w60['value'] ?? 0.0,
                  Colors.amber.shade700,
                ),
                _summaryTile(
                  '60–90d',
                  w90['count'] ?? 0,
                  w90['value'] ?? 0.0,
                  Colors.blue.shade600,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(String label, int count, dynamic value, Color color) {
    final v = (value as num?)?.toDouble() ?? 0;
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Colors.grey[700]),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 2),
          Text(
            'KSh ${v.toStringAsFixed(0)}',
            style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // FILTER CHIPS
  // ------------------------------------------------------------
  Widget _buildFilterChips() {
    final options = [
      {'key': 'ALL', 'label': 'All'},
      {'key': 'EXPIRED', 'label': 'Expired'},
      {'key': 'CRITICAL', 'label': '< 30d'},
      {'key': 'WARNING', 'label': '30–60d'},
      {'key': 'WATCH', 'label': '60–90d'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((o) {
          final selected = _filter == o['key'];
          final color = _severityColor(o['key']!);
          return Padding(
            padding: EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(o['label']!),
              selected: selected,
              selectedColor: color.withOpacity(0.15),
              labelStyle: TextStyle(
                color: selected ? color : Colors.black87,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
              onSelected: (_) => setState(() => _filter = o['key']!),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ------------------------------------------------------------
  // BATCH CARD
  // ------------------------------------------------------------
  Widget _buildBatchCard(Map<String, dynamic> b) {
    final severity = (b['severity'] ?? 'OK').toString();
    final color = _severityColor(severity);
    final bg = _severityBg(severity);
    final days = (b['days_remaining'] as num?)?.toInt() ?? 0;
    final expiry = DateTime.tryParse(b['expiry_date']?.toString() ?? '');
    final value = (b['stock_value'] as num?)?.toDouble() ?? 0;

    final daysLabel = days < 0
        ? '${days.abs()} days ago'
        : days == 0
            ? 'Expires today'
            : 'In $days days';

    return Card(
      color: bg,
      margin: EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _severityLabel(severity),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b['product_name']?.toString() ?? 'Unknown',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  'KSh ${value.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Row(
              children: [
                _infoChip(Icons.inventory_2, 'Batch: ${b['batch_number']}'),
                SizedBox(width: 8),
                _infoChip(Icons.numbers, 'Qty: ${b['quantity']}'),
              ],
            ),
            SizedBox(height: 6),
            Row(
              children: [
                _infoChip(
                  Icons.calendar_today,
                  expiry != null
                      ? DateFormat('dd MMM yyyy').format(expiry)
                      : '-',
                ),
                SizedBox(width: 8),
                _infoChip(
                  Icons.access_time,
                  daysLabel,
                  bold: true,
                  color: color,
                ),
              ],
            ),
            if (b['supplier'] != null) ...[
              SizedBox(height: 6),
              _infoChip(Icons.business, 'Supplier: ${b['supplier']}'),
            ],
            SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: Icon(Icons.delete_outline, size: 18),
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                  ),
                  onPressed: () => _writeOff(b),
                  label: Text(
                    severity == 'EXPIRED' ? 'Write Off' : 'Remove Stock',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String text,
      {bool bold = false, Color? color}) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 14, color: color ?? Colors.grey[700]),
          SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: color ?? Colors.grey[800],
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.check_circle_outline,
                size: 64, color: Colors.green.shade400),
            SizedBox(height: 12),
            Text(
              _filter == 'ALL'
                  ? 'No expiring batches'
                  : 'Nothing in this category',
              style: TextStyle(fontSize: 16, color: Colors.grey[700]),
            ),
            SizedBox(height: 4),
            Text(
              'Your stock is healthy.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
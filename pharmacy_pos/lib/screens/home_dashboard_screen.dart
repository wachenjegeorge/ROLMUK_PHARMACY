import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme.dart';
import 'expiry_alerts_screen.dart';
import 'carts_screen.dart';
import 'z_report_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  final String role;
  const HomeDashboardScreen({Key? key, required this.role}) : super(key: key);

  @override
  _HomeDashboardScreenState createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  bool _loading = true;
  Map<String, dynamic>? _dailySummary;
  List<Map<String, dynamic>> _lowStock = [];
  List<Map<String, dynamic>> _agentSummary = [];
  int _pendingCartCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _loading = true);
    try {
      final daily = await ApiClient.fetchDailySummary();
      List<Map<String, dynamic>> lowStock = [];
      List<Map<String, dynamic>> agentSummary = [];
      int pendingCarts = 0;

      if (widget.role == 'admin' ||
          widget.role == 'pharmacist' ||
          widget.role == 'agrovet') {
        try {
          lowStock = await ApiClient.fetchLowStock();
        } catch (_) {}
      }
      if (widget.role == 'cashier' || widget.role == 'admin') {
        try {
          agentSummary = await ApiClient.fetchAgentSummary();
        } catch (_) {}
      }
      if (widget.role == 'cashier' ||
          widget.role == 'pharmacist' ||
          widget.role == 'agrovet') {
        try {
          final carts = await ApiClient.fetchPendingCarts();
          pendingCarts = carts.length;
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _dailySummary = daily;
        _lowStock = lowStock;
        _agentSummary = agentSummary;
        _pendingCartCount = pendingCarts;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load dashboard data')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Dashboard'),
        actions: [
          IconButton(
              icon: Icon(Icons.refresh), onPressed: _loadDashboardData),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _dailySummary == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Could not load data'),
                      SizedBox(height: 8),
                      ElevatedButton(
                          onPressed: _loadDashboardData, child: Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDashboardData,
                  child: ListView(
                    padding: EdgeInsets.all(16),
                    children: [
                      // Cashier gets the pending-carts hero
                      if (widget.role == 'cashier') _buildCashierHero(),
                      _buildExpiryBanner(),
                      SizedBox(height: 8),
                      _buildSummaryGrid(),
                      SizedBox(height: 20),
                      // Cashier: shift shortcut
                      if (widget.role == 'cashier') ...[
                        _buildShiftShortcut(),
                        SizedBox(height: 20),
                      ],
                      // Pharmacist/agrovet: low stock
                      if ((widget.role == 'pharmacist' ||
                              widget.role == 'agrovet') &&
                          _lowStock.isNotEmpty) ...[
                        Text('Low Stock — Reorder Now',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        ..._lowStock.take(5).map((item) => ListTile(
                              dense: true,
                              leading: Icon(Icons.warning,
                                  color: Colors.red, size: 20),
                              title: Text(item['name']?.toString() ?? '',
                                  style: TextStyle(fontSize: 13)),
                              subtitle: Text(
                                  'Qty: ${item['quantity']} (reorder at ${item['reorder_level']})',
                                  style: TextStyle(fontSize: 11)),
                            )),
                        SizedBox(height: 20),
                      ],
                      // Cashier: agent summary
                      if ((widget.role == 'cashier') &&
                          _agentSummary.isNotEmpty) ...[
                        Text('Agent Transactions Today',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        ..._agentSummary.map((t) => ListTile(
                              dense: true,
                              leading: Icon(
                                t['provider'] == 'MPESA'
                                    ? Icons.phone_android
                                    : Icons.account_balance,
                                color: t['provider'] == 'MPESA'
                                    ? Colors.green
                                    : Colors.blue,
                                size: 20,
                              ),
                              title: Text(
                                  '${t['transaction_type']} — ${t['provider']}',
                                  style: TextStyle(fontSize: 13)),
                              subtitle: Text('Count: ${t['count']}',
                                  style: TextStyle(fontSize: 11)),
                              trailing: Text(
                                  'Ksh ${(t['total_amount'] as num).toStringAsFixed(0)}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                            )),
                      ],
                    ],
                  ),
                ),
    );
  }

  // ============================================================
  // CASHIER HERO — pending carts
  // ============================================================
  Widget _buildCashierHero() {
    final hasCarts = _pendingCartCount > 0;
    final color = hasCarts ? AppTheme.primaryColor : Colors.grey.shade400;

    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Material(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CartsScreen()),
            ).then((_) => _loadDashboardData());
          },
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Row(
              children: [
                Icon(Icons.shopping_cart, color: color, size: 40),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasCarts
                            ? '$_pendingCartCount cart(s) waiting'
                            : 'No carts waiting',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: color,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        hasCarts
                            ? 'Tap to review, take payment & print receipt'
                            : 'New prepared carts will appear here',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 16, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShiftShortcut() {
    return Card(
      child: ListTile(
        leading: Icon(Icons.schedule, color: AppTheme.primaryColor),
        title: Text('My Shift',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text('Start, track expenses, or close & see Z-report',
            style: TextStyle(fontSize: 12)),
        trailing: Icon(Icons.arrow_forward_ios, size: 14),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ZReportScreen()),
          ).then((_) => _loadDashboardData());
        },
      ),
    );
  }

  Widget _buildExpiryBanner() {
    final s = _dailySummary!;
    final expiredCount = (s['expired_count'] as num?)?.toInt() ?? 0;
    final expiringCount = (s['expiring_soon_count'] as num?)?.toInt() ?? 0;
    if (expiredCount == 0 && expiringCount == 0) return SizedBox.shrink();

    final isCritical = expiredCount > 0;
    final color = isCritical ? Colors.red.shade700 : Colors.orange.shade700;
    final bgColor = isCritical ? Colors.red.shade50 : Colors.orange.shade50;

    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ExpiryAlertsScreen()))
                .then((_) => _loadDashboardData());
          },
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: color, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isCritical ? 'Expired Stock' : 'Expiring Soon',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: color,
                            fontSize: 13),
                      ),
                      Text(
                        [
                          if (expiredCount > 0) '$expiredCount expired',
                          if (expiringCount > 0)
                            '$expiringCount within 30 days',
                        ].join(' • '),
                        style:
                            TextStyle(fontSize: 11, color: Colors.grey[800]),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 14, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryGrid() {
    final s = _dailySummary!;
    final expiringCount = (s['expiring_soon_count'] as num?)?.toInt() ?? 0;
    final expiredCount = (s['expired_count'] as num?)?.toInt() ?? 0;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.5,
      children: [
        _buildSummaryCard(
          title: 'Today\'s Sales',
          value: 'Ksh ${(s['total_sales'] as num).toStringAsFixed(0)}',
          icon: Icons.trending_up,
          color: AppTheme.primaryColor,
        ),
        _buildSummaryCard(
          title: 'Transactions',
          value: '${s['total_transactions']}',
          icon: Icons.receipt,
          color: Colors.blue,
        ),
        _buildSummaryCard(
          title: 'Visits',
          value: '${s['visits_today']}',
          icon: Icons.people,
          color: Colors.orange,
        ),
        _buildSummaryCard(
          title: 'Low Stock',
          value: '${s['low_stock_count']}',
          icon: Icons.warning,
          color: Colors.red,
        ),
        _buildSummaryCard(
          title: 'Expiring (30d)',
          value: '$expiringCount',
          icon: Icons.hourglass_bottom,
          color: Colors.orange.shade700,
          onTap: () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ExpiryAlertsScreen()))
                .then((_) => _loadDashboardData());
          },
        ),
        _buildSummaryCard(
          title: 'Expired',
          value: '$expiredCount',
          icon: Icons.dangerous,
          color: Colors.red.shade700,
          onTap: () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ExpiryAlertsScreen()))
                .then((_) => _loadDashboardData());
          },
        ),
      ],
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
              SizedBox(height: 4),
              Text(title,
                  style:
                      TextStyle(fontSize: 11, color: Colors.grey[700])),
              Text(
                value,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
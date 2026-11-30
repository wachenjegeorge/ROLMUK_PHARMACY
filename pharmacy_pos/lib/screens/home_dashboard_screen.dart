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
      int pendingCarts = 0;

      if (widget.role == 'admin' || widget.role == 'pharmacist' || widget.role == 'agrovet') {
        try { lowStock = await ApiClient.fetchLowStock(); } catch (_) {}
      }
      if (widget.role == 'cashier' || widget.role == 'pharmacist' || widget.role == 'agrovet') {
        try {
          final carts = await ApiClient.fetchPendingCarts();
          pendingCarts = carts.length;
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _dailySummary = daily;
        _lowStock = lowStock;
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
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_dailySummary == null) return Center(child: Text('Could not load data', style: TextStyle(color: AppTheme.textSecondary)));

    return RefreshIndicator(
      color: AppTheme.primary,
      onRefresh: _loadDashboardData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppTheme.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Cashier Pending Carts Hero Banner
            if (widget.role == 'cashier' || widget.role == 'pharmacist' || widget.role == 'agrovet')
              _buildCartsHero(),
            
            // 2. Expiry Alert Banner
            _buildExpiryBanner(),
            
            const SizedBox(height: AppTheme.s16),
            
            // 3. Modern Stats Grid
            const Text('Overview', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
            const SizedBox(height: AppTheme.s12),
            LayoutBuilder(
              builder: (context, constraints) {
                // Responsive Grid for PC vs Mobile
                final crossAxisCount = constraints.maxWidth > 900 ? 4 : (constraints.maxWidth > 600 ? 3 : 2);
                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: AppTheme.s12,
                  mainAxisSpacing: AppTheme.s12,
                  childAspectRatio: 1.3,
                  children: [
                    _buildAnimatedStatCard('Today\'s Sales', (_dailySummary!['total_sales'] as num).toDouble(), Icons.trending_up_rounded, AppTheme.primary, isCurrency: true),
                    _buildAnimatedStatCard('Transactions', (_dailySummary!['total_transactions'] as num).toDouble(), Icons.receipt_long_rounded, AppTheme.info),
                    _buildAnimatedStatCard('Visits', (_dailySummary!['visits_today'] as num).toDouble(), Icons.people_alt_rounded, AppTheme.secondary),
                    _buildAnimatedStatCard('Low Stock', (_dailySummary!['low_stock_count'] as num).toDouble(), Icons.warning_rounded, AppTheme.danger),
                  ],
                );
              },
            ),

            const SizedBox(height: AppTheme.s24),

            // 4. Low Stock List (Pharmacist/Admin)
            if ((widget.role == 'admin' || widget.role == 'pharmacist' || widget.role == 'agrovet') && _lowStock.isNotEmpty) ...[
              const Text('Critical Stock', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
              const SizedBox(height: AppTheme.s12),
              ..._lowStock.take(5).map((item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.medication_rounded, color: AppTheme.danger),
                  title: Text(item['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Remaining: ${item['quantity']} (Reorder at ${item['reorder_level']})', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: AppTheme.danger.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Text('LOW', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
              )),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // Animated Carts Banner
  Widget _buildCartsHero() {
    final hasCarts = _pendingCartCount > 0;
    final color = hasCarts ? AppTheme.primary : AppTheme.textSecondary;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          gradient: hasCarts ? const LinearGradient(colors: [AppTheme.primary, AppTheme.primaryLight], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
          color: hasCarts ? null : Colors.white,
          borderRadius: BorderRadius.circular(AppTheme.rLg),
          boxShadow: hasCarts ? [BoxShadow(color: AppTheme.primary.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))] : [],
          border: hasCarts ? null : Border.all(color: const Color(0xFFE2E8F0), width: 2),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.rLg),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CartsScreen())).then((_) => _loadDashboardData()),
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.s24),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppTheme.s16),
                    decoration: BoxDecoration(color: hasCarts ? Colors.white.withOpacity(0.2) : AppTheme.bg, shape: BoxShape.circle),
                    child: Icon(Icons.shopping_cart_rounded, color: hasCarts ? Colors.white : color, size: 32),
                  ),
                  const SizedBox(width: AppTheme.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasCarts ? '$_pendingCartCount cart(s) waiting' : 'No pending carts',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: hasCarts ? Colors.white : AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasCarts ? 'Tap to process and collect payment.' : 'New prepared carts will appear here.',
                          style: TextStyle(fontSize: 13, color: hasCarts ? Colors.white70 : AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (hasCarts) const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpiryBanner() {
    final s = _dailySummary!;
    final expiredCount = (s['expired_count'] as num?)?.toInt() ?? 0;
    final expiringCount = (s['expiring_soon_count'] as num?)?.toInt() ?? 0;
    if (expiredCount == 0 && expiringCount == 0) return const SizedBox.shrink();

    final isCritical = expiredCount > 0;
    final color = isCritical ? AppTheme.danger : AppTheme.warning;
    final bgColor = isCritical ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s16),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.rMd),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExpiryAlertsScreen())).then((_) => _loadDashboardData()),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.s16),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: color, size: 28),
                const SizedBox(width: AppTheme.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isCritical ? 'Expired Stock Detected' : 'Expiring Soon', style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14)),
                      Text(
                        [if (expiredCount > 0) '$expiredCount expired', if (expiringCount > 0) '$expiringCount within 30 days'].join(' • '),
                        style: TextStyle(fontSize: 12, color: color.withOpacity(0.8)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Cute Animated Stat Card
  Widget _buildAnimatedStatCard(String title, double value, IconData icon, Color color, {bool isCurrency = false}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.rLg),
        border: Border.all(color: const Color(0xFFF1F5F9), width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(AppTheme.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 24),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (context, val, child) {
                  String display = isCurrency ? 'KSh ${val.toStringAsFixed(0)}' : val.toInt().toString();
                  return Text(display, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.textPrimary, letterSpacing: -0.5));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
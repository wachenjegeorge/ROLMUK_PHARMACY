import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import 'pos_screen.dart';
import 'agent_transactions_screen.dart';
import 'inventory_screen.dart';
import 'reports_screen.dart';
import 'customers_screen.dart';
import 'home_dashboard_screen.dart';
import 'users_screen.dart';
import 'carts_screen.dart';
import 'drug_management_screen.dart';
import 'profile_screen.dart';
import 'sales_history_screen.dart';
import 'profit_loss_screen.dart';
import 'suppliers_screen.dart';
import 'purchase_orders_screen.dart';
import 'prescription_upload_screen.dart';
import 'advanced_reports_screen.dart';
import 'returns_screen.dart';
import 'bulk_import_screen.dart';
import 'expiry_alerts_screen.dart';
import 'z_report_screen.dart';
import 'stock_take_screen.dart';
import 'supervisor_dashboard_screen.dart';

class DashboardScreen extends StatefulWidget {
  @override
  _DashboardScreenState createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  int _pendingCartCount = 0;
  Timer? _badgeTimer;

  @override
  void initState() {
    super.initState();
    _startBadgeTimer();
  }

  @override
  void dispose() {
    _badgeTimer?.cancel();
    super.dispose();
  }

  void _startBadgeTimer() {
    _refreshPendingCount();
    _badgeTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshPendingCount(),
    );
  }

  Future<void> _refreshPendingCount() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final role = authService.role ?? '';
    if (role != 'cashier' && role != 'pharmacist' && role != 'agrovet') return;
    try {
      final carts = await ApiClient.fetchPendingCarts();
      if (!mounted) return;
      setState(() => _pendingCartCount = carts.length);
    } catch (_) {
      // silent — badge is a nice-to-have
    }
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final role = authService.role ?? 'cashier';
    final screens = _getScreens(role);

    // Guard: if role changed and index is out of range
    final safeIndex = _selectedIndex < screens.length ? _selectedIndex : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(role == 'admin' ? 'Rolmuk — Supervisor' : 'Rolmuk POS'),
        actions: [
          IconButton(
            icon: Icon(Icons.person),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (ctx) => ProfileScreen()),
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.logout),
            onPressed: () async {
              _badgeTimer?.cancel();
              await authService.logout();
              Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: Icon(Icons.menu),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
      ),
      drawer: _buildDrawer(context, role),
      body: screens[safeIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.primaryColor,
        unselectedItemColor: Colors.grey[700],
        selectedLabelStyle: TextStyle(fontWeight: FontWeight.bold),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.normal),
        backgroundColor: Colors.white,
        elevation: 8,
        items: _getNavItems(role),
      ),
    );
  }

  // ============================================================
  // DRAWER
  // ============================================================
  Drawer _buildDrawer(BuildContext context, String role) {
    final isAdmin = role == 'admin';
    final canManageStock = role == 'admin' || role == 'pharmacist' || role == 'agrovet';
    final canProcessReturns = role == 'admin' || role == 'pharmacist' || role == 'cashier';

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(color: AppTheme.primaryColor),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(
                  isAdmin ? Icons.supervisor_account : Icons.local_pharmacy,
                  size: 40,
                  color: Colors.white,
                ),
                SizedBox(height: 8),
                Text(
                  isAdmin ? 'Supervisor' : 'Rolmuk Pharmacy POS',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
                Text(role.toUpperCase(),
                    style: TextStyle(color: Colors.white70)),
              ],
            ),
          ),

          // ===== SHIFT (all non-admin roles) =====
          ListTile(
            leading: Icon(
              isAdmin ? Icons.dashboard_customize : Icons.receipt_long,
              color: AppTheme.primaryColor,
            ),
            title: Text(isAdmin ? 'Shift Monitor' : 'Z-Report / Shift'),
            subtitle: Text(
              isAdmin
                  ? 'Live shifts across all staff'
                  : 'Start, track & close your shift',
            ),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => isAdmin
                      ? SupervisorDashboardScreen()
                      : ZReportScreen(),
                ),
              ).then((_) => _refreshPendingCount());
            },
          ),

          // ===== EXPIRY (admin, pharmacist, agrovet, cashier — useful for all) =====
          ListTile(
            leading: Icon(Icons.warning_amber_rounded,
                color: Colors.red.shade700),
            title: Text('Expiry Alerts'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => ExpiryAlertsScreen()));
            },
          ),

          // ===== STOCK TAKE (admin, pharmacist, agrovet) =====
          if (canManageStock)
            ListTile(
              leading: Icon(Icons.fact_check_outlined,
                  color: Colors.blue.shade700),
              title: Text('Stock Take'),
              subtitle: Text('Physical count & reconciliation'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => StockTakeScreen()));
              },
            ),
          Divider(height: 1),

          // ===== SUPPLIER / PROCUREMENT (admin, pharmacist, agrovet) =====
          if (canManageStock) ...[
            ListTile(
              leading: Icon(Icons.business),
              title: Text('Suppliers'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => SuppliersScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.shopping_cart),
              title: Text('Purchase Orders'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => PurchaseOrdersScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.upload_file),
              title: Text('Upload Prescriptions'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PrescriptionUploadScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.table_chart),
              title: Text('Bulk Drug Import'),
              subtitle: Text('Add multiple drugs from supplier invoice'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => BulkImportScreen()));
              },
            ),
            Divider(height: 1),
          ],

          // ===== RETURNS (admin, pharmacist, cashier) =====
          if (canProcessReturns)
            ListTile(
              leading: Icon(Icons.assignment_return),
              title: Text('Returns & Refunds'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => ReturnsScreen()));
              },
            ),

          // ===== REPORTS: P&L + Sales History (admin, pharmacist) =====
          if (role == 'admin' || role == 'pharmacist') ...[
            ListTile(
              leading: Icon(Icons.history),
              title: Text('Sales History'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => SalesHistoryScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.attach_money),
              title: Text('Profit & Loss'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => ProfitLossScreen()));
              },
            ),
          ],

          // ===== ADVANCED REPORTS (admin only) =====
          if (isAdmin) ...[
            ListTile(
              leading: Icon(Icons.insights),
              title: Text('Advanced Reports'),
              subtitle: Text('Top sellers, dead stock, valuation'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => AdvancedReportsScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.shopping_bag_outlined),
              title: Text('All Pending Carts'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => CartsScreen()));
              },
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // SCREENS — 5 max per role
  // ============================================================
  List<Widget> _getScreens(String role) {
    switch (role) {
      case 'admin':
        return [
          SupervisorDashboardScreen(),
          InventoryScreen(),
          ReportsScreen(),
          UsersScreen(),
          DrugManagementScreen(),
        ];
      case 'pharmacist':
        return [
          HomeDashboardScreen(role: role),
          InventoryScreen(category: 'Drug'),
          PosScreen(category: 'Drug', saveAsCart: true),
          CartsScreen(),
          CustomersScreen(),
        ];
      case 'agrovet':
        return [
          HomeDashboardScreen(role: role),
          InventoryScreen(category: 'Agrovet'),
          PosScreen(category: 'Agrovet', saveAsCart: true),
          CartsScreen(),
          CustomersScreen(),
        ];
      case 'cashier':
      default:
        return [
          HomeDashboardScreen(role: role),
          CartsScreen(), // PRIMARY work surface
          PosScreen(), // OTC / Direct Sale
          AgentTransactionsScreen(),
          SalesHistoryScreen(),
        ];
    }
  }

  List<BottomNavigationBarItem> _getNavItems(String role) {
    switch (role) {
      case 'admin':
        return const [
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_customize), label: 'Supervisor'),
          BottomNavigationBarItem(
              icon: Icon(Icons.inventory), label: 'Inventory'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt), label: 'Reports'),
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Users'),
          BottomNavigationBarItem(
              icon: Icon(Icons.medication), label: 'Drugs'),
        ];
      case 'pharmacist':
      case 'agrovet':
        return [
          const BottomNavigationBarItem(
              icon: Icon(Icons.dashboard), label: 'Home'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.inventory), label: 'Inventory'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.assignment_add), label: 'Prepare'),
          BottomNavigationBarItem(
            icon: _buildCartIcon(),
            label: 'Carts',
          ),
          const BottomNavigationBarItem(
              icon: Icon(Icons.people), label: 'Customers'),
        ];
      case 'cashier':
      default:
        return [
          const BottomNavigationBarItem(
              icon: Icon(Icons.dashboard), label: 'Home'),
          BottomNavigationBarItem(
            icon: _buildCartIcon(),
            label: 'Carts',
          ),
          const BottomNavigationBarItem(
              icon: Icon(Icons.point_of_sale), label: 'OTC Sale'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.account_balance), label: 'Agent'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.history), label: 'History'),
        ];
    }
  }

  Widget _buildCartIcon() {
    if (_pendingCartCount > 0) {
      return Badge(
        label: Text('$_pendingCartCount',
            style: TextStyle(color: Colors.white, fontSize: 10)),
        backgroundColor: Colors.red,
        child: Icon(Icons.shopping_cart),
      );
    }
    return Icon(Icons.shopping_cart);
  }
}
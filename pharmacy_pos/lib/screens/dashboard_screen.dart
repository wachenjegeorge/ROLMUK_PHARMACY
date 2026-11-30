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
    _badgeTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refreshPendingCount());
  }

  Future<void> _refreshPendingCount() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final role = authService.role ?? '';
    if (role != 'cashier' && role != 'pharmacist' && role != 'agrovet') return;
    try {
      final carts = await ApiClient.fetchPendingCarts();
      if (!mounted) return;
      setState(() => _pendingCartCount = carts.length);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final role = authService.role ?? 'cashier';
    final screens = _getScreens(role);
    final navItems = _getNavItems(role);
    
    final safeIndex = _selectedIndex < screens.length ? _selectedIndex : 0;
    final isDesktop = MediaQuery.of(context).size.width > 850;

    // Responsive Layout
    return Scaffold(
      drawer: !isDesktop ? _buildMobileDrawer(context, role) : null,
      appBar: AppBar(
        title: Text(_getScreenTitle(role, safeIndex)),
        leading: !isDesktop ? Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ) : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Logout',
            onPressed: () async {
              _badgeTimer?.cancel();
              await authService.logout();
              if (mounted) Navigator.pushReplacementNamed(context, '/login');
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: isDesktop
          ? Row(
              children: [
                // Desktop Navigation Rail
                NavigationRail(
                  selectedIndex: safeIndex,
                  onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                  backgroundColor: Colors.white,
                  extended: MediaQuery.of(context).size.width > 1200,
                  leading: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Icon(Icons.local_pharmacy_rounded, color: AppTheme.primary, size: 32),
                  ),
                  labelType: MediaQuery.of(context).size.width > 1200 
                      ? NavigationRailLabelType.none 
                      : NavigationRailLabelType.all,
                  destinations: navItems.map((item) => NavigationRailDestination(
                    icon: item.icon,
                    selectedIcon: IconTheme(
                      data: const IconThemeData(color: AppTheme.primary),
                      child: item.icon,
                    ),
                    label: Text(item.label?? ""),
                  )).toList(),
                ),
                const VerticalDivider(thickness: 1, width: 1, color: Color(0xFFF1F5F9)),
                // Desktop Main Content
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: KeyedSubtree(
                      key: ValueKey<int>(safeIndex),
                      child: screens[safeIndex],
                    ),
                  ),
                ),
              ],
            )
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: KeyedSubtree(
                key: ValueKey<int>(safeIndex),
                child: screens[safeIndex],
              ),
            ),
      // Mobile Bottom Navigation
      bottomNavigationBar: !isDesktop
          ? Container(
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 20, offset: const Offset(0, -5)),
                ],
              ),
              child: SafeArea(
                child: BottomNavigationBar(
                  currentIndex: safeIndex,
                  onTap: (index) => setState(() => _selectedIndex = index),
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: AppTheme.primary,
                  unselectedItemColor: AppTheme.textSecondary,
                  showSelectedLabels: true,
                  showUnselectedLabels: true,
                  selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 11),
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  items: navItems,
                ),
              ),
            )
          : null,
    );
  }

  String _getScreenTitle(String role, int index) {
    if (role == 'admin') {
      const titles = ['Supervisor', 'Inventory', 'Reports', 'Users', 'Drugs'];
      return titles[index];
    } else if (role == 'cashier') {
      const titles = ['Home', 'Pending Carts', 'OTC Sale', 'Agent', 'History'];
      return titles[index];
    } else {
      const titles = ['Home', 'Inventory', 'Prepare Cart', 'Pending Carts', 'Customers'];
      return titles[index];
    }
  }

  Drawer _buildMobileDrawer(BuildContext context, String role) {
    final isAdmin = role == 'admin';
    final canManageStock = role == 'admin' || role == 'pharmacist' || role == 'agrovet';
    final canProcessReturns = role == 'admin' || role == 'pharmacist' || role == 'cashier';

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: AppTheme.primary),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(isAdmin ? Icons.supervisor_account_rounded : Icons.local_pharmacy_rounded, size: 48, color: Colors.white),
                const SizedBox(height: 8),
                Text(isAdmin ? 'Supervisor' : 'Rolmuk Pharmacy POS', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                Text(role.toUpperCase(), style: TextStyle(color: Colors.white.withOpacity(0.8))),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_customize_rounded, color: AppTheme.primary),
            title: const Text('Shift Monitor / Z-Report'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => isAdmin ? SupervisorDashboardScreen() : ZReportScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
            title: const Text('Expiry Alerts'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => ExpiryAlertsScreen()));
            },
          ),
          if (canManageStock) ...[
            ListTile(
              leading: const Icon(Icons.fact_check_outlined, color: AppTheme.info),
              title: const Text('Stock Take'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => StockTakeScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.business_rounded),
              title: const Text('Suppliers'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => SuppliersScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.shopping_cart_rounded),
              title: const Text('Purchase Orders'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseOrdersScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_rounded),
              title: const Text('Bulk Import'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => BulkImportScreen()));
              },
            ),
          ],
          if (canProcessReturns)
            ListTile(
              leading: const Icon(Icons.assignment_return_rounded),
              title: const Text('Returns & Refunds'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => ReturnsScreen()));
              },
            ),
          if (role == 'admin' || role == 'pharmacist') ...[
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('Sales History'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => SalesHistoryScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_money_rounded),
              title: const Text('Profit & Loss'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => ProfitLossScreen()));
              },
            ),
          ],
          if (isAdmin) ...[
            ListTile(
              leading: const Icon(Icons.insights_rounded),
              title: const Text('Advanced Reports'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => AdvancedReportsScreen()));
              },
            ),
          ],
        ],
      ),
    );
  }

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
          CartsScreen(),
          PosScreen(),
          AgentTransactionsScreen(),
          SalesHistoryScreen(),
        ];
    }
  }

  List<BottomNavigationBarItem> _getNavItems(String role) {
    switch (role) {
      case 'admin':
        return const [
          BottomNavigationBarItem(icon: Icon(Icons.space_dashboard_rounded), label: 'Supervisor'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory_2_rounded), label: 'Inventory'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long_rounded), label: 'Reports'),
          BottomNavigationBarItem(icon: Icon(Icons.people_rounded), label: 'Users'),
          BottomNavigationBarItem(icon: Icon(Icons.medication_rounded), label: 'Drugs'),
        ];
      case 'pharmacist':
      case 'agrovet':
        return [
          const BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Home'),
          const BottomNavigationBarItem(icon: Icon(Icons.inventory_2_rounded), label: 'Inventory'),
          const BottomNavigationBarItem(icon: Icon(Icons.edit_note_rounded), label: 'Prepare'),
          BottomNavigationBarItem(icon: _buildCartIcon(), label: 'Carts'),
          const BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded), label: 'Customers'),
        ];
      case 'cashier':
      default:
        return [
          const BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: _buildCartIcon(), label: 'Carts'),
          const BottomNavigationBarItem(icon: Icon(Icons.point_of_sale_rounded), label: 'OTC Sale'),
          const BottomNavigationBarItem(icon: Icon(Icons.account_balance_rounded), label: 'Agent'),
          const BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
        ];
    }
  }

  Widget _buildCartIcon() {
    if (_pendingCartCount > 0) {
      return Badge(
        label: Text('$_pendingCartCount', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.danger,
        child: const Icon(Icons.shopping_cart_rounded),
      );
    }
    return const Icon(Icons.shopping_cart_rounded);
  }
}
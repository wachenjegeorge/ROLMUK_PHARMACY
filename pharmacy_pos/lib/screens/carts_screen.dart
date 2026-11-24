import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/cart.dart';
import '../models/product.dart';
import '../theme.dart';
import '../services/printing_service.dart';

class CartsScreen extends StatefulWidget {
  @override
  _CartsScreenState createState() => _CartsScreenState();
}

class _CartsScreenState extends State<CartsScreen> {
  bool _loading = true;
  List<Cart> _pendingCarts = [];
  Map<int, Product> _productCache = {};
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _loadPendingCarts();
    // Auto-refresh every 20s so cashier sees new carts arrive
    _autoRefresh = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadPendingCarts(silent: true),
    );
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  Future<void> _loadPendingCarts({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      // Fetch products once, cache them
      if (_productCache.isEmpty) {
        final products = await ApiClient.fetchProducts();
        _productCache = {for (final p in products) p.id: p};
      }
      final carts = await ApiClient.fetchPendingCarts();
      if (!mounted) return;
      setState(() => _pendingCarts = carts);
    } catch (e) {
      if (!mounted || silent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load carts')),
      );
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  double _cartTotal(Cart cart) {
    double sum = 0;
    for (final item in cart.items) {
      final product = _productCache[item.productId];
      if (product != null) sum += product.price * item.quantity;
    }
    return sum;
  }

  Future<void> _askToPrint(int saleId) async {
    final shouldPrint = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Print Receipt?'),
        content: Text('Do you want to print the receipt?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('No')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Yes, Print')),
        ],
      ),
    );
    if (shouldPrint == true) {
      try {
        await PrintingService.printReceipt(saleId);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to print receipt')),
        );
      }
    }
  }

  Future<void> _completeCart(Cart cart) async {
    final total = _cartTotal(cart);
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _PaymentSheet(cart: cart, cartTotal: total),
    );
    if (result == null) return;

    setState(() => _loading = true);
    try {
      final sale = await ApiClient.completeCart(
        cart.id,
        paymentMethod: result['payment_method'] as String,
        discount: result['discount'] as double,
        customerName: result['customer_name'] as String?,
        customerPhone: result['customer_phone'] as String?,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sale completed: ${sale.invoiceNo}'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadPendingCarts(silent: true);
      await _askToPrint(sale.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to complete cart: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Pending Carts'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _loadPendingCarts,
          ),
        ],
      ),
      body: _loading && _pendingCarts.isEmpty
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPendingCarts,
              child: _pendingCarts.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      padding: EdgeInsets.all(8),
                      itemCount: _pendingCarts.length,
                      itemBuilder: (ctx, i) =>
                          _buildCartCard(_pendingCarts[i]),
                    ),
            ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      children: [
        SizedBox(height: 80),
        Icon(Icons.inbox_outlined, size: 72, color: Colors.grey.shade400),
        SizedBox(height: 16),
        Center(
          child: Text(
            'No pending carts',
            style: TextStyle(fontSize: 18, color: Colors.grey[700]),
          ),
        ),
        SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: Text(
            'When a pharmacist prepares a cart, it will appear here for you to confirm, take payment, and print the receipt.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ),
        SizedBox(height: 24),
        Center(
          child: TextButton.icon(
            icon: Icon(Icons.refresh),
            label: Text('Refresh now'),
            onPressed: _loadPendingCarts,
          ),
        ),
      ],
    );
  }

  Widget _buildCartCard(Cart cart) {
    final total = _cartTotal(cart);
    final itemCount =
        cart.items.fold<int>(0, (sum, item) => sum + item.quantity);

    return Card(
      margin: EdgeInsets.symmetric(vertical: 6),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor,
          child: Icon(Icons.shopping_cart, color: Colors.white, size: 20),
        ),
        title: Text(
          'Cart #${cart.id}',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 2),
            Text(
              '$itemCount item(s) • ${DateFormat('HH:mm').format(cart.createdAt)}',
              style: TextStyle(fontSize: 12),
            ),
            SizedBox(height: 2),
            Text(
              'Total: Ksh ${total.toStringAsFixed(2)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryColor,
                fontSize: 14,
              ),
            ),
          ],
        ),
        children: [
          const Divider(height: 1),
          ...cart.items.map((item) {
            final product = _productCache[item.productId];
            final name = product?.name ?? 'Product ${item.productId}';
            final unitPrice = product?.price ?? 0;
            final lineTotal = unitPrice * item.quantity;
            return ListTile(
              dense: true,
              leading: Icon(Icons.medication, size: 18),
              title: Text(name, style: TextStyle(fontSize: 13)),
              subtitle: Text(
                'Ksh ${unitPrice.toStringAsFixed(2)} × ${item.quantity}',
                style: TextStyle(fontSize: 11),
              ),
              trailing: Text(
                'Ksh ${lineTotal.toStringAsFixed(2)}',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            );
          }),
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Total  Ksh ${total.toStringAsFixed(2)}',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                ElevatedButton.icon(
                  icon: Icon(Icons.payment, size: 18),
                  label: Text('Checkout'),
                  onPressed: () => _completeCart(cart),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PAYMENT SHEET
// ============================================================
class _PaymentSheet extends StatefulWidget {
  final Cart cart;
  final double cartTotal;
  const _PaymentSheet({required this.cart, required this.cartTotal});

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  String _paymentMethod = 'Cash';
  final _discountController = TextEditingController(text: '0');
  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();

  double get _discount => double.tryParse(_discountController.text) ?? 0;
  double get _finalTotal => widget.cartTotal - _discount;

  @override
  void dispose() {
    _discountController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.payment, color: AppTheme.primaryColor),
                  SizedBox(width: 8),
                  Text(
                    'Checkout — Cart #${widget.cart.id}',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              SizedBox(height: 16),

              DropdownButtonFormField<String>(
                value: _paymentMethod,
                decoration: InputDecoration(labelText: 'Payment Method'),
                items: ['Cash', 'M-Pesa', 'Card']
                    .map((e) =>
                        DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setState(() => _paymentMethod = v!),
              ),
              SizedBox(height: 12),
              TextField(
                controller: _discountController,
                decoration: InputDecoration(
                  labelText: 'Discount (Ksh)',
                  prefixText: 'Ksh ',
                ),
                keyboardType:
                    TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(height: 12),
              TextField(
                controller: _customerNameController,
                decoration:
                    InputDecoration(labelText: 'Customer Name (optional)'),
              ),
              SizedBox(height: 12),
              TextField(
                controller: _customerPhoneController,
                decoration:
                    InputDecoration(labelText: 'Customer Phone (optional)'),
                keyboardType: TextInputType.phone,
              ),
              SizedBox(height: 20),

              Container(
                padding: EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total to collect',
                        style: TextStyle(fontSize: 14)),
                    Text(
                      'Ksh ${_finalTotal.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text('Cancel'),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      icon: Icon(Icons.check_circle),
                      label: Text('Complete & Print'),
                      onPressed: () {
                        if (_discount < 0 || _discount > widget.cartTotal) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Discount must be between 0 and total')),
                          );
                          return;
                        }
                        Navigator.pop(context, {
                          'payment_method': _paymentMethod,
                          'discount': _discount,
                          'customer_name': _customerNameController
                                  .text.isEmpty
                              ? null
                              : _customerNameController.text,
                          'customer_phone': _customerPhoneController
                                  .text.isEmpty
                              ? null
                              : _customerPhoneController.text,
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
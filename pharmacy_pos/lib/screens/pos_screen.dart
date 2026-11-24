import 'package:flutter/material.dart';
import 'package:barcode_scan2/barcode_scan2.dart';
import '../api/api_client.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/cart.dart';
import '../theme.dart';
import '../services/printing_service.dart';

class PosScreen extends StatefulWidget {
  final String? category;
  final bool saveAsCart;
  final String? title;

  const PosScreen({
    Key? key,
    this.category,
    this.saveAsCart = false,
    this.title,
  }) : super(key: key);

  @override
  _PosScreenState createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchController = TextEditingController();
  List<Product> _products = [];
  bool _loading = false;
  final Map<int, int> _cart = {};
  final Map<int, Product> _productMap = {};

  bool get _isCashierOtcMode => !widget.saveAsCart;

  double get _subtotal {
    double sum = 0;
    _cart.forEach((productId, qty) {
      final product = _productMap[productId];
      if (product != null) sum += product.price * qty;
    });
    return sum;
  }

  double get _vat {
    double vat = 0;
    _cart.forEach((productId, qty) {
      final product = _productMap[productId];
      if (product != null && product.vatApplicable) {
        vat += (product.price * qty) * 0.16;
      }
    });
    return vat;
  }

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts({String? search}) async {
    setState(() => _loading = true);
    try {
      final products =
          await ApiClient.fetchProducts(search: search, category: widget.category);
      setState(() {
        _products = products;
        for (var p in products) {
          _productMap[p.id] = p;
        }
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load products')));
    } finally {
      setState(() => _loading = false);
    }
  }

  void _addToCart(Product product) {
    final currentQty = _cart[product.id] ?? 0;
    if (currentQty + 1 > product.quantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Only ${product.quantity} of ${product.name} in stock'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (product.controlled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Controlled drug — ensure pharmacist approval & prescription on file'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
    setState(() {
      _cart[product.id] = currentQty + 1;
      _productMap[product.id] = product;
    });
  }

  void _removeFromCart(int productId) {
    setState(() {
      if (_cart.containsKey(productId)) {
        final current = _cart[productId]!;
        if (current <= 1) {
          _cart.remove(productId);
        } else {
          _cart[productId] = current - 1;
        }
      }
    });
  }

  void _clearCart() => setState(() => _cart.clear());

  Future<void> _scanBarcode() async {
    try {
      final result = await BarcodeScanner.scan();
      if (result.type == ResultType.Barcode && result.rawContent.isNotEmpty) {
        final product =
            await ApiClient.fetchProductByBarcode(result.rawContent);
        if (product != null) {
          _addToCart(product);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Product not found')));
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Scan failed')));
    }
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
              child: Text('Yes')),
        ],
      ),
    );
    if (shouldPrint == true) {
      try {
        await PrintingService.printReceipt(saleId);
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to print receipt')));
      }
    }
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Cart is empty')));
      return;
    }

    if (widget.saveAsCart) {
      final items = _cart.entries
          .map((e) => CartItemCreate(productId: e.key, quantity: e.value))
          .toList();
      setState(() => _loading = true);
      try {
        await ApiClient.createCart(items);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cart sent to cashier for payment'),
            backgroundColor: Colors.green,
          ),
        );
        _clearCart();
        _loadProducts();
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save cart')));
      } finally {
        setState(() => _loading = false);
      }
      return;
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _CheckoutDialog(subtotal: _subtotal, vat: _vat),
    );
    if (result == null) return;

    final List<SaleItem> items = _cart.entries.map((entry) {
      return SaleItem(
        productId: entry.key,
        quantity: entry.value,
      );
    }).toList();

    setState(() => _loading = true);
    try {
      final sale = await ApiClient.createSale(
        items: items,
        paymentMethod: result['payment_method'] as String,
        discount: result['discount'] as double,
        customerName: result['customer_name'] as String?,
        customerPhone: result['customer_phone'] as String?,
      );
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sale completed: ${sale.invoiceNo}')));
      _clearCart();
      _loadProducts();
      await _askToPrint(sale.id);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Checkout failed')));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title ??
        (widget.saveAsCart ? 'Prepare Cart' : 'Point of Sale');

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
              icon: Icon(Icons.qr_code_scanner), onPressed: _scanBarcode),
          IconButton(
              icon: Icon(Icons.refresh),
              onPressed: () => _loadProducts(search: _searchController.text)),
        ],
      ),
      body: Column(
        children: [
          if (_isCashierOtcMode) _buildOtcBanner(),
          Padding(
            padding: EdgeInsets.all(8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search product...',
                prefixIcon: Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadProducts();
                        },
                      ),
              ),
              onChanged: (value) => _loadProducts(search: value),
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator())
                : GridView.builder(
                    padding: EdgeInsets.all(8),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.85,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: _products.length,
                    itemBuilder: (ctx, index) {
                      final product = _products[index];
                      final inCart = _cart[product.id] ?? 0;
                      final stockLeft = product.quantity - inCart;
                      return Card(
                        child: InkWell(
                          onTap: () => _addToCart(product),
                          onLongPress: inCart > 0
                              ? () => _removeFromCart(product.id)
                              : null,
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (product.controlled)
                                  Container(
                                    margin: EdgeInsets.only(bottom: 2),
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade50,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text('CTRL',
                                        style: TextStyle(
                                            color: Colors.red.shade700,
                                            fontSize: 8,
                                            fontWeight: FontWeight.bold)),
                                  ),
                                Text(product.name,
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                SizedBox(height: 4),
                                Text(
                                  'Ksh ${product.price.toStringAsFixed(2)}',
                                  style: TextStyle(
                                      color: AppTheme.primaryColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13),
                                ),
                                Spacer(),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Stock: $stockLeft',
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: stockLeft > 0
                                                ? Colors.grey[700]
                                                : Colors.red)),
                                    if (inCart > 0)
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.secondaryColor,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text('×$inCart',
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_cart.isNotEmpty) _buildCartStrip(),
          _buildTotalBar(),
        ],
      ),
    );
  }

  Widget _buildOtcBanner() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Colors.amber.shade50,
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: Colors.amber.shade900),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'OTC / Direct Sale — for prescription drugs, use the Carts tab (pharmacist-prepared).',
              style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartStrip() {
    return Container(
      height: 42,
      color: Colors.grey.shade100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        children: _cart.entries.map((entry) {
          final product = _productMap[entry.key];
          if (product == null) return SizedBox.shrink();
          return Padding(
            padding: EdgeInsets.only(right: 6),
            child: Chip(
              label: Text(
                '${product.name} ×${entry.value}',
                style: TextStyle(fontSize: 11),
              ),
              onDeleted: () => _removeFromCart(product.id),
              deleteIcon: Icon(Icons.close, size: 14),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTotalBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(blurRadius: 5, color: Colors.black26)],
      ),
      padding: EdgeInsets.all(10),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Subtotal: Ksh ${_subtotal.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 12)),
                Text('VAT: Ksh ${_vat.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 12)),
              ],
            ),
            SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total: Ksh ${(_subtotal + _vat).toStringAsFixed(2)}',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                ElevatedButton.icon(
                  icon: Icon(widget.saveAsCart ? Icons.send : Icons.payment),
                  label: Text(
                      widget.saveAsCart ? 'Send to Cashier' : 'Checkout'),
                  onPressed: _checkout,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckoutDialog extends StatefulWidget {
  final double subtotal;
  final double vat;
  const _CheckoutDialog({required this.subtotal, required this.vat});
  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<_CheckoutDialog> {
  String _paymentMethod = 'Cash';
  double _discount = 0;
  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();

  @override
  void dispose() {
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.subtotal + widget.vat - _discount;
    return AlertDialog(
      title: Text('Checkout — OTC Sale'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: _paymentMethod,
              decoration: InputDecoration(labelText: 'Payment Method'),
              items: ['Cash', 'M-Pesa', 'Card']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => _paymentMethod = v!),
            ),
            SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(labelText: 'Discount (Ksh)'),
              keyboardType:
                  TextInputType.numberWithOptions(decimal: true),
              onChanged: (value) =>
                  setState(() => _discount = double.tryParse(value) ?? 0),
            ),
            SizedBox(height: 8),
            TextField(
              controller: _customerNameController,
              decoration: InputDecoration(
                  labelText: 'Customer Name (optional)'),
            ),
            SizedBox(height: 8),
            TextField(
              controller: _customerPhoneController,
              decoration: InputDecoration(
                  labelText: 'Customer Phone (optional)'),
              keyboardType: TextInputType.phone,
            ),
            SizedBox(height: 16),
            Text(
              'Total: Ksh ${total.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, {
            'payment_method': _paymentMethod,
            'discount': _discount,
            'customer_name': _customerNameController.text.isEmpty
                ? null
                : _customerNameController.text,
            'customer_phone': _customerPhoneController.text.isEmpty
                ? null
                : _customerPhoneController.text,
          }),
          child: Text('Complete Sale'),
        ),
      ],
    );
  }
}
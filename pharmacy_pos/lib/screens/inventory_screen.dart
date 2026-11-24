import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/product.dart';
import '../theme.dart';
import 'product_form_screen.dart';
import 'supplier_drug_entry_screen.dart';

class InventoryScreen extends StatefulWidget {
  final String? category;
  const InventoryScreen({Key? key, this.category}) : super(key: key);

  @override
  _InventoryScreenState createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _searchController = TextEditingController();
  List<Product> _products = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts({String? search}) async {
    setState(() => _loading = true);
    try {
      final products = await ApiClient.fetchProducts(
          search: search, category: widget.category);
      setState(() => _products = products);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load products')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _showBatches(Product product) async {
    try {
      final batches = await ApiClient.fetchBatches(product.id);
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        builder: (ctx) {
          return ListView(
            padding: EdgeInsets.all(16),
            children: [
              Text('Batches for ${product.name}',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              if (batches.isEmpty)
                Text('No batches recorded')
              else
                ...batches.map((batch) => ListTile(
                      title: Text(batch.batchNumber),
                      subtitle: Text(
                        'Qty: ${batch.quantity} • Expiry: '
                        '${DateFormat('dd/MM/yyyy').format(batch.expiryDate)}'
                        '${batch.supplier != null ? ' • ${batch.supplier}' : ''}',
                      ),
                    )),
            ],
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load batches')),
      );
    }
  }

  Future<void> _showStockDialog(Product product, bool isStockIn) async {
    final qtyController = TextEditingController();
    final priceController = TextEditingController();
    final noteController = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isStockIn ? 'Stock In' : 'Stock Out'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyController,
              decoration: InputDecoration(labelText: 'Quantity'),
              keyboardType: TextInputType.number,
            ),
            if (isStockIn)
              TextField(
                controller: priceController,
                decoration:
                    InputDecoration(labelText: 'Buying Price (optional)'),
                keyboardType:
                    TextInputType.numberWithOptions(decimal: true),
              ),
            if (!isStockIn)
              TextField(
                controller: noteController,
                decoration: InputDecoration(labelText: 'Note (optional)'),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final qty = int.tryParse(qtyController.text);
              if (qty == null || qty <= 0) return;
              Navigator.pop(ctx, {
                'quantity': qty,
                'buying_price': double.tryParse(priceController.text),
                'note': noteController.text.isEmpty
                    ? null
                    : noteController.text,
              });
            },
            child: Text('Submit'),
          ),
        ],
      ),
    );

    if (result == null) return;

    setState(() => _loading = true);
    try {
      if (isStockIn) {
        await ApiClient.stockIn(
          productId: product.id,
          quantity: result['quantity'] as int,
          buyingPrice: result['buying_price'] as double?,
        );
      } else {
        await ApiClient.stockOut(
          productId: product.id,
          quantity: result['quantity'] as int,
          note: result['note'] as String?,
        );
      }
      await _loadProducts(search: _searchController.text);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Stock updated')));
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed to update stock')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _openProductForm({Product? product}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (ctx) => ProductFormScreen(product: product)),
    );
    if (result == true) {
      _loadProducts(search: _searchController.text);
    }
  }

  /// Single entry point for adding new drugs — opens the supplier sheet.
  Future<void> _openSupplierSheet() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SupplierDrugEntryScreen()),
    );
    _loadProducts(search: _searchController.text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
            'Inventory${widget.category != null ? " (${widget.category})" : ""}'),
        actions: [
          IconButton(
            tooltip: 'Add Drugs (from supplier invoice)',
            icon: Icon(Icons.add),
            onPressed: _openSupplierSheet,
          ),
          IconButton(
              icon: Icon(Icons.refresh),
              onPressed: () => _loadProducts(search: _searchController.text)),
        ],
      ),
      body: Column(
        children: [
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
                : ListView.builder(
                    itemCount: _products.length,
                    itemBuilder: (ctx, index) {
                      final product = _products[index];
                      final isLowStock =
                          product.quantity <= product.reorderLevel;
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            product.category == 'Drug'
                                ? Icons.medication
                                : Icons.eco,
                            color: product.category == 'Drug'
                                ? AppTheme.primaryColor
                                : Colors.brown,
                          ),
                          title: Text(product.name),
                          subtitle: Text(
                            '${product.category} • Stock: ${product.quantity}'
                            '${product.supplier != null ? ' • ${product.supplier}' : ''}',
                            style: TextStyle(
                              color:
                                  isLowStock ? Colors.red : Colors.black54,
                              fontWeight: isLowStock
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.list_alt),
                                onPressed: () => _showBatches(product),
                                tooltip: 'Batches',
                              ),
                              IconButton(
                                icon: Icon(Icons.add_circle_outline),
                                onPressed: () =>
                                    _showStockDialog(product, true),
                              ),
                              IconButton(
                                icon: Icon(Icons.remove_circle_outline),
                                onPressed: () =>
                                    _showStockDialog(product, false),
                              ),
                            ],
                          ),
                          onTap: () => _openProductForm(product: product),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
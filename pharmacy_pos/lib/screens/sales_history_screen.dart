import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/sale.dart';
import '../theme.dart';
import '../services/printing_service.dart';

class SalesHistoryScreen extends StatefulWidget {
  @override
  _SalesHistoryScreenState createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  final _searchController = TextEditingController();
  List<Sale> _sales = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales({String? search}) async {
    setState(() => _loading = true);
    try {
      final sales = await ApiClient.fetchSales(search: search);
      setState(() => _sales = sales);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load sales history')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _reprintReceipt(int saleId) async {
    try {
      await PrintingService.printReceipt(saleId);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to print receipt')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sales History'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () => _loadSales(search: _searchController.text),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.all(8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search invoice number...',
                prefixIcon: Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadSales();
                        },
                      ),
              ),
              onChanged: (value) => _loadSales(search: value),
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator())
                : _sales.isEmpty
                    ? Center(child: Text('No sales found'))
                    : ListView.builder(
                        itemCount: _sales.length,
                        itemBuilder: (ctx, index) {
                          final sale = _sales[index];
                          return Card(
                            child: ListTile(
                              leading: Icon(Icons.receipt_long,
                                  color: AppTheme.primaryColor),
                              title: Text(sale.invoiceNo),
                              subtitle: Text(
                                '${DateFormat('dd/MM/yyyy HH:mm').format(sale.date)} • ${sale.paymentMethod} • ${sale.items.length} item(s)',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Ksh ${sale.total.toStringAsFixed(2)}',
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.print),
                                    onPressed: () =>
                                        _reprintReceipt(sale.id),
                                  ),
                                ],
                              ),
                              onTap: () => _showSaleDetails(sale),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // SALE DETAILS DIALOG – with batch traceability
  // ------------------------------------------------------------
  void _showSaleDetails(Sale sale) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.receipt_long, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Expanded(child: Text(sale.invoiceNo)),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Sale info
                _infoRow('Date',
                    DateFormat('dd/MM/yyyy HH:mm').format(sale.date)),
                _infoRow('Payment', sale.paymentMethod),
                _infoRow('Customer', sale.customerName ?? 'Walk-in'),
                if (sale.customerPhone != null)
                  _infoRow('Phone', sale.customerPhone!),
                Divider(),
                Text('Items',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                SizedBox(height: 8),

                // Items with batch info
                ...sale.items.map((item) => _itemRow(item)),

                Divider(),
                _infoRow('Subtotal',
                    'Ksh ${(sale.total - sale.vat + sale.discount).toStringAsFixed(2)}'),
                _infoRow('VAT', 'Ksh ${sale.vat.toStringAsFixed(2)}'),
                _infoRow('Discount',
                    '- Ksh ${sale.discount.toStringAsFixed(2)}'),
                SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('TOTAL',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    Text(
                      'Ksh ${sale.total.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close'),
          ),
          ElevatedButton.icon(
            icon: Icon(Icons.print, size: 18),
            onPressed: () {
              Navigator.pop(ctx);
              _reprintReceipt(sale.id);
            },
            label: Text('Reprint Receipt'),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: TextStyle(color: Colors.grey[700])),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _itemRow(SaleItem item) {
    final expiryText = item.batchExpiry != null
        ? DateFormat('MMM yyyy').format(item.batchExpiry!)
        : null;

    return Container(
      margin: EdgeInsets.symmetric(vertical: 4),
      padding: EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  item.productName ?? 'Product #${item.productId}',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'x${item.quantity}',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          SizedBox(height: 2),
          Row(
            children: [
              Text(
                'Ksh ${item.price.toStringAsFixed(2)}',
                style: TextStyle(color: Colors.grey[700], fontSize: 12),
              ),
              if (item.controlled) ...[
                SizedBox(width: 8),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    'CONTROLLED',
                    style: TextStyle(
                      color: Colors.red.shade700,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          // Batch traceability line
          if (item.batchNumber != null) ...[
            SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.inventory_2,
                    size: 14, color: AppTheme.primaryColor),
                SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Batch: ${item.batchNumber}'
                    '${expiryText != null ? " • Expires $expiryText" : ""}',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/purchase_order.dart';
import '../models/supplier.dart';
import '../theme.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  @override
  _PurchaseOrdersScreenState createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  List<PurchaseOrder> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _loading = true);
    try {
      final orders = await ApiClient.fetchPurchaseOrders();
      setState(() => _orders = orders);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load purchase orders')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _receiveOrder(PurchaseOrder order) async {
    // For simplicity, receive all items fully
    final items = order.items.map((item) => {
      'item_id': item.id,
      'received_quantity': item.quantity,
    }).toList();

    setState(() => _loading = true);
    try {
      await ApiClient.receivePurchaseOrder(orderId: order.id, items: items);
      await _loadOrders();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order received and stock updated')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to receive order')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Purchase Orders')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _orders.isEmpty
              ? Center(child: Text('No purchase orders'))
              : ListView.builder(
                  itemCount: _orders.length,
                  itemBuilder: (ctx, index) {
                    final order = _orders[index];
                    final isPending = order.status == 'PENDING';
                    return Card(
                      child: ExpansionTile(
                        title: Text('PO #${order.id}'),
                        subtitle: Text(
                          '${DateFormat('dd/MM/yyyy').format(order.orderDate)} • ${order.status} • Total: Ksh ${order.totalAmount.toStringAsFixed(2)}',
                        ),
                        children: [
                          ...order.items.map((item) => ListTile(
                                dense: true,
                                title: Text('Product ID: ${item.productId}'),
                                subtitle: Text(
                                  'Qty: ${item.quantity} • Received: ${item.receivedQuantity}',
                                ),
                              )),
                          if (isPending)
                            Padding(
                              padding: EdgeInsets.all(8),
                              child: ElevatedButton.icon(
                                icon: Icon(Icons.check),
                                label: Text('Receive All'),
                                onPressed: () => _receiveOrder(order),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
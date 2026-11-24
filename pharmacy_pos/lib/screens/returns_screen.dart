import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/return_refund.dart';
import '../theme.dart';

class ReturnsScreen extends StatefulWidget {
  @override
  _ReturnsScreenState createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  List<ReturnRefund> _returns = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReturns();
  }

  Future<void> _loadReturns() async {
    setState(() => _loading = true);
    try {
      final returns = await ApiClient.fetchReturns();
      setState(() => _returns = returns);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load returns')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Returns & Refunds')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _returns.isEmpty
              ? Center(child: Text('No returns'))
              : ListView.builder(
                  itemCount: _returns.length,
                  itemBuilder: (ctx, index) {
                    final ret = _returns[index];
                    return Card(
                      child: ListTile(
                        leading: Icon(Icons.assignment_return),
                        title: Text('Return #${ret.id}'),
                        subtitle: Text(
                          'Sale: ${ret.originalSaleId} • Refund: Ksh ${ret.totalRefund.toStringAsFixed(2)}',
                        ),
                        trailing: Text(
                          DateFormat('dd/MM/yyyy').format(ret.returnDate),
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () {
                          // Optional: show details
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
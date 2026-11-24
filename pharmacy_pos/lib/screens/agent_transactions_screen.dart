import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/agent_transaction.dart';
import '../theme.dart';

class AgentTransactionsScreen extends StatefulWidget {
  @override
  _AgentTransactionsScreenState createState() => _AgentTransactionsScreenState();
}

class _AgentTransactionsScreenState extends State<AgentTransactionsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _phoneController = TextEditingController();
  final _referenceController = TextEditingController();

  String _provider = 'MPESA';
  String _transactionType = 'DEPOSIT';
  bool _loading = false;
  List<AgentTransaction> _transactions = [];

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() => _loading = true);
    try {
      final transactions = await ApiClient.fetchAgentTransactions();
      setState(() => _transactions = transactions);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load transactions')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _submitTransaction() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      await ApiClient.createAgentTransaction(
        provider: _provider,
        transactionType: _transactionType,
        amount: double.parse(_amountController.text),
        customerPhone: _phoneController.text.isEmpty ? null : _phoneController.text,
        reference: _referenceController.text.isEmpty ? null : _referenceController.text,
      );
      // Clear form and reload list
      _amountController.clear();
      _phoneController.clear();
      _referenceController.clear();
      await _loadTransactions();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Transaction recorded successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to record transaction')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Agent Transactions')),
      body: Column(
        children: [
          // Form
          Padding(
            padding: EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    value: _provider,
                    decoration: InputDecoration(labelText: 'Provider'),
                    items: ['MPESA', 'KCB'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (value) => setState(() => _provider = value!),
                  ),
                  SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _transactionType,
                    decoration: InputDecoration(labelText: 'Transaction Type'),
                    items: ['DEPOSIT', 'WITHDRAWAL', 'TRANSFER']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (value) => setState(() => _transactionType = value!),
                  ),
                  SizedBox(height: 12),
                  TextFormField(
                    controller: _amountController,
                    decoration: InputDecoration(labelText: 'Amount (Ksh)'),
                    keyboardType: TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (double.tryParse(v) == null) return 'Invalid amount';
                      return null;
                    },
                  ),
                  SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneController,
                    decoration: InputDecoration(labelText: 'Customer Phone (optional)'),
                    keyboardType: TextInputType.phone,
                  ),
                  SizedBox(height: 12),
                  TextFormField(
                    controller: _referenceController,
                    decoration: InputDecoration(labelText: 'Reference (optional)'),
                  ),
                  SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loading ? null : _submitTransaction,
                    child: Text('Record Transaction'),
                  ),
                ],
              ),
            ),
          ),
          // Recent transactions list
          Expanded(
            child: _loading && _transactions.isEmpty
                ? Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadTransactions,
                    child: ListView.builder(
                      itemCount: _transactions.length,
                      itemBuilder: (ctx, index) {
                        final t = _transactions[index];
                        final icon = t.provider == 'MPESA'
                            ? Icons.phone_android
                            : Icons.account_balance;
                        final color = t.provider == 'MPESA'
                            ? Colors.green
                            : Colors.blue;
                        return ListTile(
                          leading: Icon(icon, color: color),
                          title: Text('${t.transactionType} - ${t.provider}'),
                          subtitle: Text(
                            'Ksh ${t.amount.toStringAsFixed(2)} • ${DateFormat('dd/MM/yyyy HH:mm').format(t.createdAt)}',
                          ),
                          trailing: Text(
                            t.status,
                            style: TextStyle(
                              color: t.status == 'COMPLETED' ? Colors.green : Colors.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
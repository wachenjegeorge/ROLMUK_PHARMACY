import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/customer.dart';
import '../theme.dart';

class CustomersScreen extends StatefulWidget {
  @override
  _CustomersScreenState createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();

  bool _loading = true;
  int _todayVisits = 0;
  List<CustomerVisit> _recentVisits = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      // Fetch today's visit count
      final countResponse = await ApiClient.get('/customers/visits/today');
      final visits = await ApiClient.fetchVisits();
      setState(() {
        _todayVisits = countResponse as int;
        _recentVisits = visits;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load data')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _recordVisit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      // Optionally create a customer first if name provided
      if (_nameController.text.isNotEmpty) {
        // Check if customer exists by phone or create new
        final customers = await ApiClient.fetchCustomers(search: _phoneController.text);
        int? customerId;
        if (customers.isNotEmpty && customers[0].phone == _phoneController.text) {
          customerId = customers[0].id;
        } else {
          final newCustomer = await ApiClient.createCustomer(
            name: _nameController.text,
            phone: _phoneController.text.isEmpty ? null : _phoneController.text,
          );
          customerId = newCustomer.id;
        }
        await ApiClient.recordVisit(customerId: customerId, notes: _notesController.text);
      } else {
        // Just record a visit without customer
        await ApiClient.recordVisit(notes: _notesController.text);
      }
      // Clear form
      _nameController.clear();
      _phoneController.clear();
      _notesController.clear();
      await _loadData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Visit recorded')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to record visit')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Customers & Visits')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: EdgeInsets.all(16),
                children: [
                  // Today's visits card
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.people, color: AppTheme.primaryColor, size: 40),
                      title: Text('Visits Today'),
                      subtitle: Text('$_todayVisits', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  SizedBox(height: 20),
                  Text('Record New Visit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _nameController,
                          decoration: InputDecoration(labelText: 'Customer Name (optional)'),
                        ),
                        SizedBox(height: 8),
                        TextFormField(
                          controller: _phoneController,
                          decoration: InputDecoration(labelText: 'Phone (optional)'),
                          keyboardType: TextInputType.phone,
                        ),
                        SizedBox(height: 8),
                        TextFormField(
                          controller: _notesController,
                          decoration: InputDecoration(labelText: 'Notes (optional)'),
                        ),
                        SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: Icon(Icons.add),
                          label: Text('Record Visit'),
                          onPressed: _recordVisit,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20),
                  Text('Recent Visits', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  if (_recentVisits.isEmpty)
                    Text('No visits recorded yet')
                  else
                    ..._recentVisits.take(10).map((visit) => ListTile(
                          leading: Icon(Icons.person_outline),
                          title: Text(
                            visit.customerId != null ? 'Customer #${visit.customerId}' : 'Walk-in',
                          ),
                          subtitle: Text(
                            DateFormat('dd/MM/yyyy HH:mm').format(visit.visitDate) +
                                (visit.notes != null ? '\n${visit.notes}' : ''),
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}
import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme.dart';

class AdvancedReportsScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Advanced Reports'),
          bottom: TabBar(tabs: [
            Tab(text: 'Top Selling'),
            Tab(text: 'Dead Stock'),
            Tab(text: 'Valuation'),
          ]),
        ),
        body: TabBarView(
          children: [
            _TopSellingTab(),
            _DeadStockTab(),
            _ValuationTab(),
          ],
        ),
      ),
    );
  }
}

class _TopSellingTab extends StatefulWidget {
  @override
  __TopSellingTabState createState() => __TopSellingTabState();
}

class __TopSellingTabState extends State<_TopSellingTab> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await ApiClient.fetchTopSelling();
      setState(() => _items = items);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed')));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _loading
        ? Center(child: CircularProgressIndicator())
        : _items.isEmpty
            ? Center(child: Text('No data'))
            : ListView.builder(
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final item = _items[i];
                  return ListTile(
                    leading: Icon(Icons.star),
                    title: Text(item['name']),
                    subtitle: Text('Qty: ${item['quantity']} • Revenue: Ksh ${item['revenue']}'),
                  );
                },
              );
  }
}

class _DeadStockTab extends StatefulWidget {
  @override
  __DeadStockTabState createState() => __DeadStockTabState();
}

class __DeadStockTabState extends State<_DeadStockTab> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await ApiClient.fetchDeadStock();
      setState(() => _items = items);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed')));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _loading
        ? Center(child: CircularProgressIndicator())
        : _items.isEmpty
            ? Center(child: Text('No dead stock'))
            : ListView.builder(
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final item = _items[i];
                  return ListTile(
                    leading: Icon(Icons.block),
                    title: Text(item['name']),
                    subtitle: Text('Qty: ${item['quantity']}'),
                  );
                },
              );
  }
}

class _ValuationTab extends StatefulWidget {
  @override
  __ValuationTabState createState() => __ValuationTabState();
}

class __ValuationTabState extends State<_ValuationTab> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await ApiClient.fetchStockValuation();
      setState(() => _data = data);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed')));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Center(child: CircularProgressIndicator());
    if (_data == null) return Center(child: Text('No data'));
    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        _buildCard('Total Cost', _data!['total_cost']),
        _buildCard('Total Retail', _data!['total_retail']),
        _buildCard('Potential Profit', _data!['potential_profit']),
      ],
    );
  }

  Widget _buildCard(String label, dynamic value) {
    return Card(
      child: ListTile(
        title: Text(label),
        trailing: Text('Ksh ${value.toStringAsFixed(2)}'),
      ),
    );
  }
}
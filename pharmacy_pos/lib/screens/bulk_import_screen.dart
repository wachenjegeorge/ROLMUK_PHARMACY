import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as xls;
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../theme.dart';

/// A single editable row in the bulk import sheet.
class BulkImportRow {
  final TextEditingController productName = TextEditingController();
  final TextEditingController category = TextEditingController(text: 'Drug');
  final TextEditingController supplier = TextEditingController();
  final TextEditingController batchNumber = TextEditingController();
  final TextEditingController quantity = TextEditingController();
  final TextEditingController buyingPrice = TextEditingController();
  final TextEditingController sellingPrice = TextEditingController();
  final TextEditingController expiryDate = TextEditingController();
  final TextEditingController barcode = TextEditingController();
  final TextEditingController reorderLevel = TextEditingController(text: '5');
  final TextEditingController maxAllowed = TextEditingController(text: '0');
  bool vatApplicable = true;
  bool controlled = false;

  void dispose() {
    productName.dispose();
    category.dispose();
    supplier.dispose();
    batchNumber.dispose();
    quantity.dispose();
    buyingPrice.dispose();
    sellingPrice.dispose();
    expiryDate.dispose();
    barcode.dispose();
    reorderLevel.dispose();
    maxAllowed.dispose();
  }

  bool get isComplete =>
      productName.text.trim().isNotEmpty &&
      quantity.text.trim().isNotEmpty &&
      buyingPrice.text.trim().isNotEmpty &&
      sellingPrice.text.trim().isNotEmpty &&
      expiryDate.text.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'product_name': productName.text.trim(),
        'category': category.text.trim().isEmpty ? 'Drug' : category.text.trim(),
        'supplier':
            supplier.text.trim().isEmpty ? null : supplier.text.trim(),
        'batch_number':
            batchNumber.text.trim().isEmpty ? null : batchNumber.text.trim(),
        'quantity': int.parse(quantity.text.trim()),
        'buying_price': double.parse(buyingPrice.text.trim()),
        'selling_price': double.parse(sellingPrice.text.trim()),
        'expiry_date': _parseDate(expiryDate.text)!
            .toIso8601String()
            .split('T')
            .first,
        'barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
        'reorder_level': int.tryParse(reorderLevel.text.trim()) ?? 5,
        'vat_applicable': vatApplicable,
        'controlled': controlled,
        'max_allowed': int.tryParse(maxAllowed.text.trim()) ?? 0,
      };

  static DateTime? _parseDate(String input) {
    if (input.isEmpty) return null;
    try {
      return DateTime.parse(input);
    } catch (_) {}
    try {
      return DateFormat('dd/MM/yyyy').parse(input);
    } catch (_) {}
    try {
      return DateFormat('MM/dd/yyyy').parse(input);
    } catch (_) {}
    try {
      return DateFormat('dd-MM-yyyy').parse(input);
    } catch (_) {}
    return null;
  }
}

class BulkImportScreen extends StatefulWidget {
  @override
  _BulkImportScreenState createState() => _BulkImportScreenState();
}

class _BulkImportScreenState extends State<BulkImportScreen> {
  final List<BulkImportRow> _rows = [];
  bool _loading = false;
  String? _fileName;

  @override
  void dispose() {
    for (var r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _addEmptyRow() {
    setState(() => _rows.add(BulkImportRow()));
  }

  void _removeRow(int index) {
    setState(() {
      _rows[index].dispose();
      _rows.removeAt(index);
    });
  }

  void _clearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Clear all rows?'),
        content: Text('This will remove all rows from the sheet.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Clear')),
        ],
      ),
    );
    if (confirm == true) {
      setState(() {
        for (var r in _rows) r.dispose();
        _rows.clear();
        _fileName = null;
      });
    }
  }

  // ---------- EXCEL IMPORT ----------
  Future<void> _pickExcelFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? File(picked.path!).readAsBytesSync() : null);
      if (bytes == null) {
        _showError('Could not read file');
        return;
      }

      setState(() => _loading = true);

      final excel = xls.Excel.decodeBytes(bytes);
      final sheet = excel.tables[excel.tables.keys.first];
      if (sheet == null) throw Exception('No sheet found in file');

      final parsed = <BulkImportRow>[];
      // Skip header row (row 0). Expected columns:
      // 0 product_name, 1 category, 2 supplier, 3 batch_number, 4 quantity,
      // 5 buying_price, 6 selling_price, 7 expiry_date, 8 barcode,
      // 9 reorder_level, 10 vat_applicable, 11 controlled, 12 max_allowed
      for (var i = 1; i < sheet.maxRows; i++) {
        final row = sheet.row(i);
        if (row.isEmpty) continue;
        final hasData = row.any((cell) =>
            cell?.value?.toString().trim().isNotEmpty ?? false);
        if (!hasData) continue;

        final r = BulkImportRow();
        r.productName.text = _cell(row, 0);
        r.category.text = _cell(row, 1, def: 'Drug');
        r.supplier.text = _cell(row, 2);
        r.batchNumber.text = _cell(row, 3);
        r.quantity.text = _cell(row, 4);
        r.buyingPrice.text = _cell(row, 5);
        r.sellingPrice.text = _cell(row, 6);
        r.expiryDate.text = _normalizeDate(_cell(row, 7));
        r.barcode.text = _cell(row, 8);
        r.reorderLevel.text = _cell(row, 9, def: '5');
        r.vatApplicable =
            _cell(row, 10, def: 'TRUE').toUpperCase() == 'TRUE';
        r.controlled =
            _cell(row, 11, def: 'FALSE').toUpperCase() == 'TRUE';
        r.maxAllowed.text = _cell(row, 12, def: '0');
        parsed.add(r);
      }

      setState(() {
        _rows.addAll(parsed);
        _fileName = picked.name;
      });

      _showSuccess('Loaded ${parsed.length} rows from ${picked.name}');
    } catch (e) {
      _showError('Failed to parse file: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  String _cell(List<xls.Data?> row, int index, {String def = ''}) {
    if (index >= row.length) return def;
    final cell = row[index];
    if (cell == null || cell.value == null) return def;
    final v = cell.value.toString().trim();
    return v.isEmpty ? def : v;
  }

  String _normalizeDate(String raw) {
    if (raw.isEmpty) return raw;
    // If it's an ISO timestamp like "2025-01-01 00:00:00", trim time
    try {
      final dt = DateTime.parse(raw);
      return DateFormat('yyyy-MM-dd').format(dt);
    } catch (_) {
      return raw;
    }
  }

  // ---------- SUBMIT ----------
  Future<void> _submit() async {
    if (_rows.isEmpty) {
      _showError('No rows to import');
      return;
    }

    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      final n = i + 1;
      if (r.productName.text.trim().isEmpty) {
        _showError('Row $n: Product name is required');
        return;
      }
      final qty = int.tryParse(r.quantity.text.trim());
      if (qty == null || qty <= 0) {
        _showError('Row $n: Quantity must be a positive integer');
        return;
      }
      if (double.tryParse(r.buyingPrice.text.trim()) == null) {
        _showError('Row $n: Invalid buying price');
        return;
      }
      if (double.tryParse(r.sellingPrice.text.trim()) == null) {
        _showError('Row $n: Invalid selling price');
        return;
      }
      if (BulkImportRow._parseDate(r.expiryDate.text) == null) {
        _showError('Row $n: Invalid expiry date (use YYYY-MM-DD)');
        return;
      }
    }

    setState(() => _loading = true);
    try {
      final items = _rows.map((r) => r.toJson()).toList();
      final result = await ApiClient.bulkImportProducts(items);

      final created = result['products_created'] ?? 0;
      final bc = result['batches_created'] ?? 0;
      final bu = result['batches_updated'] ?? 0;
      final errors = (result['errors'] as List?) ?? [];

      _showSummaryDialog(
        processed: _rows.length,
        productsCreated: created,
        batchesCreated: bc,
        batchesUpdated: bu,
        errors: errors.cast<String>(),
      );
    } catch (e) {
      _showError('Import failed: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  void _showSummaryDialog({
    required int processed,
    required int productsCreated,
    required int batchesCreated,
    required int batchesUpdated,
    required List<String> errors,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import Complete'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _summaryRow('Rows submitted', '$processed'),
              _summaryRow('Products created', '$productsCreated'),
              _summaryRow('Batches created', '$batchesCreated'),
              _summaryRow('Batches updated', '$batchesUpdated'),
              if (errors.isNotEmpty) ...[
                SizedBox(height: 12),
                Text('Errors:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                ...errors.map((e) => Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('• $e',
                          style: TextStyle(color: Colors.red, fontSize: 12)),
                    )),
              ],
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (errors.isEmpty) {
                // Clear sheet on full success
                for (var r in _rows) r.dispose();
                setState(() {
                  _rows.clear();
                  _fileName = null;
                });
              }
            },
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ---------- BUILD ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Bulk Drug Import'),
        actions: [
          IconButton(
            tooltip: 'Upload Excel',
            icon: Icon(Icons.upload_file),
            onPressed: _loading ? null : _pickExcelFile,
          ),
          IconButton(
            tooltip: 'Clear all',
            icon: Icon(Icons.delete_sweep),
            onPressed: _rows.isEmpty ? null : _clearAll,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: _rows.isEmpty
                      ? _buildEmptyState()
                      : ListView.builder(
                          padding: EdgeInsets.all(8),
                          itemCount: _rows.length,
                          itemBuilder: (ctx, i) => _buildRowCard(i),
                        ),
                ),
              ],
            ),
      floatingActionButton: _rows.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _addEmptyRow,
              icon: Icon(Icons.add),
              label: Text('Add Row'),
            ),
      bottomNavigationBar: _rows.isEmpty
          ? null
          : Container(
              padding: EdgeInsets.all(12),
              color: Colors.white,
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_rows.length} row(s) ready',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _submit,
                      icon: Icon(Icons.cloud_upload),
                      label: Text('Submit Import'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.all(12),
      color: AppTheme.primaryColor.withOpacity(0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: AppTheme.primaryColor),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  _fileName != null
                      ? 'Loaded: $_fileName'
                      : 'Add rows manually or upload an Excel file. Columns: '
                          'Product Name, Category, Supplier, Batch No, Quantity, '
                          'Buying Price, Selling Price, Expiry (YYYY-MM-DD), '
                          'Barcode, Reorder, VAT, Controlled, Max Allowed.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _pickExcelFile,
                icon: Icon(Icons.upload_file),
                label: Text('Upload Excel'),
              ),
              SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _addEmptyRow,
                icon: Icon(Icons.add),
                label: Text('Add Row'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.table_chart, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text('No rows yet',
              style: TextStyle(fontSize: 18, color: Colors.grey[700])),
          SizedBox(height: 8),
          Text('Upload an Excel file or add rows manually.',
              style: TextStyle(color: Colors.grey)),
          SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _pickExcelFile,
            icon: Icon(Icons.upload_file),
            label: Text('Upload Excel'),
          ),
          SizedBox(height: 8),
          TextButton.icon(
            onPressed: _addEmptyRow,
            icon: Icon(Icons.add),
            label: Text('Add Row Manually'),
          ),
        ],
      ),
    );
  }

  Widget _buildRowCard(int index) {
    final r = _rows[index];
    return Card(
      margin: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor,
          child: Text(
            '${index + 1}',
            style: TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
        title: Text(
          r.productName.text.trim().isEmpty
              ? 'New Drug'
              : r.productName.text,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          'Qty: ${r.quantity.text} • Exp: ${r.expiryDate.text} • '
          'Buy: ${r.buyingPrice.text}',
          style: TextStyle(fontSize: 12),
        ),
        trailing: IconButton(
          icon: Icon(Icons.delete, color: Colors.red),
          onPressed: () => _removeRow(index),
        ),
        childrenPadding: EdgeInsets.all(12),
        children: [
          _field(r.productName, 'Product Name *'),
          Row(children: [
            Expanded(child: _field(r.category, 'Category')),
            SizedBox(width: 8),
            Expanded(child: _field(r.supplier, 'Supplier')),
          ]),
          Row(children: [
            Expanded(child: _field(r.batchNumber, 'Batch Number')),
            SizedBox(width: 8),
            Expanded(child: _field(r.barcode, 'Barcode')),
          ]),
          Row(children: [
            Expanded(child: _field(r.quantity, 'Quantity *', number: true)),
            SizedBox(width: 8),
            Expanded(
                child: _field(r.expiryDate, 'Expiry (YYYY-MM-DD) *')),
          ]),
          Row(children: [
            Expanded(
                child: _field(r.buyingPrice, 'Buying Price *', decimal: true)),
            SizedBox(width: 8),
            Expanded(
                child: _field(r.sellingPrice, 'Selling Price *',
                    decimal: true)),
          ]),
          Row(children: [
            Expanded(
                child: _field(r.reorderLevel, 'Reorder Level', number: true)),
            SizedBox(width: 8),
            Expanded(
                child: _field(r.maxAllowed, 'Max Allowed', number: true)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('VAT Applicable'),
            value: r.vatApplicable,
            onChanged: (v) => setState(() => r.vatApplicable = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Controlled Drug'),
            value: r.controlled,
            onChanged: (v) => setState(() => r.controlled = v),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
    bool decimal = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: controller,
        keyboardType: number
            ? TextInputType.number
            : (decimal
                ? TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() {}), // refresh tile title
      ),
    );
  }

  // ---------- HELPERS ----------
  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.green),
    );
  }
}
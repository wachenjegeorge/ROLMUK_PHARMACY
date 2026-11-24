import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as xls;
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/product.dart';
import '../models/drug_class.dart';
import '../models/drug_molecule.dart';
import '../theme.dart';
import 'invoice_scan_screen.dart';
// ============================================================
// COLUMN WIDTHS
// ============================================================
const double _wRow      = 38;
const double _wName     = 220;
const double _wCat      = 100;
const double _wClass    = 130;
const double _wMol      = 150;
const double _wBarcode  = 115;
const double _wBatch    = 110;
const double _wQty      = 60;
const double _wExpiry   = 110;
const double _wBuy      = 80;
const double _wSell     = 80;
const double _wVat      = 55;
const double _wCtrl     = 55;
const double _wMax      = 65;
const double _wDel      = 42;

const double _totalW = _wRow + _wName + _wCat + _wClass + _wMol + _wBarcode +
    _wBatch + _wQty + _wExpiry + _wBuy + _wSell + _wVat + _wCtrl + _wMax + _wDel;

// ============================================================
// SHEET ROW
// ============================================================
class SheetRow {
  final TextEditingController productName;
  final TextEditingController barcode;
  final TextEditingController batchNumber;
  final TextEditingController quantity;
  final TextEditingController buyingPrice;
  final TextEditingController sellingPrice;
  final TextEditingController reorderLevel;
  final TextEditingController expiryDate;
  final TextEditingController maxAllowed;

  String category;
  int? classId;
  int? moleculeId;
  bool vatApplicable;
  bool controlled;

  SheetRow({
    String productName = '',
    String barcode = '',
    String batchNumber = '',
    String quantity = '',
    String buyingPrice = '',
    String sellingPrice = '',
    String reorderLevel = '5',
    String expiryDate = '',
    String maxAllowed = '0',
    this.category = 'Drug',
    this.classId,
    this.moleculeId,
    this.vatApplicable = true,
    this.controlled = false,
  })  : productName = TextEditingController(text: productName),
        barcode = TextEditingController(text: barcode),
        batchNumber = TextEditingController(text: batchNumber),
        quantity = TextEditingController(text: quantity),
        buyingPrice = TextEditingController(text: buyingPrice),
        sellingPrice = TextEditingController(text: sellingPrice),
        reorderLevel = TextEditingController(text: reorderLevel),
        expiryDate = TextEditingController(text: expiryDate),
        maxAllowed = TextEditingController(text: maxAllowed);

  void dispose() {
    productName.dispose();
    barcode.dispose();
    batchNumber.dispose();
    quantity.dispose();
    buyingPrice.dispose();
    sellingPrice.dispose();
    reorderLevel.dispose();
    expiryDate.dispose();
    maxAllowed.dispose();
  }

  bool get hasContent =>
      productName.text.trim().isNotEmpty ||
      barcode.text.trim().isNotEmpty ||
      batchNumber.text.trim().isNotEmpty ||
      quantity.text.trim().isNotEmpty ||
      buyingPrice.text.trim().isNotEmpty ||
      sellingPrice.text.trim().isNotEmpty ||
      expiryDate.text.trim().isNotEmpty ||
      moleculeId != null ||
      controlled ||
      !vatApplicable;

  Map<String, dynamic> toJson(String supplier, String? invoice) => {
        'product_name': productName.text.trim(),
        'category': category,
        'supplier': supplier,
        'supplier_invoice': invoice,
        'batch_number': batchNumber.text.trim().isEmpty ? null : batchNumber.text.trim(),
        'quantity': int.parse(quantity.text.trim()),
        'buying_price': double.parse(buyingPrice.text.trim()),
        'selling_price': double.parse(sellingPrice.text.trim()),
        'expiry_date': _parseDate(expiryDate.text)!.toIso8601String().split('T').first,
        'barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
        'reorder_level': int.tryParse(reorderLevel.text.trim()) ?? 5,
        'vat_applicable': vatApplicable,
        'controlled': controlled,
        'max_allowed': int.tryParse(maxAllowed.text.trim()) ?? 0,
        'molecule_id': moleculeId,
      };

  static DateTime? _parseDate(String input) {
    if (input.isEmpty) return null;
    try { return DateTime.parse(input); } catch (_) {}
    try { return DateFormat('dd/MM/yyyy').parse(input); } catch (_) {}
    try { return DateFormat('MM/dd/yyyy').parse(input); } catch (_) {}
    try { return DateFormat('dd-MM-yyyy').parse(input); } catch (_) {}
    return null;
  }
}

// ============================================================
// MAIN SCREEN
// ============================================================
class SupplierDrugEntryScreen extends StatefulWidget {
  @override
  _SupplierDrugEntryScreenState createState() => _SupplierDrugEntryScreenState();
}

class _SupplierDrugEntryScreenState extends State<SupplierDrugEntryScreen>
    with SingleTickerProviderStateMixin {
  static const int _initialRows = 25;
  static const int _minEmptyTail = 10;

  TabController? _tabController;
  final TextEditingController _invoiceController = TextEditingController();

  String? _selectedSupplier;
  List<String> _suppliers = [];
  List<DrugClass> _classes = [];
  final Map<int, List<DrugMolecule>> _moleculesByClass = {};

  final List<SheetRow> _rows = [];
  List<Product> _supplierProducts = [];
  String? _loadedFileName;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _resetRows(initial: true);
    _loadLookups();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _invoiceController.dispose();
    for (var r in _rows) r.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // ROW MANAGEMENT
  // ------------------------------------------------------------
  void _resetRows({bool initial = false}) {
    for (var r in _rows) r.dispose();
    _rows.clear();
    for (int i = 0; i < _initialRows; i++) {
      _rows.add(SheetRow());
    }
  }

  /// Ensures at least [_minEmptyTail] empty rows exist at the bottom.
  /// Must be called inside setState.
  void _ensureEmptyTail() {
    int empty = 0;
    for (int i = _rows.length - 1; i >= 0; i--) {
      if (_rows[i].hasContent) break;
      empty++;
    }
    while (empty < _minEmptyTail) {
      _rows.add(SheetRow());
      empty++;
    }
  }

  void _onCellChanged() {
    if (!mounted) return;
    setState(() => _ensureEmptyTail());
  }

  void _removeRow(int i) {
    setState(() {
      _rows[i].dispose();
      _rows.removeAt(i);
      _ensureEmptyTail();
    });
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Clear all rows?'),
        content: Text('This will empty the sheet. The invoice number stays.'),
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
    if (ok == true) {
      setState(() {
        _resetRows();
        _loadedFileName = null;
      });
    }
  }

  // ------------------------------------------------------------
  // DATA LOADING
  // ------------------------------------------------------------
  Future<void> _loadLookups() async {
    setState(() => _loading = true);
    try {
      final suppliers = await ApiClient.fetchSuppliers();
      final classes = await ApiClient.fetchDrugClasses();

      final Map<int, List<DrugMolecule>> molMap = {};
      for (final c in classes) {
        molMap[c.id] = await ApiClient.fetchDrugMolecules(c.id);
      }

      setState(() {
        _suppliers = suppliers.map((s) => s.name).toList()..sort();
        _classes = classes;
        _moleculesByClass.addAll(molMap);
      });
    } catch (e) {
      _showError('Failed to load lookups: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadSupplierProducts() async {
    if (_selectedSupplier == null) return;
    setState(() => _loading = true);
    try {
      final products =
          await ApiClient.fetchProductsBySupplier(_selectedSupplier!);
      setState(() => _supplierProducts = products);
    } catch (e) {
      _showError('Failed to load supplier products: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // IMPORT / EXPORT
  // ------------------------------------------------------------
  Future<void> _importExcel() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      final bytes = file.bytes ??
          (file.path != null ? File(file.path!).readAsBytesSync() : null);
      if (bytes == null) throw Exception('Cannot read file');

      setState(() => _loading = true);
      final excel = xls.Excel.decodeBytes(bytes);
      final sheet = excel.tables[excel.tables.keys.first]!;

      final parsed = <SheetRow>[];
      for (var i = 1; i < sheet.maxRows; i++) {
        final r = sheet.row(i);
        if (r.isEmpty) continue;
        final hasData = r.any(
            (c) => c?.value?.toString().trim().isNotEmpty ?? false);
        if (!hasData) continue;

        final row = SheetRow();
        row.productName.text = _c(r, 0);
        row.category = _c(r, 1, def: 'Drug');
        row.classId = _classIdByName(_c(r, 2));
        row.moleculeId = _moleculeIdByName(row.classId, _c(r, 3));
        row.barcode.text = _c(r, 4);
        row.batchNumber.text = _c(r, 5);
        row.quantity.text = _c(r, 6);
        row.expiryDate.text = _normalizeDate(_c(r, 7));
        row.buyingPrice.text = _c(r, 8);
        row.sellingPrice.text = _c(r, 9);
        row.reorderLevel.text = _c(r, 10, def: '5');
        row.vatApplicable = _c(r, 11, def: 'TRUE').toUpperCase() == 'TRUE';
        row.controlled = _c(r, 12, def: 'FALSE').toUpperCase() == 'TRUE';
        row.maxAllowed.text = _c(r, 13, def: '0');
        parsed.add(row);
      }

      setState(() {
        for (var old in _rows) old.dispose();
        _rows.clear();
        _rows.addAll(parsed);
        _ensureEmptyTail();
        _loadedFileName = file.name;
      });
      _showSuccess('Loaded ${parsed.length} rows');
    } catch (e) {
      _showError('Failed to parse Excel: $e');
    } finally {
      setState(() => _loading = false);
    }
  }
  Future<void> _scanInvoice() async {
  final result = await Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute(builder: (_) => const InvoiceScanScreen()),
  );
  if (result == null) return;

  // Auto-fill supplier if AI found one matching our list
  final aiSupplier = (result['supplier_name'] as String?)?.trim();
  if (aiSupplier != null && _suppliers.contains(aiSupplier) && _selectedSupplier == null) {
    setState(() => _selectedSupplier = aiSupplier);
    _loadSupplierProducts();
  }

  // Auto-fill invoice number
  final invoiceNum = (result['invoice_number'] as String?)?.trim();
  if (invoiceNum != null && invoiceNum.isNotEmpty && _invoiceController.text.isEmpty) {
    _invoiceController.text = invoiceNum;
  }

  // Convert AI items into SheetRows
  final items = (result['items'] as List? ?? []).cast<Map<String, dynamic>>();
  final newRows = <SheetRow>[];
  for (final item in items) {
    final row = SheetRow();
    row.productName.text = (item['product_name'] as String?) ?? '';
    row.category = (item['category'] as String?) ?? 'Drug';
    row.quantity.text = '${item['quantity'] ?? ''}';
    row.buyingPrice.text = '${item['buying_price'] ?? ''}';
    row.sellingPrice.text = (item['selling_price'] != null)
        ? '${item['selling_price']}'
        : '';
    row.batchNumber.text = (item['batch_number'] as String?) ?? '';
    row.expiryDate.text = (item['expiry_date'] as String?) ?? '';
    row.barcode.text = (item['barcode'] as String?) ?? '';
    // Note: classId/moleculeId stay null — pharmacist must pick for 'Drug' rows
    newRows.add(row);
  }

  setState(() {
    // Replace all currently-empty tail rows with the new ones, keep filled rows
    final filled = _rows.where((r) => r.hasContent).toList();
    for (final r in _rows) {
      if (!r.hasContent) r.dispose();
    }
    _rows
      ..clear()
      ..addAll(filled)
      ..addAll(newRows);
    _ensureEmptyTail();
  });

  _showSuccess('${newRows.length} item(s) extracted — please review & set selling prices');
}

  Future<void> _exportExcel() async {
    final real = _rows.where((r) => r.hasContent).toList();
    if (real.isEmpty) {
      _showError('No rows to export');
      return;
    }
    try {
      final excel = xls.Excel.createExcel();
      final sheet = excel['Sheet1'];

      final headers = [
        'Product Name', 'Category', 'Class', 'Molecule', 'Barcode',
        'Batch Number', 'Quantity', 'Expiry Date', 'Buying Price',
        'Selling Price', 'Reorder Level', 'VAT Applicable', 'Controlled',
        'Max Allowed'
      ];
      sheet.appendRow(headers.map((h) => xls.TextCellValue(h)).toList());

      for (final r in real) {
        sheet.appendRow([
          xls.TextCellValue(r.productName.text),
          xls.TextCellValue(r.category),
          xls.TextCellValue(_className(r.classId) ?? ''),
          xls.TextCellValue(_moleculeName(r.classId, r.moleculeId) ?? ''),
          xls.TextCellValue(r.barcode.text),
          xls.TextCellValue(r.batchNumber.text),
          xls.IntCellValue(int.tryParse(r.quantity.text) ?? 0),
          xls.TextCellValue(r.expiryDate.text),
          xls.DoubleCellValue(double.tryParse(r.buyingPrice.text) ?? 0),
          xls.DoubleCellValue(double.tryParse(r.sellingPrice.text) ?? 0),
          xls.IntCellValue(int.tryParse(r.reorderLevel.text) ?? 5),
          xls.TextCellValue(r.vatApplicable ? 'TRUE' : 'FALSE'),
          xls.TextCellValue(r.controlled ? 'TRUE' : 'FALSE'),
          xls.IntCellValue(int.tryParse(r.maxAllowed.text) ?? 0),
        ]);
      }

      final rawBytes = excel.encode();
      if (rawBytes == null) throw Exception('Encoding failed');
      final bytes = Uint8List.fromList(rawBytes);

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save invoice sheet',
        fileName:
            'invoice_${_selectedSupplier ?? "supplier"}_${DateFormat("yyyyMMdd").format(DateTime.now())}.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        bytes: bytes,
      );
      if (savePath != null) _showSuccess('Saved to $savePath');
    } catch (e) {
      _showError('Export failed: $e');
    }
  }

  String _c(List<xls.Data?> row, int i, {String def = ''}) {
    if (i >= row.length) return def;
    final cell = row[i];
    if (cell == null || cell.value == null) return def;
    final v = cell.value.toString().trim();
    return v.isEmpty ? def : v;
  }

  String _normalizeDate(String raw) {
    if (raw.isEmpty) return raw;
    try {
      return DateFormat('yyyy-MM-dd').format(DateTime.parse(raw));
    } catch (_) {
      return raw;
    }
  }

  int? _classIdByName(String name) {
    if (name.isEmpty) return null;
    final m = _classes.firstWhere(
      (c) => c.name.toLowerCase() == name.toLowerCase(),
      orElse: () => DrugClass(id: -1, name: ''),
    );
    return m.id == -1 ? null : m.id;
  }

  int? _moleculeIdByName(int? classId, String name) {
    if (classId == null || name.isEmpty) return null;
    final list = _moleculesByClass[classId] ?? [];
    final m = list.firstWhere(
      (x) => x.name.toLowerCase() == name.toLowerCase(),
      orElse: () => DrugMolecule(id: -1, classId: classId, name: ''),
    );
    return m.id == -1 ? null : m.id;
  }

  String? _className(int? id) {
    if (id == null) return null;
    final c = _classes.firstWhere((x) => x.id == id,
        orElse: () => DrugClass(id: -1, name: ''));
    return c.id == -1 ? null : c.name;
  }

  String? _moleculeName(int? classId, int? moleculeId) {
    if (classId == null || moleculeId == null) return null;
    final list = _moleculesByClass[classId] ?? [];
    final m = list.firstWhere((x) => x.id == moleculeId,
        orElse: () => DrugMolecule(id: -1, classId: classId, name: ''));
    return m.id == -1 ? null : m.name;
  }

  // ------------------------------------------------------------
  // SUBMIT
  // ------------------------------------------------------------
  Future<void> _submit() async {
    if (_selectedSupplier == null) {
      _showError('Select a supplier first');
      return;
    }

    final real = _rows.where((r) => r.hasContent).toList();
    if (real.isEmpty) {
      _showError('Fill in at least one row');
      return;
    }

    final invoice = _invoiceController.text.trim();
    final invoiceNo = invoice.isEmpty ? null : invoice;

    for (var i = 0; i < real.length; i++) {
      final r = real[i];
      final n = i + 1;
      if (r.productName.text.trim().isEmpty) {
        _showError('Row $n: Product name is required');
        return;
      }
      if (r.category == 'Drug' && r.moleculeId == null) {
        _showError('Row $n: Select a molecule for this drug');
        return;
      }
      if (int.tryParse(r.quantity.text.trim()) == null) {
        _showError('Row $n: Quantity must be an integer');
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
      if (SheetRow._parseDate(r.expiryDate.text) == null) {
        _showError('Row $n: Invalid expiry (use YYYY-MM-DD)');
        return;
      }
    }

    setState(() => _loading = true);
    try {
      final items = real.map((r) => r.toJson(_selectedSupplier!, invoiceNo)).toList();
      final result = await ApiClient.bulkImportProducts(items);

      _showSummary(
        processed: real.length,
        productsCreated: result['products_created'] ?? 0,
        batchesCreated: result['batches_created'] ?? 0,
        batchesUpdated: result['batches_updated'] ?? 0,
        errors: (result['errors'] as List?)?.cast<String>() ?? [],
      );
    } catch (e) {
      _showError('Import failed: $e');
    } finally {
      setState(() => _loading = false);
      _loadSupplierProducts();
    }
  }

  void _showSummary({
    required int processed,
    required int productsCreated,
    required int batchesCreated,
    required int batchesUpdated,
    required List<String> errors,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import Summary'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _kv('Rows submitted', '$processed'),
              _kv('Products created', '$productsCreated'),
              _kv('Batches created', '$batchesCreated'),
              _kv('Batches updated', '$batchesUpdated'),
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
                setState(() {
                  _resetRows();
                  _loadedFileName = null;
                  _invoiceController.clear();
                });
              }
            },
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k),
            Text(v, style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Supplier Invoice Sheet'),
        bottom: _selectedSupplier == null
            ? null
            : TabBar(
                controller: _tabController,
                tabs: [
                  Tab(text: 'Add Products', icon: Icon(Icons.edit_note)),
                  Tab(text: 'View Products', icon: Icon(Icons.list_alt)),
                ],
              ),
      ),
      body: Column(
        children: [
          _headerBar(),
          Expanded(
            child: _selectedSupplier == null
                ? _emptySupplier()
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _addProductsTab(),
                      _viewProductsTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER BAR
  // ------------------------------------------------------------
  Widget _headerBar() {
    return Container(
      padding: EdgeInsets.all(12),
      color: Colors.white,
      child: Row(
        children: [
          Icon(Icons.business, color: AppTheme.primaryColor),
          SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<String>(
              value: _selectedSupplier,
              decoration: InputDecoration(
                labelText: 'Supplier',
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
              items: _suppliers
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) {
                setState(() {
                  _selectedSupplier = v;
                  _loadedFileName = null;
                });
                _loadSupplierProducts();
              },
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _invoiceController,
              decoration: InputDecoration(
                labelText: 'Invoice Number',
                hintText: 'e.g. SND00025380',
                prefixIcon: Icon(Icons.receipt_long, size: 20),
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptySupplier() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.storefront, size: 80, color: Colors.grey),
          SizedBox(height: 16),
          Text('Pick a supplier to begin',
              style: TextStyle(fontSize: 18, color: Colors.grey[700])),
          SizedBox(height: 8),
          Text('Then enter invoice number and fill the sheet.',
              style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // ADD PRODUCTS TAB
  // ------------------------------------------------------------
  Widget _addProductsTab() {
    return Column(
      children: [
        _sheetToolbar(),
        Expanded(child: _buildTable()),
        _submitBar(),
      ],
    );
  }

  Widget _sheetToolbar() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: AppTheme.primaryColor.withOpacity(0.06),
      child: Row(
        children: [
          OutlinedButton.icon(
  onPressed: _scanInvoice,
  icon: const Icon(Icons.document_scanner, size: 18),
  label: const Text('Scan Invoice'),
  style: OutlinedButton.styleFrom(
    foregroundColor: AppTheme.primary,
    side: const BorderSide(color: AppTheme.primary),
  ),
),
const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _importExcel,
            icon: Icon(Icons.upload_file, size: 18),
            label: Text('Load Excel'),
          ),
          SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _exportExcel,
            icon: Icon(Icons.download, size: 18),
            label: Text('Export Excel'),
          ),
          SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _clearAll,
            icon: Icon(Icons.delete_sweep, size: 18),
            label: Text('Clear All'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
          ),
          Spacer(),
          if (_loadedFileName != null)
            Chip(
              label: Text('File: $_loadedFileName',
                  style: TextStyle(fontSize: 11)),
              backgroundColor: Colors.white,
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TABLE
  // ------------------------------------------------------------
  Widget _buildTable() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: _totalW,
              height: constraints.maxHeight,
              child: Column(
                children: [
                  _buildHeaderRow(),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _rows.length,
                      itemBuilder: (ctx, i) => _buildTableRow(i),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderRow() {
    return Container(
      height: 36,
      color: AppTheme.primaryColor,
      child: Row(
        children: [
          _hCell('#', _wRow),
          _hCell('Product Name *', _wName),
          _hCell('Category', _wCat),
          _hCell('Class', _wClass),
          _hCell('Molecule', _wMol),
          _hCell('Barcode', _wBarcode),
          _hCell('Batch No', _wBatch),
          _hCell('Qty *', _wQty),
          _hCell('Expiry *', _wExpiry),
          _hCell('Buy *', _wBuy),
          _hCell('Sell *', _wSell),
          _hCell('VAT', _wVat),
          _hCell('Ctrl', _wCtrl),
          _hCell('Max', _wMax),
          _hCell('', _wDel),
        ],
      ),
    );
  }

  Widget _hCell(String text, double width) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _buildTableRow(int i) {
    final r = _rows[i];
    final filled = r.hasContent;
    final bg = i.isEven ? Colors.white : Color(0xFFFAFAFA);

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          // Row number
          SizedBox(
            width: _wRow,
            child: Center(
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  color: filled ? Colors.black87 : Colors.grey.shade400,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ),

          // Name
          _cell(_wName, _text(r.productName, 'Name')),

          // Category
          _cell(
            _wCat,
            _dropdown<String>(
              value: r.category,
              items: const ['Drug', 'Agrovet', 'Other'],
              labelOf: (v) => v,
              onChanged: (v) {
                r.category = v!;
                if (v != 'Drug') {
                  r.classId = null;
                  r.moleculeId = null;
                }
                _onCellChanged();
              },
            ),
          ),

          // Class
          _cell(
            _wClass,
            _dropdown<int>(
              value: r.classId ?? -1,
              items: [-1, ..._classes.map((c) => c.id)],
              labelOf: (v) => v == -1
                  ? '—'
                  : _classes.firstWhere((c) => c.id == v,
                      orElse: () => DrugClass(id: -1, name: '—')).name,
              onChanged: (v) {
                r.classId = v == -1 ? null : v;
                r.moleculeId = null;
                _onCellChanged();
              },
            ),
          ),

          // Molecule
          _cell(
            _wMol,
            _dropdown<int>(
              value: r.moleculeId ?? -1,
              items: [
                -1,
                ...(_moleculesByClass[r.classId] ?? []).map((m) => m.id),
              ],
              labelOf: (v) {
                if (v == -1) return '—';
                final list = _moleculesByClass[r.classId] ?? [];
                return list
                    .firstWhere((m) => m.id == v,
                        orElse: () =>
                            DrugMolecule(id: -1, classId: 0, name: '—'))
                    .name;
              },
              onChanged: (v) {
                r.moleculeId = v == -1 ? null : v;
                _onCellChanged();
              },
            ),
          ),

          // Barcode
          _cell(_wBarcode, _text(r.barcode, 'Barcode')),

          // Batch
          _cell(_wBatch, _text(r.batchNumber, 'Batch')),

          // Quantity
          _cell(_wQty, _text(r.quantity, 'Qty', number: true)),

          // Expiry
          _cell(_wExpiry, _text(r.expiryDate, 'YYYY-MM-DD')),

          // Buying
          _cell(_wBuy, _text(r.buyingPrice, 'Buy', decimal: true)),

          // Selling
          _cell(_wSell, _text(r.sellingPrice, 'Sell', decimal: true)),

          // VAT toggle
          _cell(
            _wVat,
            Center(
              child: Switch(
                value: r.vatApplicable,
                onChanged: (v) {
                  r.vatApplicable = v;
                  _onCellChanged();
                },
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),

          // Controlled toggle
          _cell(
            _wCtrl,
            Center(
              child: Switch(
                value: r.controlled,
                onChanged: (v) {
                  r.controlled = v;
                  _onCellChanged();
                },
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),

          // Max allowed
          _cell(_wMax, _text(r.maxAllowed, 'Max', number: true)),

          // Delete
          SizedBox(
            width: _wDel,
            child: IconButton(
              icon: Icon(Icons.close, size: 16, color: Colors.red.shade400),
              tooltip: 'Remove row',
              padding: EdgeInsets.zero,
              onPressed: filled ? () => _removeRow(i) : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(double width, Widget child) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 3),
        child: child,
      ),
    );
  }

  Widget _text(
    TextEditingController controller,
    String hint, {
    bool number = false,
    bool decimal = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: number
          ? TextInputType.number
          : (decimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text),
      style: TextStyle(fontSize: 12),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 11, color: Colors.grey.shade400),
        isDense: true,
        contentPadding:
            EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: BorderSide(color: AppTheme.primaryColor, width: 1.5),
        ),
      ),
      onChanged: (_) => _onCellChanged(),
    );
  }

  Widget _dropdown<T>({
    required T value,
    required List<T> items,
    required String Function(T) labelOf,
    required void Function(T?) onChanged,
  }) {
    return DropdownButtonFormField<T>(
      value: value,
      isDense: true,
      isExpanded: true,
      style: TextStyle(fontSize: 12, color: Colors.black87),
      icon: Icon(Icons.arrow_drop_down, size: 16),
      decoration: InputDecoration(
        isDense: true,
        contentPadding:
            EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: BorderSide(color: AppTheme.primaryColor, width: 1.5),
        ),
      ),
      items: items
          .map((v) => DropdownMenuItem<T>(
                value: v,
                child: Text(
                  labelOf(v),
                  style: TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _submitBar() {
    final filled = _rows.where((r) => r.hasContent).length;
    final invoice = _invoiceController.text.trim();
    return SafeArea(
      child: Container(
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade300)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                filled == 0
                    ? 'Fill the sheet to add drugs'
                    : '$filled row(s) ready for $_selectedSupplier'
                        '${invoice.isEmpty ? "" : " • Inv $invoice"}',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton.icon(
              onPressed: _loading ? null : _submit,
              icon: Icon(Icons.cloud_upload),
              label: Text('Submit Import'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // VIEW PRODUCTS TAB
  // ------------------------------------------------------------
  Widget _viewProductsTab() {
    if (_loading && _supplierProducts.isEmpty) {
      return Center(child: CircularProgressIndicator());
    }
    if (_supplierProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 72, color: Colors.grey),
            SizedBox(height: 12),
            Text('No products linked to $_selectedSupplier yet',
                style: TextStyle(color: Colors.grey[700])),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadSupplierProducts,
      child: ListView.builder(
        padding: EdgeInsets.all(8),
        itemCount: _supplierProducts.length,
        itemBuilder: (ctx, i) {
          final p = _supplierProducts[i];
          return Card(
            child: ListTile(
              leading: Icon(
                p.category == 'Drug' ? Icons.medication : Icons.eco,
                color: AppTheme.primaryColor,
              ),
              title: Text(p.name),
              subtitle: Text(
                '${p.productCode} • Qty ${p.quantity} • '
                'Buy ${p.buyingPrice.toStringAsFixed(2)} | '
                'Sell ${p.price.toStringAsFixed(2)}'
                '${p.supplierInvoice != null ? ' • ${p.supplierInvoice}' : ''}',
              ),
              trailing: p.quantity <= p.reorderLevel
                  ? Icon(Icons.warning, color: Colors.red)
                  : null,
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------
  // HELPERS
  // ------------------------------------------------------------
  void _showError(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );

  void _showSuccess(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.green),
      );
}
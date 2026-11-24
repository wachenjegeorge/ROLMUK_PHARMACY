import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/stock_take.dart';
import '../theme.dart';

// ============================================================
// COLUMN WIDTHS
// ============================================================
const double _wRow      = 42;
const double _wName     = 220;
const double _wCode     = 110;
const double _wBatch    = 130;
const double _wExpiry   = 110;
const double _wBuy      = 80;
const double _wExpected = 85;
const double _wCounted  = 100;
const double _wVariance = 85;
const double _wValue    = 100;

const double _totalW = _wRow + _wName + _wCode + _wBatch + _wExpiry +
    _wBuy + _wExpected + _wCounted + _wVariance + _wValue;

// ============================================================
// SCREEN
// ============================================================
class StockTakeScreen extends StatefulWidget {
  @override
  _StockTakeScreenState createState() => _StockTakeScreenState();
}

class _StockTakeScreenState extends State<StockTakeScreen> {
  bool _loading = true;
  StockTake? _current;

  // Editable counts: item_id -> text controller
  final Map<int, TextEditingController> _countControllers = {};

  // Filter
  String _filter = 'ALL'; // ALL | COUNTED | UNCOUNTED | VARIANCE

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _countControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------
  // LOAD
  // ------------------------------------------------------------
  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await ApiClient.fetchStockTakes(limit: 1);
      StockTake? active;
      if (list.isNotEmpty) {
        final latest = list.first;
        // Fetch full sheet if latest is a draft or completed but not applied
        if (latest.status == 'DRAFT' || latest.status == 'COMPLETED') {
          active = await ApiClient.fetchStockTake(latest.id);
        }
      }
      setState(() {
        _current = active;
        _rebuildControllers();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load stock take: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  void _rebuildControllers() {
    for (final c in _countControllers.values) {
      c.dispose();
    }
    _countControllers.clear();
    final st = _current;
    if (st == null) return;
    for (final it in st.items) {
      final txt = it.countedQty != null ? '${it.countedQty}' : '';
      _countControllers[it.id] = TextEditingController(text: txt);
    }
  }

  // ------------------------------------------------------------
  // START NEW
  // ------------------------------------------------------------
  Future<void> _startNewDialog() async {
    String category = 'ALL';
    String? supplier;
    bool includeZero = true;
    final notesController = TextEditingController();

    List<String> suppliers = [];
    try {
      final list = await ApiClient.fetchSuppliers();
      suppliers = list.map((s) => s.name).toList()..sort();
    } catch (_) {}

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Start Stock Take'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: InputDecoration(labelText: 'Category'),
                  items: ['ALL', 'Drug', 'Agrovet', 'Other']
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setD(() => category = v!),
                ),
                SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  value: supplier,
                  decoration:
                      InputDecoration(labelText: 'Supplier (optional)'),
                  items: [
                    DropdownMenuItem(value: null, child: Text('All')),
                    ...suppliers.map((s) =>
                        DropdownMenuItem(value: s, child: Text(s))),
                  ],
                  onChanged: (v) => setD(() => supplier = v),
                ),
                SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Include zero-stock batches'),
                  value: includeZero,
                  onChanged: (v) => setD(() => includeZero = v ?? true),
                ),
                SizedBox(height: 8),
                TextField(
                  controller: notesController,
                  decoration:
                      InputDecoration(labelText: 'Notes (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Start'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final st = await ApiClient.startStockTake(
        categoryFilter: category == 'ALL' ? null : category,
        supplierFilter: supplier,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
        includeZeroStock: includeZero,
      );
      setState(() {
        _current = st;
        _rebuildControllers();
      });
      _success('Stock take started: ${st.totalItems} batches to count');
    } catch (e) {
      _error('Failed to start: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // SAVE / SUBMIT
  // ------------------------------------------------------------
  Future<void> _save({required bool finalize}) async {
    final st = _current;
    if (st == null) return;

    // Validate: all counted fields must parse to int >= 0
    final items = <Map<String, dynamic>>[];
    for (final it in st.items) {
      final c = _countControllers[it.id];
      final txt = c?.text.trim() ?? '';
      if (txt.isEmpty) continue;
      final n = int.tryParse(txt);
      if (n == null || n < 0) {
        _error('Invalid count for ${it.productName}: "$txt"');
        return;
      }
      items.add({
        'item_id': it.id,
        'counted_qty': n,
      });
    }

    if (finalize && items.isEmpty) {
      _error('Enter at least one count before finalizing');
      return;
    }

    setState(() => _loading = true);
    try {
      final updated = await ApiClient.submitStockTake(
        stockTakeId: st.id,
        items: items,
        finalize: finalize,
      );
      setState(() {
        _current = updated;
        _rebuildControllers();
      });
      _success(finalize ? 'Count finalized' : 'Draft saved');
    } catch (e) {
      _error('Failed to save: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // APPLY
  // ------------------------------------------------------------
  Future<void> _apply() async {
    final st = _current;
    if (st == null) return;

    final shortValue = st.totalVarianceValue < 0
        ? -st.totalVarianceValue
        : 0.0;
    final overValue = st.totalVarianceValue > 0
        ? st.totalVarianceValue
        : 0.0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Apply adjustments?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This will adjust stock to match your counts.'),
            SizedBox(height: 12),
            _kv('Items counted', '${st.totalCountedUnits} units'),
            _kv('Net variance', '${st.totalVarianceUnits} units'),
            _kv('Short value',
                'KSh ${shortValue.toStringAsFixed(2)}',
                color: Colors.red),
            _kv('Over value',
                'KSh ${overValue.toStringAsFixed(2)}',
                color: Colors.green),
            SizedBox(height: 12),
            Text(
              'A StockHistory entry will be logged for every adjusted batch.',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Apply'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final applied = await ApiClient.applyStockTake(st.id);
      setState(() {
        _current = applied;
        _rebuildControllers();
      });
      _success('Stock adjusted. ${applied.totalItems} batches updated.');
    } catch (e) {
      _error('Failed to apply: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // CANCEL
  // ------------------------------------------------------------
  Future<void> _cancel() async {
    final st = _current;
    if (st == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel this stock take?'),
        content: Text(
            'All counted data will be discarded. Stock will NOT be adjusted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      await ApiClient.cancelStockTake(st.id);
      setState(() => _current = null);
      _success('Stock take discarded');
    } catch (e) {
      _error('Failed to discard: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // FILTERING
  // ------------------------------------------------------------
  List<StockTakeItem> get _filtered {
    final st = _current;
    if (st == null) return [];
    switch (_filter) {
      case 'COUNTED':
        return st.items.where((i) => i.countedQty != null).toList();
      case 'UNCOUNTED':
        return st.items.where((i) => i.countedQty == null).toList();
      case 'VARIANCE':
        return st.items
            .where((i) => i.variance != null && i.variance != 0)
            .toList();
      case 'ALL':
      default:
        return st.items;
    }
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Stock Take'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _load,
          ),
          if (_current == null)
            IconButton(
              icon: Icon(Icons.play_arrow),
              tooltip: 'Start new stock take',
              onPressed: _startNewDialog,
            ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _current == null
              ? _buildEmptyState()
              : _buildActiveSheet(_current!),
    );
  }

  // ------------------------------------------------------------
  // EMPTY STATE
  // ------------------------------------------------------------
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.fact_check_outlined, size: 80, color: Colors.grey),
          SizedBox(height: 16),
          Text('No active stock take',
              style: TextStyle(fontSize: 18, color: Colors.grey[700])),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Start a physical count to reconcile system stock against what is actually on the shelf. Every variance is logged with its cost value.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
          SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _startNewDialog,
            icon: Icon(Icons.play_arrow),
            label: Text('Start Stock Take'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // ACTIVE SHEET
  // ------------------------------------------------------------
  Widget _buildActiveSheet(StockTake st) {
    final isDraft = st.status == 'DRAFT';
    final isCompleted = st.status == 'COMPLETED';
    final isApplied = st.status == 'APPLIED';

    return Column(
      children: [
        _buildHeaderCard(st),
        _buildToolbar(st),
        Expanded(child: _buildTable(st)),
        _buildFooter(st, isDraft, isCompleted, isApplied),
      ],
    );
  }

  Widget _buildHeaderCard(StockTake st) {
    final stColor = st.status == 'APPLIED'
        ? Colors.green
        : (st.status == 'COMPLETED'
            ? Colors.blue
            : Colors.orange);

    return Container(
      padding: EdgeInsets.all(12),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: stColor,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  st.status,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Stock Take #${st.id}',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              Text(
                DateFormat('dd MMM HH:mm').format(st.startedAt),
                style: TextStyle(color: Colors.grey[700], fontSize: 12),
              ),
            ],
          ),
          SizedBox(height: 8),
          Row(
            children: [
              _statTile('Expected', '${st.totalExpectedUnits} u'),
              _statTile('Counted', '${st.totalCountedUnits} u'),
              _statTile('Variance', '${st.totalVarianceUnits} u',
                  color: st.totalVarianceUnits == 0
                      ? Colors.grey
                      : (st.totalVarianceUnits < 0
                          ? Colors.red
                          : Colors.green)),
              _statTile('Value',
                  'KSh ${st.totalVarianceValue.abs().toStringAsFixed(0)}',
                  color: st.totalVarianceValue == 0
                      ? Colors.grey
                      : (st.totalVarianceValue < 0
                          ? Colors.red
                          : Colors.green)),
            ],
          ),
          if (st.notes != null && st.notes!.isNotEmpty) ...[
            SizedBox(height: 6),
            Text('Notes: ${st.notes}',
                style: TextStyle(fontSize: 12, color: Colors.grey[700])),
          ],
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey[700])),
          Text(value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color ?? Colors.black87,
              )),
        ],
      ),
    );
  }

  Widget _buildToolbar(StockTake st) {
    final chips = [
      {'key': 'ALL', 'label': 'All (${st.items.length})'},
      {
        'key': 'UNCOUNTED',
        'label':
            'Uncounted (${st.items.where((i) => i.countedQty == null).length})'
      },
      {
        'key': 'COUNTED',
        'label':
            'Counted (${st.items.where((i) => i.countedQty != null).length})'
      },
      {
        'key': 'VARIANCE',
        'label':
            'Variance (${st.items.where((i) => i.variance != null && i.variance != 0).length})'
      },
    ];

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: AppTheme.primaryColor.withOpacity(0.06),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips.map((c) {
            final selected = _filter == c['key'];
            return Padding(
              padding: EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(c['label']!,
                    style: TextStyle(fontSize: 12)),
                selected: selected,
                onSelected: (_) => setState(() => _filter = c['key']!),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildTable(StockTake st) {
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
                      itemCount: _filtered.length,
                      itemBuilder: (ctx, i) => _buildRow(i),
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
          _hCell('Product', _wName),
          _hCell('Code', _wCode),
          _hCell('Batch', _wBatch),
          _hCell('Expiry', _wExpiry),
          _hCell('Cost', _wBuy),
          _hCell('Expected', _wExpected),
          _hCell('Counted', _wCounted),
          _hCell('Variance', _wVariance),
          _hCell('Value', _wValue),
        ],
      ),
    );
  }

  Widget _hCell(String text, double width) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final it = _filtered[index];
    final st = _current!;
    final editable = st.status == 'DRAFT' || st.status == 'COMPLETED';

    // Live variance from controller text
    final ctrl = _countControllers[it.id];
    final typed = ctrl?.text.trim() ?? '';
    final counted = typed.isEmpty ? null : int.tryParse(typed);
    final variance = counted != null ? counted - it.expectedQty : null;
    final varValue =
        variance != null ? variance * it.buyingPrice : null;

    final varianceColor = variance == null
        ? Colors.grey
        : (variance == 0
            ? Colors.grey
            : (variance < 0 ? Colors.red : Colors.green));

    final bg = index.isEven ? Colors.white : Color(0xFFFAFAFA);

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _wRow,
            child: Center(
              child: Text(
                '${index + 1}',
                style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
          _cell(_wName,
              Text(it.productName ?? '-',
                  style: TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis)),
          _cell(_wCode,
              Text(it.productCode ?? '-',
                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                  overflow: TextOverflow.ellipsis)),
          _cell(_wBatch,
              Text(it.batchNumber ?? '-',
                  style: TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis)),
          _cell(
            _wExpiry,
            Text(
              it.expiryDate != null
                  ? DateFormat('dd MMM yy').format(it.expiryDate!)
                  : '-',
              style: TextStyle(fontSize: 11),
            ),
          ),
          _cell(_wBuy,
              Text('KSh ${it.buyingPrice.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12))),
          _cell(_wExpected,
              Text('${it.expectedQty}',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.bold))),

          // Counted — editable
          SizedBox(
            width: _wCounted,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: TextField(
                controller: _countControllers[it.id],
                enabled: editable,
                keyboardType: TextInputType.number,
                style: TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  filled: true,
                  fillColor: editable
                      ? Colors.amber.withOpacity(0.08)
                      : Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),

          _cell(
            _wVariance,
            Text(
              variance == null ? '-' : '${variance > 0 ? '+' : ''}$variance',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: varianceColor,
              ),
            ),
          ),

          _cell(
            _wValue,
            Text(
              varValue == null
                  ? '-'
                  : 'KSh ${varValue.toStringAsFixed(0)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: varianceColor,
              ),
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
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
  }

  Widget _buildFooter(
      StockTake st, bool isDraft, bool isCompleted, bool isApplied) {
    return SafeArea(
      child: Container(
        padding: EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade300)),
        ),
        child: Row(
          children: [
            if (isDraft || isCompleted)
              OutlinedButton.icon(
                icon: Icon(Icons.close, size: 16),
                label: Text('Discard'),
                style:
                    OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: _cancel,
              ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                isApplied
                    ? 'Applied on ${st.appliedAt != null ? DateFormat("dd MMM yyyy HH:mm").format(st.appliedAt!) : "-"}'
                    : 'Variance value: KSh ${st.totalVarianceValue.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: st.totalVarianceValue < 0
                      ? Colors.red
                      : (st.totalVarianceValue > 0
                          ? Colors.green
                          : Colors.grey[800]),
                ),
              ),
            ),
            if (isDraft) ...[
              ElevatedButton.icon(
                onPressed: () => _save(finalize: false),
                icon: Icon(Icons.save, size: 16),
                label: Text('Save'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade700),
              ),
              SizedBox(width: 6),
              ElevatedButton.icon(
                onPressed: () => _save(finalize: true),
                icon: Icon(Icons.check, size: 16),
                label: Text('Finalize'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue),
              ),
            ],
            if (isCompleted) ...[
              ElevatedButton.icon(
                onPressed: () => _save(finalize: false),
                icon: Icon(Icons.save, size: 16),
                label: Text('Save'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade700),
              ),
              SizedBox(width: 6),
              ElevatedButton.icon(
                onPressed: _apply,
                icon: Icon(Icons.play_arrow, size: 16),
                label: Text('Apply Adjustments'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade700),
              ),
            ],
            if (isApplied)
              ElevatedButton.icon(
                onPressed: _load,
                icon: Icon(Icons.refresh, size: 16),
                label: Text('New Take'),
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // HELPERS
  // ------------------------------------------------------------
  Widget _kv(String k, String v, {Color? color}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontSize: 13)),
          Text(v,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: color)),
        ],
      ),
    );
  }

  void _error(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );

  void _success(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.green),
      );
}
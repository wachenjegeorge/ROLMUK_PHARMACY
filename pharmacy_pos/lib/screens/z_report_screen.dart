import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/expense.dart';
import '../models/shift_report.dart';
import '../theme.dart';

class ZReportScreen extends StatefulWidget {
  final int? shiftId;
  const ZReportScreen({Key? key, this.shiftId}) : super(key: key);

  @override
  _ZReportScreenState createState() => _ZReportScreenState();
}

class _ZReportScreenState extends State<ZReportScreen> {
  bool _loading = true;
  ShiftReport? _currentShift;
  List<ShiftReport> _history = [];
  List<Expense> _shiftExpenses = [];
  List<String> _expenseCategories = [];
  String? _role;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final me = await ApiClient.getMe();
      _role = me.role;

      // Fetch the target shift: by id if provided, else the current user's.
      final current = widget.shiftId != null
          ? await ApiClient.fetchShift(widget.shiftId!)
          : await ApiClient.fetchCurrentShift();

      List<Expense> expenses = [];
      if (current != null) {
        try {
          expenses = await ApiClient.fetchExpenses(shiftId: current.id);
        } catch (_) {}
      }
      final history = await ApiClient.fetchShiftHistory(limit: 20);
      final cats = await ApiClient.fetchExpenseCategories();

      setState(() {
        _currentShift = current;
        _shiftExpenses = expenses;
        _history = history;
        _expenseCategories = cats;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load shift data: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  bool get _isAdmin => _role == 'admin';

  // ------------------------------------------------------------
  // OPEN SHIFT
  // ------------------------------------------------------------
  Future<void> _openShiftDialog() async {
    if (_isAdmin) {
      _error('Admins are supervisors and cannot start shifts');
      return;
    }

    final floatController = TextEditingController(text: '0');
    final notesController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Start Shift'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: floatController,
              decoration: InputDecoration(
                labelText: 'Opening Float (Cash in drawer)',
                prefixText: 'KSh ',
              ),
              keyboardType:
                  TextInputType.numberWithOptions(decimal: true),
            ),
            SizedBox(height: 8),
            TextField(
              controller: notesController,
              decoration:
                  InputDecoration(labelText: 'Notes (optional)'),
            ),
          ],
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
    );

    if (ok != true) return;
    final float = double.tryParse(floatController.text.trim()) ?? 0;
    if (float < 0) {
      _error('Opening float cannot be negative');
      return;
    }

    setState(() => _loading = true);
    try {
      await ApiClient.openShift(
        openingFloat: float,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
      );
      _success('Shift started');
      await _load();
    } catch (e) {
      _error('Failed to start shift: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // LOG EXPENSE
  // ------------------------------------------------------------
  Future<void> _logExpenseDialog() async {
    final amountController = TextEditingController();
    final descController = TextEditingController();
    final refController = TextEditingController();
    String category = _expenseCategories.isNotEmpty
        ? _expenseCategories.first
        : 'Other';
    String paymentMethod = 'Cash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Log Expense'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: InputDecoration(labelText: 'Category'),
                    items: _expenseCategories
                        .map((c) =>
                            DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setD(() => category = v!),
                  ),
                  SizedBox(height: 8),
                  TextField(
                    controller: amountController,
                    decoration: InputDecoration(
                      labelText: 'Amount',
                      prefixText: 'KSh ',
                    ),
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                  ),
                  SizedBox(height: 8),
                  TextField(
                    controller: descController,
                    decoration: InputDecoration(
                        labelText: 'Description (optional)'),
                    maxLines: 2,
                  ),
                  SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: paymentMethod,
                    decoration:
                        InputDecoration(labelText: 'Paid With'),
                    items: ['Cash', 'M-Pesa', 'Card', 'Other']
                        .map((m) => DropdownMenuItem(
                            value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setD(() => paymentMethod = v!),
                  ),
                  SizedBox(height: 8),
                  TextField(
                    controller: refController,
                    decoration: InputDecoration(
                        labelText: 'Reference / Receipt (optional)'),
                  ),
                  SizedBox(height: 8),
                  Text(
                    paymentMethod == 'Cash'
                        ? 'Cash expenses are deducted from the expected drawer amount.'
                        : 'Non-cash expenses don\'t affect the drawer count.',
                    style: TextStyle(
                        fontSize: 11, color: Colors.grey[700]),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final amount = double.tryParse(amountController.text.trim());
    if (amount == null || amount <= 0) {
      _error('Enter a valid amount');
      return;
    }

    setState(() => _loading = true);
    try {
      await ApiClient.createExpense(
        category: category,
        amount: amount,
        paymentMethod: paymentMethod,
        description: descController.text.trim().isEmpty
            ? null
            : descController.text.trim(),
        reference: refController.text.trim().isEmpty
            ? null
            : refController.text.trim(),
        shiftId: _currentShift?.id,
      );
      _success('Expense logged');
      await _load();
    } catch (e) {
      _error('Failed to log expense: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteExpense(Expense e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete expense?'),
        content: Text('${e.category} — KSh ${e.amount.toStringAsFixed(2)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep'),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiClient.deleteExpense(e.id);
      _success('Expense deleted');
      await _load();
    } catch (err) {
      _error('Failed to delete: $err');
    }
  }

  // ------------------------------------------------------------
  // CLOSE SHIFT
  // ------------------------------------------------------------
  Future<void> _closeShiftDialog() async {
    final shift = _currentShift;
    if (shift == null) return;

    final cashController = TextEditingController();
    final notesController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Close Shift'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kv('Opening Float',
                        'KSh ${shift.openingFloat.toStringAsFixed(2)}'),
                    _kv('Cash Sales',
                        'KSh ${shift.totalCashSales.toStringAsFixed(2)}'),
                    _kv('Refunds',
                        '- KSh ${shift.refundsTotal.toStringAsFixed(2)}'),
                    if (shift.cashExpenses > 0)
                      _kv('Cash Expenses',
                          '- KSh ${shift.cashExpenses.toStringAsFixed(2)}'),
                    Divider(),
                    _kv(
                      'Expected Cash',
                      'KSh ${(shift.expectedCash ?? 0).toStringAsFixed(2)}',
                      bold: true,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 12),
              TextField(
                controller: cashController,
                decoration: InputDecoration(
                  labelText: 'Cash Counted in Drawer',
                  prefixText: 'KSh ',
                ),
                keyboardType:
                    TextInputType.numberWithOptions(decimal: true),
              ),
              SizedBox(height: 8),
              TextField(
                controller: notesController,
                decoration:
                    InputDecoration(labelText: 'Notes (optional)'),
              ),
              SizedBox(height: 8),
              Text(
                'Tip: log any expenses before closing so they appear on the Z-Report.',
                style: TextStyle(fontSize: 11, color: Colors.grey[700]),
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
            style:
                ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Close Shift'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final counted = double.tryParse(cashController.text.trim());
    if (counted == null || counted < 0) {
      _error('Enter a valid cash amount');
      return;
    }

    setState(() => _loading = true);
    try {
      final closed = await ApiClient.closeShift(
        shiftId: shift.id,
        closingCashCounted: counted,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
      );
      await _load();
      _showZReport(closed);
    } catch (e) {
      _error('Failed to close shift: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------
  // Z-REPORT VIEW
  // ------------------------------------------------------------
  void _showZReport(ShiftReport shift) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 500, maxHeight: 700),
          child: _buildZReportBody(shift, ctx),
        ),
      ),
    );
  }

  Widget _buildZReportBody(ShiftReport s, BuildContext dialogCtx) {
    final overShort = s.overShort ?? 0;
    final isShort = overShort < -0.01;
    final isOver = overShort > 0.01;
    final statusColor = isShort
        ? Colors.red.shade700
        : (isOver ? Colors.green.shade700 : Colors.grey.shade700);

    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Column(
              children: [
                Text('Rolmuk Pharmacy',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                Text('Z-Report / Shift Summary',
                    style: TextStyle(color: Colors.grey[700])),
                SizedBox(height: 4),
                Text('Shift #${s.id}',
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          Divider(height: 24),

          _row('Cashier', s.cashierName ?? '-'),
          _row('Role', (s.role ?? '-').toUpperCase()),
          _row('Opened',
              DateFormat('dd MMM yyyy HH:mm').format(s.openedAt)),
          _row(
            'Closed',
            s.closedAt != null
                ? DateFormat('dd MMM yyyy HH:mm').format(s.closedAt!)
                : 'Still open',
          ),
          _row('Duration', _formatDuration(s.duration)),
          Divider(height: 24),

          _section('Sales'),
          _row('Transactions', '${s.transactionCount}'),
          _row('Total Sales', 'KSh ${s.totalSales.toStringAsFixed(2)}',
              bold: true),
          SizedBox(height: 8),
          _row('Cash', 'KSh ${s.totalCashSales.toStringAsFixed(2)}'),
          _row('M-Pesa',
              'KSh ${s.totalMpesaSales.toStringAsFixed(2)}'),
          _row('Card', 'KSh ${s.totalCardSales.toStringAsFixed(2)}'),
          if (s.totalOtherSales > 0)
            _row('Other',
                'KSh ${s.totalOtherSales.toStringAsFixed(2)}'),
          SizedBox(height: 8),
          _row('VAT Collected',
              'KSh ${s.totalVat.toStringAsFixed(2)}'),
          _row('Discounts Given',
              '- KSh ${s.totalDiscount.toStringAsFixed(2)}'),
          _row('Refunds',
              '- KSh ${s.refundsTotal.toStringAsFixed(2)}'),
          Divider(height: 24),

          _section('Expenses'),
          if (_shiftExpenses.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('No expenses recorded',
                  style: TextStyle(
                      fontSize: 12, color: Colors.grey[600])),
            )
          else ...[
            ..._shiftExpenses.map((e) => Padding(
                  padding: EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${e.category}'
                          '${e.description != null && e.description!.isNotEmpty ? " — ${e.description}" : ""}',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        'KSh ${e.amount.toStringAsFixed(2)}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                )),
            Divider(),
            _row('Total Expenses',
                'KSh ${s.totalExpenses.toStringAsFixed(2)}'),
            if (s.cashExpenses > 0)
              _row('Cash Portion',
                  'KSh ${s.cashExpenses.toStringAsFixed(2)}'),
          ],
          Divider(height: 24),

          _section('Cash Reconciliation'),
          _row('Opening Float',
              'KSh ${s.openingFloat.toStringAsFixed(2)}'),
          _row('+ Cash Sales',
              'KSh ${s.totalCashSales.toStringAsFixed(2)}'),
          _row('- Refunds',
              'KSh ${s.refundsTotal.toStringAsFixed(2)}'),
          if (s.cashExpenses > 0)
            _row('- Cash Expenses',
                'KSh ${s.cashExpenses.toStringAsFixed(2)}'),
          Divider(),
          _row(
            'Expected Cash',
            'KSh ${(s.expectedCash ?? 0).toStringAsFixed(2)}',
            bold: true,
          ),
          _row(
            'Cash Counted',
            'KSh ${(s.closingCashCounted ?? 0).toStringAsFixed(2)}',
          ),
          SizedBox(height: 8),
          Container(
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.1),
              border: Border.all(color: statusColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isShort ? 'SHORT' : (isOver ? 'OVER' : 'BALANCED'),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'KSh ${overShort.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          if (s.notes != null && s.notes!.isNotEmpty) ...[
            Divider(height: 24),
            _section('Notes'),
            Text(s.notes!, style: TextStyle(fontSize: 13)),
          ],
          SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text('Close'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // HELPERS  (reconstructed — matches original usage)
  // ------------------------------------------------------------
  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h}h ${m}m';
  }

  Widget _section(String title) {
    return Padding(
      padding: EdgeInsets.only(bottom: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.grey[600],
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(color: Colors.grey[700], fontSize: 13)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontSize: 13)),
          Text(v,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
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

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Z-Report / Shift'),
        actions: [
          IconButton(icon: Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.all(12),
                children: [
                  if (_currentShift != null)
                    _buildCurrentShiftCard(_currentShift!)
                  else
                    _buildNoShiftCard(),
                  SizedBox(height: 20),
                  if (_history.isNotEmpty) ...[
                    Text('Shift History',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    ..._history.map((s) => Card(
                          margin: EdgeInsets.symmetric(vertical: 3),
                          child: ListTile(
                            dense: true,
                            title: Text('Shift #${s.id} — ${s.cashierName ?? "?"}'),
                            subtitle: Text(
                              '${DateFormat("dd MMM HH:mm").format(s.openedAt)}'
                              '${s.closedAt != null ? " → ${DateFormat("HH:mm").format(s.closedAt!)}" : " (open)"}'
                              ' • KSh ${s.totalSales.toStringAsFixed(0)}',
                            ),
                            trailing: s.status == "CLOSED"
                                ? IconButton(
                                    icon: Icon(Icons.visibility, size: 18),
                                    onPressed: () => _showZReport(s),
                                  )
                                : null,
                          ),
                        )),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildCurrentShiftCard(ShiftReport s) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule,
                    color: s.isOpen ? Colors.green : Colors.grey),
                SizedBox(width: 8),
                Text(
                  s.isOpen ? 'Current Shift — OPEN' : 'Shift #${s.id}',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Spacer(),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: s.isOpen ? Colors.green : Colors.grey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(s.status,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'Opened ${DateFormat("dd MMM HH:mm").format(s.openedAt)}'
              '${s.closedAt != null ? " • Closed ${DateFormat("HH:mm").format(s.closedAt!)}" : ""}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
            Divider(height: 20),
            _row('Total Sales', 'KSh ${s.totalSales.toStringAsFixed(2)}',
                bold: true),
            _row('Cash', 'KSh ${s.totalCashSales.toStringAsFixed(2)}'),
            _row('M-Pesa', 'KSh ${s.totalMpesaSales.toStringAsFixed(2)}'),
            _row('Expenses', 'KSh ${s.totalExpenses.toStringAsFixed(2)}'),
            if (s.expectedCash != null)
              _row('Expected Cash',
                  'KSh ${s.expectedCash!.toStringAsFixed(2)}',
                  bold: true),
            SizedBox(height: 12),
            Row(
              children: [
                if (s.isOpen && !_isAdmin) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: Icon(Icons.receipt_long, size: 18),
                      label: Text('Expense'),
                      onPressed: _logExpenseDialog,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: Icon(Icons.stop_circle, size: 18),
                      label: Text('Close Shift'),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red),
                      onPressed: _closeShiftDialog,
                    ),
                  ),
                ] else
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: Icon(Icons.visibility, size: 18),
                      label: Text('View Z-Report'),
                      onPressed: () => _showZReport(s),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoShiftCard() {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.schedule, size: 48, color: Colors.grey),
            SizedBox(height: 12),
            Text('No active shift',
                style: TextStyle(fontSize: 16, color: Colors.grey[700])),
            SizedBox(height: 6),
            Text(
              _isAdmin
                  ? 'Admins are supervisors and do not open shifts.'
                  : 'Start a shift to track sales, expenses & cash.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            if (!_isAdmin) ...[
              SizedBox(height: 16),
              ElevatedButton.icon(
                icon: Icon(Icons.play_arrow),
                label: Text('Start Shift'),
                onPressed: _openShiftDialog,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
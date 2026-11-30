import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';
import '../models/agent_transaction.dart';
import '../models/cart.dart';
import '../models/customer.dart';
import '../models/drug_class.dart';
import '../models/drug_molecule.dart';
import '../models/product.dart';
import '../models/product_batch.dart';
import '../models/purchase_order.dart';
import '../models/return_refund.dart';
import '../models/sale.dart';
import '../models/shift_report.dart';
import '../models/stock_take.dart';
import '../models/supplier.dart';
import '../models/user.dart';
import '../models/expense.dart';
import '../models/supervisor_overview.dart';

class ApiClient {
  // Set once in main() so 401 responses can bounce to /login.
  static GlobalKey<NavigatorState>? navigatorKey;

  // ============================================================
  // CORE HTTP HELPERS
  // ============================================================
  static String get baseUrl => AppConfig.apiBaseUrl;

  static Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token');
  }

  static Future<Map<String, String>> getHeaders() async {
    final token = await _getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<Map<String, String>> headers() async => getHeaders();

  static void _forceLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('username');
    navigatorKey?.currentState
        ?.pushNamedAndRemoveUntil('/login', (route) => false);
  }

  static Uri _uri(String path) {
    if (path.startsWith('http')) return Uri.parse(path);
    return Uri.parse('$baseUrl$path');
  }

  static Future<dynamic> get(String path, {Map<String, String>? query}) async {
    var uri = _uri(path);
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {
        ...uri.queryParameters,
        ...query,
      });
    }
    final response = await http.get(uri, headers: await getHeaders());
    return _handle(response);
  }

  static Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final response = await http.post(
      _uri(path),
      headers: await getHeaders(),
      body: jsonEncode(body),
    );
    return _handle(response);
  }

  /// For endpoints whose request body is a bare JSON array
  /// (e.g. POST /products/bulk_import).
  static Future<dynamic> postList(String path, List body) async {
    final response = await http.post(
      _uri(path),
      headers: await getHeaders(),
      body: jsonEncode(body),
    );
    return _handle(response);
  }

  static Future<dynamic> put(String path, Map<String, dynamic> body) async {
    final response = await http.put(
      _uri(path),
      headers: await getHeaders(),
      body: jsonEncode(body),
    );
    return _handle(response);
  }

  static Future<dynamic> delete(String path) async {
    final response = await http.delete(_uri(path), headers: await getHeaders());
    return _handle(response);
  }

  static dynamic _handle(http.Response response) {
    // Force logout on expired/invalid token.
    if (response.statusCode == 401) {
      _forceLogout();
      throw ApiException(401, 'Session expired. Please log in again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      try {
        return jsonDecode(response.body);
      } catch (_) {
        return response.body;
      }
    }
    String message = 'Request failed (${response.statusCode})';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['detail'] != null) {
        final d = decoded['detail'];
        message = d is String ? d : d.toString();
      }
    } catch (_) {}
    throw ApiException(response.statusCode, message);
  }

  // ============================================================
  // AUTH
  // ============================================================
  static Future<Map<String, dynamic>> login(
    String username,
    String password,
  ) async {
    final data = await post('/auth/login', {
      'username': username,
      'password': password,
    });
    return data as Map<String, dynamic>;
  }

  // ============================================================
  // USERS
  // ============================================================
  static Future<List<User>> fetchUsers() async {
    final data = await get('/users/');
    return (data as List)
        .map((e) => User.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<User> createUser({
    required String username,
    required String password,
    required String role,
    String? fullName,
    String? phone,
  }) async {
    final data = await post('/users/', {
      'username': username,
      'password': password,
      'role': role,
      'full_name': fullName,
      'phone': phone,
    });
    return User.fromJson(data as Map<String, dynamic>);
  }

  static Future<User> getMe() async {
    final data = await get('/users/me');
    return User.fromJson(data as Map<String, dynamic>);
  }

  static Future<User> updateMyProfile({
    String? fullName,
    String? phone,
  }) async {
    final data = await put('/users/me', {
      'full_name': fullName,
      'phone': phone,
    });
    return User.fromJson(data as Map<String, dynamic>);
  }

  static Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await post('/users/change_password', {
      'old_password': oldPassword,
      'new_password': newPassword,
    });
  }

  // ============================================================
  // PRODUCTS
  // ============================================================
  static Future<List<Product>> fetchProducts({
    String? search,
    String? category,
    String? supplier,
  }) async {
    final query = <String, String>{};
    if (search != null && search.isNotEmpty) query['search'] = search;
    if (category != null && category.isNotEmpty) query['category'] = category;
    if (supplier != null && supplier.isNotEmpty) query['supplier'] = supplier;

    final data = await get('/products/', query: query);
    return (data as List)
        .map((e) => Product.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<Product>> fetchProductsBySupplier(String supplier) async {
    return fetchProducts(supplier: supplier);
  }

  static Future<Product?> fetchProductByBarcode(String barcode) async {
    try {
      final data = await get('/products/barcode/$barcode');
      return Product.fromJson(data as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  static Future<Product> createProduct({
    required String name,
    required String category,
    required double buyingPrice,
    required double price,
    required int quantity,
    required int reorderLevel,
    String? barcode,
    String? supplier,
    String? supplierInvoice,
    bool vatApplicable = true,
    bool controlled = false,
    int maxAllowed = 0,
    int? moleculeId,
  }) async {
    final data = await post('/products/', {
      'name': name,
      'category': category,
      'buying_price': buyingPrice,
      'price': price,
      'quantity': quantity,
      'reorder_level': reorderLevel,
      'barcode': barcode,
      'supplier': supplier,
      'supplier_invoice': supplierInvoice,
      'vat_applicable': vatApplicable,
      'controlled': controlled,
      'max_allowed': maxAllowed,
      'molecule_id': moleculeId,
    });
    return Product.fromJson(data as Map<String, dynamic>);
  }

  static Future<Product> updateProduct({
    required int productId,
    required String name,
    required String category,
    required double buyingPrice,
    required double price,
    required int quantity,
    required int reorderLevel,
    String? barcode,
    String? supplier,
    String? supplierInvoice,
    bool vatApplicable = true,
    bool controlled = false,
    int maxAllowed = 0,
    bool isActive = true,
    int? moleculeId,
  }) async {
    final data = await put('/products/$productId', {
      'name': name,
      'category': category,
      'buying_price': buyingPrice,
      'price': price,
      'quantity': quantity,
      'reorder_level': reorderLevel,
      'barcode': barcode,
      'supplier': supplier,
      'supplier_invoice': supplierInvoice,
      'vat_applicable': vatApplicable,
      'controlled': controlled,
      'max_allowed': maxAllowed,
      'is_active': isActive,
      'molecule_id': moleculeId,
    });
    return Product.fromJson(data as Map<String, dynamic>);
  }

  static Future<void> deleteProduct(int productId) async {
    await delete('/products/$productId');
  }

  static Future<Product> stockIn({
    required int productId,
    required int quantity,
    double? buyingPrice,
    double? sellingPrice,
  }) async {
    final query = <String, String>{'quantity': quantity.toString()};
    if (buyingPrice != null) query['buying_price'] = buyingPrice.toString();
    if (sellingPrice != null) query['selling_price'] = sellingPrice.toString();

    final data = await post(
      '/products/$productId/stock_in?${_encodeQuery(query)}',
      {},
    );
    return Product.fromJson(data as Map<String, dynamic>);
  }

  static Future<Product> stockOut({
    required int productId,
    required int quantity,
    String? note,
  }) async {
    final query = <String, String>{
      'quantity': quantity.toString(),
      if (note != null) 'note': note,
    };
    final data = await post(
      '/products/$productId/stock_out?${_encodeQuery(query)}',
      {},
    );
    return Product.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<ProductBatch>> fetchBatches(int productId) async {
    final data = await get('/products/$productId/batches');
    return (data as List)
        .map((e) => ProductBatch.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<Map<String, dynamic>>> fetchLowStock() async {
    final data = await get('/products/low_stock');
    return (data as List).cast<Map<String, dynamic>>();
  }

  // ============================================================
  // BULK IMPORT  (body is a bare JSON array — matches backend)
  // ============================================================
  static Future<Map<String, dynamic>> bulkImportProducts(
    List<Map<String, dynamic>> items,
  ) async {
    final data = await postList('/products/bulk_import', items);
    return data as Map<String, dynamic>;
  }

  // ============================================================
  // SALES
  // ============================================================
  static Future<Sale> createSale({
    required List<SaleItem> items,
    required String paymentMethod,
    double discount = 0,
    String? customerName,
    String? customerPhone,
  }) async {
    final payload = {
      'items': items.map((i) => i.toJson()).toList(),
      'payment_method': paymentMethod,
      'discount': discount,
      'customer_name': customerName,
      'customer_phone': customerPhone,
    };
    final data = await post('/sales/', payload);
    return Sale.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<Sale>> fetchSales({
    String? search,
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, String>{};
    if (search != null && search.isNotEmpty) query['search'] = search;
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;

    final data = await get('/sales/', query: query);
    return (data as List)
        .map((e) => Sale.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Sale> fetchSale(int saleId) async {
    final data = await get('/sales/$saleId');
    return Sale.fromJson(data as Map<String, dynamic>);
  }

  static String getReceiptUrl(int saleId) {
    return '$baseUrl/sales/$saleId/receipt';
  }

  // ============================================================
  // CARTS
  // ============================================================
  static Future<Cart> createCart(List<CartItemCreate> items) async {
    final data = await post('/carts/', {
      'items': items.map((i) => i.toJson()).toList(),
    });
    return Cart.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<Cart>> fetchPendingCarts() async {
    final data = await get('/carts/pending');
    return (data as List)
        .map((e) => Cart.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Cart> fetchCart(int cartId) async {
    final data = await get('/carts/$cartId');
    return Cart.fromJson(data as Map<String, dynamic>);
  }

  static Future<Sale> completeCart(
    int cartId, {
    required String paymentMethod,
    double discount = 0,
    String? customerName,
    String? customerPhone,
  }) async {
    final query = <String, String>{
      'payment_method': paymentMethod,
      'discount': discount.toString(),
      if (customerName != null) 'customer_name': customerName,
      if (customerPhone != null) 'customer_phone': customerPhone,
    };
    final data = await post(
      '/carts/$cartId/complete?${_encodeQuery(query)}',
      {},
    );
    return Sale.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // EXPENSES
  // ============================================================
  static Future<List<Expense>> fetchExpenses({
    String? fromDate,
    String? toDate,
    String? category,
    int? shiftId,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    if (category != null) query['category'] = category;
    if (shiftId != null) query['shift_id'] = shiftId.toString();
    final data = await get('/expenses/', query: query);
    return (data as List)
        .map((e) => Expense.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Expense> createExpense({
    required String category,
    required double amount,
    String paymentMethod = 'Cash',
    String? description,
    String? reference,
    int? shiftId,
  }) async {
    final data = await post('/expenses/', {
      'category': category,
      'amount': amount,
      'payment_method': paymentMethod,
      'description': description,
      'reference': reference,
      'shift_id': shiftId,
    });
    return Expense.fromJson(data as Map<String, dynamic>);
  }

  static Future<void> deleteExpense(int expenseId) async {
    await delete('/expenses/$expenseId');
  }

  static Future<List<String>> fetchExpenseCategories() async {
    final data = await get('/expenses/categories');
    return (data as List).cast<String>();
  }

  static Future<Map<String, dynamic>> fetchDailyExpenses({
    String? onDate,
  }) async {
    final query = <String, String>{};
    if (onDate != null) query['on_date'] = onDate;
    final data = await get('/expenses/daily', query: query);
    return data as Map<String, dynamic>;
  }

  // ============================================================
  // SUPERVISOR
  // ============================================================
  static Future<SupervisorOverview> fetchSupervisorOverview() async {
    final data = await get('/shifts/supervisor/overview');
    return SupervisorOverview.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // AGENT TRANSACTIONS
  // ============================================================
  static Future<List<AgentTransaction>> fetchAgentTransactions() async {
    final data = await get('/agent/transactions/');
    return (data as List)
        .map((e) => AgentTransaction.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<AgentTransaction> createAgentTransaction({
    required String provider,
    required String transactionType,
    required double amount,
    String? customerPhone,
    String? reference,
  }) async {
    final data = await post('/agent/transactions/', {
      'provider': provider,
      'transaction_type': transactionType,
      'amount': amount,
      'customer_phone': customerPhone,
      'reference': reference,
    });
    return AgentTransaction.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // CUSTOMERS & VISITS
  // ============================================================
  static Future<List<Customer>> fetchCustomers({String? search}) async {
    final query = <String, String>{};
    if (search != null && search.isNotEmpty) query['search'] = search;
    final data = await get('/customers/', query: query);
    return (data as List)
        .map((e) => Customer.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Customer> createCustomer({
    required String name,
    String? phone,
    int? age,
    String? gender,
    String? address,
  }) async {
    final data = await post('/customers/', {
      'name': name,
      'phone': phone,
      'age': age,
      'gender': gender,
      'address': address,
    });
    return Customer.fromJson(data as Map<String, dynamic>);
  }

  static Future<CustomerVisit> recordVisit({
    int? customerId,
    String? notes,
  }) async {
    final data = await post('/customers/visits', {
      'customer_id': customerId,
      'notes': notes,
    });
    return CustomerVisit.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<CustomerVisit>> fetchVisits({
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    final data = await get('/customers/visits', query: query);
    return (data as List)
        .map((e) => CustomerVisit.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ============================================================
  // SUPPLIERS
  // ============================================================
  static Future<List<Supplier>> fetchSuppliers() async {
    final data = await get('/suppliers/');
    return (data as List)
        .map((e) => Supplier.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Supplier> createSupplier({
    required String name,
    String? phone,
    String? email,
    String? address,
  }) async {
    final data = await post('/suppliers/', {
      'name': name,
      'phone': phone,
      'email': email,
      'address': address,
    });
    return Supplier.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // PURCHASE ORDERS
  // ============================================================
  static Future<List<PurchaseOrder>> fetchPurchaseOrders() async {
    final data = await get('/purchase-orders/');
    return (data as List)
        .map((e) => PurchaseOrder.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<PurchaseOrder> receivePurchaseOrder({
    required int orderId,
    required List<Map<String, dynamic>> items,
  }) async {
    final data = await post('/purchase-orders/$orderId/receive', {
      'items': items,
    });
    return PurchaseOrder.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // RETURNS
  // ============================================================
  static Future<List<ReturnRefund>> fetchReturns() async {
    final data = await get('/returns/');
    return (data as List)
        .map((e) => ReturnRefund.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<ReturnRefund> createReturn({
    required int originalSaleId,
    required List<Map<String, dynamic>> items,
    String? reason,
  }) async {
    final data = await post('/returns/', {
      'original_sale_id': originalSaleId,
      'items': items,
      'reason': reason,
    });
    return ReturnRefund.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // DRUG CLASSES & MOLECULES
  // ============================================================
  static Future<List<DrugClass>> fetchDrugClasses() async {
    final data = await get('/drugs/classes');
    return (data as List)
        .map((e) => DrugClass.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<DrugClass> createDrugClass(String name) async {
    final data = await post('/drugs/classes', {'name': name});
    return DrugClass.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<DrugMolecule>> fetchDrugMolecules(int classId) async {
    final data = await get('/drugs/classes/$classId/molecules');
    return (data as List)
        .map((e) => DrugMolecule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<DrugMolecule> createDrugMolecule({
    required int classId,
    required String name,
  }) async {
    final data = await post('/drugs/molecules', {
      'class_id': classId,
      'name': name,
    });
    return DrugMolecule.fromJson(data as Map<String, dynamic>);
  }

  // ============================================================
  // PRESCRIPTIONS
  // ============================================================
  static Future<Map<String, dynamic>> uploadPrescription({
    required int saleItemId,
    required String filePath,
  }) async {
    final uri = _uri('/prescriptions/upload/$saleItemId');
    final request = http.MultipartRequest('POST', uri);

    final token = await _getToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.files.add(await http.MultipartFile.fromPath('file', filePath));

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw ApiException(
      response.statusCode,
      'Upload failed: ${response.body}',
    );
  }
    // ============================================================
  // AI — INVOICE EXTRACTION
  // ============================================================
   static Future<Map<String, dynamic>> extractInvoice(Uint8List bytes, String filename) async {
    final uri = _uri('/ai/extract-invoice');
    final request = http.MultipartRequest('POST', uri);

    final token = await _getToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    
    // Use fromBytes instead of fromPath for Web compatibility
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    String msg = 'Extraction failed (${response.statusCode})';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['detail'] != null) {
        msg = decoded['detail'].toString();
      }
    } catch (_) {}
    throw ApiException(response.statusCode, msg);
  }

  // ============================================================
  // REPORTS
  // ============================================================
  static Future<Map<String, dynamic>> fetchDailySummary() async {
    final data = await get('/reports/daily_summary');
    return data as Map<String, dynamic>;
  }

  static Future<List<Map<String, dynamic>>> fetchAgentSummary({
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    final data = await get('/reports/agent_summary', query: query);
    return (data as List).cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> fetchProfitLoss({
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    final data = await get('/reports/profit_loss', query: query);
    return data as Map<String, dynamic>;
  }

  static Future<List<Map<String, dynamic>>> fetchTopSelling({
    String? fromDate,
    String? toDate,
    int limit = 10,
  }) async {
    final query = <String, String>{'limit': limit.toString()};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    final data = await get('/reports/top_selling', query: query);
    return (data as List).cast<Map<String, dynamic>>();
  }

  static Future<List<Map<String, dynamic>>> fetchDeadStock({
    int daysThreshold = 90,
  }) async {
    final data = await get('/reports/dead_stock', query: {
      'days_threshold': daysThreshold.toString(),
    });
    return (data as List).cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> fetchStockValuation() async {
    final data = await get('/reports/stock_valuation');
    return data as Map<String, dynamic>;
  }

  static Future<List<Map<String, dynamic>>> fetchExpiryAlerts({
    int days = 90,
    bool includeExpired = true,
  }) async {
    final data = await get('/reports/expiry_alerts', query: {
      'days': days.toString(),
      'include_expired': includeExpired.toString(),
    });
    return (data as List).cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> fetchExpirySummary() async {
    final data = await get('/reports/expiry_summary');
    return data as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> fetchSalesByCategory({
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate;
    if (toDate != null) query['to_date'] = toDate;
    final data = await get('/reports/sales_by_category', query: query);
    return data as Map<String, dynamic>;
  }

  // ============================================================
  // SHIFT / Z-REPORT
  // ============================================================
  static Future<ShiftReport?> fetchCurrentShift() async {
    final data = await get('/shifts/current');
    final map = data as Map<String, dynamic>;
    if (map['has_shift'] != true || map['shift'] == null) return null;
    return ShiftReport.fromJson(map['shift'] as Map<String, dynamic>);
  }

  static Future<ShiftReport> openShift({
    required double openingFloat,
    String? notes,
  }) async {
    final data = await post('/shifts/open', {
      'opening_float': openingFloat,
      'notes': notes,
    });
    return ShiftReport.fromJson(data as Map<String, dynamic>);
  }

  static Future<ShiftReport> closeShift({
    required int shiftId,
    required double closingCashCounted,
    String? notes,
  }) async {
    final data = await post('/shifts/$shiftId/close', {
      'closing_cash_counted': closingCashCounted,
      'notes': notes,
    });
    return ShiftReport.fromJson(data as Map<String, dynamic>);
  }

  static Future<ShiftReport> fetchShift(int shiftId) async {
    final data = await get('/shifts/$shiftId');
    return ShiftReport.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<ShiftReport>> fetchShiftHistory({int limit = 30}) async {
    final data = await get('/shifts/', query: {'limit': limit.toString()});
    return (data as List)
        .map((e) => ShiftReport.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ============================================================
  // STOCK TAKE
  // ============================================================
  static Future<StockTake> startStockTake({
    String? categoryFilter,
    String? supplierFilter,
    String? notes,
    bool includeZeroStock = true,
  }) async {
    final data = await post('/stock-takes/', {
      'category_filter': categoryFilter,
      'supplier_filter': supplierFilter,
      'notes': notes,
      'include_zero_stock': includeZeroStock,
    });
    return StockTake.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<StockTake>> fetchStockTakes({int limit = 30}) async {
    final data = await get('/stock-takes/', query: {'limit': limit.toString()});
    return (data as List)
        .map((e) => StockTake.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<StockTake> fetchStockTake(int id) async {
    final data = await get('/stock-takes/$id');
    return StockTake.fromJson(data as Map<String, dynamic>);
  }

  static Future<StockTake> submitStockTake({
    required int stockTakeId,
    required List<Map<String, dynamic>> items,
    bool finalize = false,
  }) async {
    final data = await post('/stock-takes/$stockTakeId/submit', {
      'items': items,
      'finalize': finalize,
    });
    return StockTake.fromJson(data as Map<String, dynamic>);
  }

  static Future<StockTake> applyStockTake(int stockTakeId) async {
    final data = await post('/stock-takes/$stockTakeId/apply', {});
    return StockTake.fromJson(data as Map<String, dynamic>);
  }

  static Future<void> cancelStockTake(int stockTakeId) async {
    await delete('/stock-takes/$stockTakeId');
  }

  // ============================================================
  // UTILITIES
  // ============================================================
  static String _encodeQuery(Map<String, String> params) {
    if (params.isEmpty) return '';
    return params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
  }
}

// ============================================================
// EXCEPTION
// ============================================================
class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException(this.statusCode, this.message);

  @override
  String toString() => 'ApiException($statusCode): $message';
}
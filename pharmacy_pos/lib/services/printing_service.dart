import 'package:printing/printing.dart';
import 'package:http/http.dart' as http;
import '../api/api_client.dart';

class PrintingService {
  static Future<void> printReceipt(int saleId) async {
    try {
      final url = ApiClient.getReceiptUrl(saleId);
      final headers = await ApiClient.getHeaders();
      final response = await http.get(Uri.parse(url), headers: headers);
      if (response.statusCode == 200) {
        await Printing.layoutPdf(
          onLayout: (_) async => response.bodyBytes,
          name: 'Receipt_$saleId.pdf',
        );
      } else {
        throw Exception('Failed to fetch receipt');
      }
    } catch (e) {
      rethrow;
    }
  }
}
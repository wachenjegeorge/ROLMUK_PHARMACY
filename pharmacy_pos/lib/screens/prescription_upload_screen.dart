import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../api/api_client.dart';
import '../models/sale.dart';
import '../theme.dart';

class PrescriptionUploadScreen extends StatefulWidget {
  @override
  _PrescriptionUploadScreenState createState() => _PrescriptionUploadScreenState();
}

class _PrescriptionUploadScreenState extends State<PrescriptionUploadScreen> {
  List<Sale> _sales = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales() async {
    setState(() => _loading = true);
    try {
      final response = await ApiClient.get('/sales/');
      final list = response as List;
      setState(() {
        _sales = list.map((e) => Sale.fromJson(e as Map<String, dynamic>)).toList();
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load sales')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _uploadPrescription(Sale sale) async {
    // Find first sale item with a valid id
    SaleItem? targetItem;
    for (var item in sale.items) {
      if (item.id != null) {
        targetItem = item;
        break;
      }
    }

    if (targetItem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No valid sale item to attach prescription')),
      );
      return;
    }

    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() => _loading = true);
    try {
      await ApiClient.uploadPrescription(
        saleItemId: targetItem.id!,  // safe because we checked non-null
        filePath: picked.path,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Prescription uploaded')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Upload Prescriptions')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _sales.isEmpty
              ? Center(child: Text('No sales'))
              : ListView.builder(
                  itemCount: _sales.length,
                  itemBuilder: (ctx, index) {
                    final sale = _sales[index];
                    return ListTile(
                      leading: Icon(Icons.receipt_long),
                      title: Text(sale.invoiceNo),
                      subtitle: Text('Items: ${sale.items.length}'),
                      trailing: IconButton(
                        icon: Icon(Icons.upload_file),
                        onPressed: () => _uploadPrescription(sale),
                      ),
                    );
                  },
                ),
    );
  }
}
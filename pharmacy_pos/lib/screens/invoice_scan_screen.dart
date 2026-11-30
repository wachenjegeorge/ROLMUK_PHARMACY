import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../api/api_client.dart';
import '../theme.dart';
import '../widgets/app_widgets.dart';

class InvoiceScanScreen extends StatefulWidget {
  const InvoiceScanScreen({Key? key}) : super(key: key);

  @override
  State<InvoiceScanScreen> createState() => _InvoiceScanScreenState();
}

class _InvoiceScanScreenState extends State<InvoiceScanScreen> {
  XFile? _image;
  Uint8List? _imageBytes;
  bool _processing = false;
  Map<String, dynamic>? _result;

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 88,
    );
    if (picked == null) return;
    
    final bytes = await picked.readAsBytes();
    setState(() {
      _image = picked;
      _imageBytes = bytes;
      _result = null;
    });
    await _extract();
  }

  Future<void> _extract() async {
    if (_imageBytes == null) return;
    setState(() => _processing = true);
    try {
      final result = await ApiClient.extractInvoice(_imageBytes!, _image!.name);
      if (!mounted) return;
      setState(() => _result = result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Extraction failed: $e'), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _confirmAndReturn() {
    final items = (_result?['items'] as List? ?? []).cast<Map<String, dynamic>>();
    Navigator.pop(context, {
      'supplier_name': _result?['supplier_name'],
      'invoice_number': _result?['invoice_number'],
      'items': items,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Supplier Invoice')),
      body: LoadingOverlay(
        visible: _processing,
        message: 'Reading invoice with AI…',
        child: _imageBytes == null ? _buildStart() : _buildPreview(),
      ),
    );
  }

  Widget _buildStart() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.document_scanner, size: 48, color: AppTheme.primary),
            ),
            const SizedBox(height: AppTheme.s16),
            const Text(
              'Snap the supplier invoice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppTheme.s8),
            const Text(
              'AI will read the line items and pre-fill your sheet.\nReview before saving.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: AppTheme.s24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.camera_alt),
                label: const Text('Take Photo'),
                onPressed: () => _pick(ImageSource.camera),
              ),
            ),
            const SizedBox(height: AppTheme.s12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_library),
                label: const Text('Choose from Gallery'),
                onPressed: () => _pick(ImageSource.gallery),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final items = (_result?['items'] as List? ?? []).cast<Map<String, dynamic>>();
    final warnings = (_result?['warnings'] as List? ?? []).cast<String>();
    final confidence = (_result?['confidence'] as num?)?.toDouble() ?? 0.0;
    final supplier = _result?['supplier_name'] as String?;
    final invoice = _result?['invoice_number'] as String?;

    return Column(
      children: [
        Container(
          height: 140,
          width: double.infinity,
          color: Colors.black12,
          child: Image.memory(_imageBytes!, fit: BoxFit.contain), // Fixed for Web
        ),
        Expanded(
          child: _result == null
              ? const Center(child: Text('Waiting…'))
              : ListView(
                  padding: const EdgeInsets.all(AppTheme.s16),
                  children: [
                    if (supplier != null || invoice != null)
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(AppTheme.s12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (supplier != null)
                                Text('Supplier: $supplier',
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                              if (invoice != null)
                                Text('Invoice: $invoice',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(
                                    confidence >= 0.8
                                        ? Icons.verified
                                        : (confidence >= 0.5 ? Icons.warning_amber : Icons.error_outline),
                                    size: 16,
                                    color: confidence >= 0.8
                                        ? AppTheme.success
                                        : (confidence >= 0.5 ? AppTheme.warning : AppTheme.danger),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Confidence ${(confidence * 100).toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: AppTheme.s16),
                    SectionHeader(title: 'Extracted items (${items.length})'),
                    if (items.isEmpty)
                      const InfoBanner(
                        icon: Icons.info_outline,
                        title: 'No items found',
                        message: 'Try a clearer photo, or fill the sheet manually.',
                      ),
                    ...items.asMap().entries.map((e) {
                      final i = e.key;
                      final item = e.value;
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: AppTheme.primary.withOpacity(0.12),
                            child: Text('${i + 1}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.primary)),
                          ),
                          title: Text(item['product_name'] as String? ?? '—',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            'Qty ${item['quantity']}  •  Buy ${item['buying_price']}  •  '
                            'Exp ${item['expiry_date'] ?? '—'}  •  ${item['category']}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      );
                    }),
                    if (warnings.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.s16),
                      const SectionHeader(title: 'Warnings'),
                      ...warnings.map((w) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.warning_amber,
                                    size: 14, color: AppTheme.warning),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(w,
                                      style: const TextStyle(
                                          fontSize: 11, color: AppTheme.textSecondary)),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ],
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.s12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(ImageSource.gallery),
                    child: const Text('Retake'),
                  ),
                ),
                const SizedBox(width: AppTheme.s12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.check),
                    label: Text('Use ${items.length} item(s)'),
                    onPressed: items.isEmpty ? null : _confirmAndReturn,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
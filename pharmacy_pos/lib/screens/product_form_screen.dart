import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../models/product.dart';
import '../models/drug_class.dart';
import '../models/drug_molecule.dart';
import '../models/supplier.dart'; // Added for the dropdown
import '../theme.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? product;
  const ProductFormScreen({Key? key, this.product}) : super(key: key);

  @override
  _ProductFormScreenState createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _supplierInvoiceController = TextEditingController();
  final _buyingPriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  final _quantityController = TextEditingController();
  final _reorderLevelController = TextEditingController();
  final _maxAllowedController = TextEditingController();

  String _category = 'Drug';
  bool _vatApplicable = true;
  bool _controlled = false;
  bool _isActive = true;
  bool _loading = false;

  // Supplier State
  List<Supplier> _suppliers = [];
  String? _selectedSupplier;

  // Drug Class State
  List<DrugClass> _drugClasses = [];
  List<DrugMolecule> _drugMolecules = [];
  int? _selectedClassId;
  int? _selectedMoleculeId;

  @override
  void initState() {
    super.initState();
    _loadDrugClasses();
    _loadSuppliers();

    if (widget.product != null) {
      final p = widget.product!;
      _nameController.text = p.name;
      _barcodeController.text = p.barcode ?? '';
      _supplierInvoiceController.text = p.supplierInvoice ?? '';
      _buyingPriceController.text = p.buyingPrice.toStringAsFixed(2);
      _sellingPriceController.text = p.price.toStringAsFixed(2);
      _quantityController.text = p.quantity.toString();
      _reorderLevelController.text = p.reorderLevel.toString();
      _maxAllowedController.text = p.maxAllowed.toString();
      _category = p.category;
      _vatApplicable = p.vatApplicable;
      _controlled = p.controlled;
      _isActive = p.isActive;
      _selectedSupplier = p.supplier; // Pre-select existing supplier
      _selectedMoleculeId = p.moleculeId;
    }
  }

  Future<void> _loadSuppliers() async {
    try {
      final suppliers = await ApiClient.fetchSuppliers();
      setState(() {
        _suppliers = suppliers;
      });
    } catch (e) {
      // ignore
    }
  }

  Future<void> _loadDrugClasses() async {
    try {
      final classes = await ApiClient.fetchDrugClasses();
      setState(() => _drugClasses = classes);
    } catch (e) {
      // ignore
    }
  }

  Future<void> _loadMolecules(int classId) async {
    try {
      final molecules = await ApiClient.fetchDrugMolecules(classId);
      setState(() => _drugMolecules = molecules);
    } catch (e) {
      // ignore
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      if (widget.product == null) {
        await ApiClient.createProduct(
          name: _nameController.text,
          category: _category,
          buyingPrice: double.parse(_buyingPriceController.text),
          price: double.parse(_sellingPriceController.text),
          quantity: int.parse(_quantityController.text),
          reorderLevel: int.parse(_reorderLevelController.text),
          barcode: _barcodeController.text.isEmpty ? null : _barcodeController.text,
          supplier: _selectedSupplier, // Use the dropdown value
          supplierInvoice: _supplierInvoiceController.text.isEmpty ? null : _supplierInvoiceController.text,
          vatApplicable: _vatApplicable,
          controlled: _controlled,
          maxAllowed: int.parse(_maxAllowedController.text.isEmpty ? '0' : _maxAllowedController.text),
          moleculeId: _selectedMoleculeId,
        );
      } else {
        await ApiClient.updateProduct(
          productId: widget.product!.id,
          name: _nameController.text,
          category: _category,
          buyingPrice: double.parse(_buyingPriceController.text),
          price: double.parse(_sellingPriceController.text),
          quantity: int.parse(_quantityController.text),
          reorderLevel: int.parse(_reorderLevelController.text),
          barcode: _barcodeController.text.isEmpty ? null : _barcodeController.text,
          supplier: _selectedSupplier, // Use the dropdown value
          supplierInvoice: _supplierInvoiceController.text.isEmpty ? null : _supplierInvoiceController.text,
          vatApplicable: _vatApplicable,
          controlled: _controlled,
          maxAllowed: int.parse(_maxAllowedController.text.isEmpty ? '0' : _maxAllowedController.text),
          moleculeId: _selectedMoleculeId,
          isActive: _isActive,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save product: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Add Product' : 'Edit Product'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Product Name *'),
                    validator: (v) => v!.isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  
                  DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: ['Drug', 'Agrovet', 'Other']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setState(() => _category = v!),
                  ),
                  const SizedBox(height: 12),

                  // Supplier Dropdown (Fixed)
                  DropdownButtonFormField<String>(
                    value: _selectedSupplier,
                    decoration: const InputDecoration(labelText: 'Supplier'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      ..._suppliers.map((s) => DropdownMenuItem(
                            value: s.name,
                            child: Text(s.name),
                          )),
                    ],
                    onChanged: (val) {
                      setState(() => _selectedSupplier = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _supplierInvoiceController,
                    decoration: const InputDecoration(labelText: 'Supplier Invoice No.'),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _buyingPriceController,
                          decoration: const InputDecoration(labelText: 'Buying Price *'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _sellingPriceController,
                          decoration: const InputDecoration(labelText: 'Selling Price *'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _quantityController,
                          decoration: const InputDecoration(labelText: 'Quantity *'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _reorderLevelController,
                          decoration: const InputDecoration(labelText: 'Reorder Level'),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _maxAllowedController,
                          decoration: const InputDecoration(labelText: 'Max Allowed'),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _barcodeController,
                    decoration: const InputDecoration(labelText: 'Barcode'),
                  ),
                  const SizedBox(height: 12),

                  // Drug Class / Molecule Section
                  if (_category == 'Drug') ...[
                    DropdownButtonFormField<int>(
                      value: _selectedClassId,
                      decoration: const InputDecoration(labelText: 'Drug Class'),
                      items: _drugClasses.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedClassId = val;
                          _selectedMoleculeId = null;
                          _drugMolecules = [];
                        });
                        if (val != null) _loadMolecules(val);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _selectedMoleculeId,
                      decoration: const InputDecoration(labelText: 'Molecule'),
                      items: _drugMolecules.map((m) => DropdownMenuItem(value: m.id, child: Text(m.name))).toList(),
                      onChanged: (val) => setState(() => _selectedMoleculeId = val),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Toggles
                  SwitchListTile(
                    title: const Text('VAT Applicable (16%)'),
                    value: _vatApplicable,
                    onChanged: (v) => setState(() => _vatApplicable = v),
                  ),
                  SwitchListTile(
                    title: const Text('Controlled Drug'),
                    value: _controlled,
                    onChanged: (v) => setState(() => _controlled = v),
                  ),
                  if (widget.product != null)
                    SwitchListTile(
                      title: const Text('Active Product'),
                      value: _isActive,
                      onChanged: (v) => setState(() => _isActive = v),
                    ),
                  
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _save,
                    child: Text(widget.product == null ? 'Save Product' : 'Update Product'),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}

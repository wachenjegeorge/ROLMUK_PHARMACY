import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../models/product.dart';
import '../models/drug_class.dart';
import '../models/drug_molecule.dart';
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
  final _supplierController = TextEditingController();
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

  List<DrugClass> _drugClasses = [];
  List<DrugMolecule> _drugMolecules = [];
  int? _selectedClassId;
  int? _selectedMoleculeId;

  @override
  void initState() {
    super.initState();
    _loadDrugClasses();
    if (widget.product != null) {
      final p = widget.product!;
      _nameController.text = p.name;
      _barcodeController.text = p.barcode ?? '';
      _supplierController.text = p.supplier ?? '';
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
      _selectedMoleculeId = p.moleculeId;
      if (p.moleculeId != null) {
        // We would need to fetch molecule's class to set _selectedClassId
        // For simplicity, we won't set class here; user can reselect
      }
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
          supplier: _supplierController.text.isEmpty ? null : _supplierController.text,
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
          supplier: _supplierController.text.isEmpty ? null : _supplierController.text,
          supplierInvoice: _supplierInvoiceController.text.isEmpty ? null : _supplierInvoiceController.text,
          vatApplicable: _vatApplicable,
          controlled: _controlled,
          maxAllowed: int.parse(_maxAllowedController.text.isEmpty ? '0' : _maxAllowedController.text),
          isActive: _isActive,
          moleculeId: _selectedMoleculeId,
        );
      }
      Navigator.pop(context, true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save product')),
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
        actions: [
          if (widget.product != null)
            IconButton(
              icon: Icon(Icons.delete),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Deactivate Product'),
                    content: Text('Are you sure? This will hide the product from active list.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
                      ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Deactivate')),
                    ],
                  ),
                );
                if (confirm == true) {
                  try {
                    await ApiClient.deleteProduct(widget.product!.id);
                    Navigator.pop(context, true);
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to deactivate')),
                    );
                  }
                }
              },
            ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameController,
                      decoration: InputDecoration(labelText: 'Brand Name'),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _category,
                      decoration: InputDecoration(labelText: 'Category'),
                      items: ['Drug', 'Agrovet', 'Other']
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          _category = v!;
                          if (_category != 'Drug') {
                            _selectedClassId = null;
                            _selectedMoleculeId = null;
                            _drugMolecules = [];
                          }
                        });
                      },
                    ),
                    SizedBox(height: 8),
                    if (_category == 'Drug') ...[
                      DropdownButtonFormField<int?>(
                        value: _selectedClassId,
                        decoration: InputDecoration(labelText: 'Drug Class'),
                        items: _drugClasses
                            .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                            .toList(),
                        onChanged: (value) {
                          setState(() {
                            _selectedClassId = value;
                            _selectedMoleculeId = null;
                            _drugMolecules = [];
                          });
                          if (value != null) {
                            _loadMolecules(value);
                          }
                        },
                      ),
                      SizedBox(height: 8),
                      DropdownButtonFormField<int?>(
                        value: _selectedMoleculeId,
                        decoration: InputDecoration(labelText: 'Molecule'),
                        items: _drugMolecules
                            .map((m) => DropdownMenuItem(value: m.id, child: Text(m.name)))
                            .toList(),
                        onChanged: (value) => setState(() => _selectedMoleculeId = value),
                      ),
                    ],
                    SizedBox(height: 8),
                    TextFormField(
                      controller: _barcodeController,
                      decoration: InputDecoration(labelText: 'Barcode (optional)'),
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _buyingPriceController,
                            decoration: InputDecoration(labelText: 'Buying Price'),
                            keyboardType: TextInputType.numberWithOptions(decimal: true),
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _sellingPriceController,
                            decoration: InputDecoration(labelText: 'Selling Price'),
                            keyboardType: TextInputType.numberWithOptions(decimal: true),
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _quantityController,
                            decoration: InputDecoration(labelText: 'Quantity'),
                            keyboardType: TextInputType.number,
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _reorderLevelController,
                            decoration: InputDecoration(labelText: 'Reorder Level'),
                            keyboardType: TextInputType.number,
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    TextFormField(
                      controller: _supplierController,
                      decoration: InputDecoration(labelText: 'Supplier (optional)'),
                    ),
                    SizedBox(height: 8),
                    TextFormField(
                      controller: _supplierInvoiceController,
                      decoration: InputDecoration(labelText: 'Supplier Invoice (optional)'),
                    ),
                    SizedBox(height: 8),
                    SwitchListTile(
                      title: Text('VAT Applicable'),
                      value: _vatApplicable,
                      onChanged: (v) => setState(() => _vatApplicable = v),
                    ),
                    SwitchListTile(
                      title: Text('Controlled Drug'),
                      value: _controlled,
                      onChanged: (v) => setState(() => _controlled = v),
                    ),
                    if (_controlled)
                      TextFormField(
                        controller: _maxAllowedController,
                        decoration: InputDecoration(labelText: 'Max Allowed per Patient'),
                        keyboardType: TextInputType.number,
                      ),
                    if (widget.product != null)
                      SwitchListTile(
                        title: Text('Active'),
                        value: _isActive,
                        onChanged: (v) => setState(() => _isActive = v),
                      ),
                    SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _save,
                      child: Text('Save Product'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
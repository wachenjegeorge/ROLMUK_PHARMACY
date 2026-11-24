import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../models/drug_class.dart';
import '../models/drug_molecule.dart';
import '../theme.dart';

class DrugManagementScreen extends StatefulWidget {
  @override
  _DrugManagementScreenState createState() => _DrugManagementScreenState();
}

class _DrugManagementScreenState extends State<DrugManagementScreen> {
  List<DrugClass> _classes = [];
  List<DrugMolecule> _molecules = [];
  int? _selectedClassId;
  bool _loading = true;
  final _classNameController = TextEditingController();
  final _moleculeNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() => _loading = true);
    try {
      final classes = await ApiClient.fetchDrugClasses();
      setState(() => _classes = classes);
      if (classes.isNotEmpty) {
        _selectedClassId = classes.first.id;
        await _loadMolecules();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load classes')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadMolecules() async {
    if (_selectedClassId == null) return;
    setState(() => _loading = true);
    try {
      final molecules = await ApiClient.fetchDrugMolecules(_selectedClassId!);
      setState(() => _molecules = molecules);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load molecules')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _addClass() async {
    if (_classNameController.text.isEmpty) return;
    try {
      await ApiClient.createDrugClass(_classNameController.text);
      _classNameController.clear();
      await _loadClasses();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Class added')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add class')));
    }
  }

  Future<void> _addMolecule() async {
    if (_moleculeNameController.text.isEmpty || _selectedClassId == null) return;
    try {
      await ApiClient.createDrugMolecule(
        classId: _selectedClassId!,
        name: _moleculeNameController.text,
      );
      _moleculeNameController.clear();
      await _loadMolecules();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Molecule added')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add molecule')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Drug Classes & Molecules')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Class selection and add new class
                Padding(
                  padding: EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _selectedClassId,
                          decoration: InputDecoration(labelText: 'Drug Class'),
                          items: _classes.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                          onChanged: (value) {
                            setState(() {
                              _selectedClassId = value;
                              _molecules = [];
                            });
                            _loadMolecules();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _classNameController,
                          decoration: InputDecoration(labelText: 'New Class Name'),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.add),
                        onPressed: _addClass,
                      ),
                    ],
                  ),
                ),
                Divider(),
                // Molecule list and add new molecule
                Expanded(
                  child: _molecules.isEmpty
                      ? Center(child: Text('No molecules found'))
                      : ListView.builder(
                          itemCount: _molecules.length,
                          itemBuilder: (ctx, index) {
                            final mol = _molecules[index];
                            return ListTile(
                              leading: Icon(Icons.medication),
                              title: Text(mol.name),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _moleculeNameController,
                          decoration: InputDecoration(labelText: 'New Molecule Name'),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.add),
                        onPressed: _addMolecule,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
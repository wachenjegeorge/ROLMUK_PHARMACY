class DrugMolecule {
  final int id;
  final int classId;
  final String name;
  DrugMolecule({required this.id, required this.classId, required this.name});
  factory DrugMolecule.fromJson(Map<String, dynamic> json) => DrugMolecule(
    id: json['id'],
    classId: json['class_id'],
    name: json['name'],
  );
}
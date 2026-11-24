class DrugClass {
  final int id;
  final String name;
  DrugClass({required this.id, required this.name});
  factory DrugClass.fromJson(Map<String, dynamic> json) => DrugClass(
    id: json['id'],
    name: json['name'],
  );
}
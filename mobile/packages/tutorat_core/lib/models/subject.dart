// models/subject.dart
class Subject {
  final int id;
  final String name;

  const Subject({
    required this.id,
    required this.name,
  });

  factory Subject.fromJson(Map<String, dynamic> j) {
    return Subject(
      id: j['id'] as int,
      name: j['name'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
  };

  // (Facultatif) pratiques pour Set/contains
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Subject && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Subject($id, $name)';
}

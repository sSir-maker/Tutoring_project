// models/subject.dart
class Subject {
  final int id;
  final String name;
  final int? difficulty;
  final int? demandWindowMinutes;
  final String? level;
  final bool? isActive;

  const Subject({
    required this.id,
    required this.name,
    this.difficulty,
    this.demandWindowMinutes,
    this.level,
    this.isActive,
  });

  factory Subject.fromJson(Map<String, dynamic> j) {
    return Subject(
      id: j['id'] as int,
      name: j['name'] as String,
      difficulty: j['difficulty'] as int?,
      demandWindowMinutes: j['demand_window_minutes'] as int?,
      level: j['level'] as String?,
      isActive: j['is_active'] as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (difficulty != null) 'difficulty': difficulty,
    if (demandWindowMinutes != null) 'demand_window_minutes': demandWindowMinutes,
    if (level != null) 'level': level,
    if (isActive != null) 'is_active': isActive,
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

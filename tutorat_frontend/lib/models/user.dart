class User {
  final int id;
  final String email;
  final bool isTutor;
  final bool isActive;
  final List<Subject>? subjects;
  final double? latitude;
  final double? longitude;
  final double? averageRating;  // Optionnel : pour la recherche
// 👇 NOUVEAUX CHAMPS
  final String? firstName;
  final String? lastName;
  final String? nextExamSubject;
  final DateTime? nextExamDate;


  User({
    required this.id,
    required this.email,
    required this.isTutor,
    required this.isActive,
    this.subjects,
    this.latitude,
    this.longitude,
    this.averageRating,
    this.firstName,   // 👈
    this.lastName, 
    this.nextExamSubject,
    this.nextExamDate,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    
    return User(
      id: json['tutor']?['id'] ?? json['id'],
      email: json['tutor']?['email'] ?? json['email'],
      isTutor: json['tutor']?['is_tutor'] ?? json['is_tutor'],
      isActive: json['tutor']?['is_active'] ?? json['is_active'],
      subjects: json['tutor']?['subjects'] != null
          ? (json['tutor']['subjects'] as List).map((e) => Subject.fromJson(e)).toList()
          : (json['subjects'] != null
              ? (json['subjects'] as List).map((e) => Subject.fromJson(e)).toList()
              : null),
      latitude: (json['tutor']?['latitude'] ?? json['latitude'])?.toDouble(),
      longitude: (json['tutor']?['longitude'] ?? json['longitude'])?.toDouble(),
      // mapping snake_case du backend → camelCase Flutter
      firstName: json['tutor'] ?? json['first_name'],
      lastName: json['tutor'] ?? json['last_name'],
      nextExamSubject: json['tutor'] ?? json['next_exam_subject'],
      nextExamDate: json['tutor'] ?? json['next_exam_date'] != null ? DateTime.parse('next_exam_date') : null,

      averageRating: json['average_rating'] != null
          ? (json['average_rating'] as num).toDouble()
          : null,
    );
  }
}

class Subject {
  final int id;
  final String name;

  Subject({required this.id, required this.name});

  factory Subject.fromJson(Map<String, dynamic> json) {
    return Subject(
      id: json['id'],
      name: json['name'],
    );
  }
}
class TutorSearchResult {
  final User tutor;
  final double distanceKm;
  final double? averageRating;

  TutorSearchResult({required this.tutor, required this.distanceKm, this.averageRating});

  factory TutorSearchResult.fromJson(Map<String, dynamic> json) {
    return TutorSearchResult(
      tutor: User.fromJson(json['tutor']),
      distanceKm: (json['distance_km'] as num).toDouble(),
      averageRating: json['average_rating'] == null ? null : (json['average_rating'] as num).toDouble(),
    );
  }
}

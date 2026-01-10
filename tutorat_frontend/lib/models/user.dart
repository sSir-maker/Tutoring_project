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
    // Extraire les valeurs avec gestion des null
    final tutorData = json['tutor'] as Map<String, dynamic>?;
    final baseData = json;
    
    // Gérer is_tutor (peut être null, donc utiliser ?? false)
    final isTutorValue = tutorData?['is_tutor'] ?? baseData['is_tutor'] ?? false;
    final isTutor = isTutorValue is bool ? isTutorValue : (isTutorValue == true || isTutorValue == 1);
    
    // Gérer is_active (par défaut true si non spécifié)
    final isActiveValue = tutorData?['is_active'] ?? baseData['is_active'] ?? true;
    final isActive = isActiveValue is bool ? isActiveValue : (isActiveValue != false && isActiveValue != 0);
    
    return User(
      id: (tutorData?['id'] ?? baseData['id']) as int,
      email: (tutorData?['email'] ?? baseData['email']) as String,
      isTutor: isTutor,
      isActive: isActive,
      subjects: tutorData?['subjects'] != null
          ? (tutorData!['subjects'] as List).map((e) => Subject.fromJson(e as Map<String, dynamic>)).toList()
          : (baseData['subjects'] != null
              ? (baseData['subjects'] as List).map((e) => Subject.fromJson(e as Map<String, dynamic>)).toList()
              : null),
      latitude: (tutorData?['latitude'] ?? baseData['latitude']) != null 
          ? ((tutorData?['latitude'] ?? baseData['latitude']) as num).toDouble() 
          : null,
      longitude: (tutorData?['longitude'] ?? baseData['longitude']) != null
          ? ((tutorData?['longitude'] ?? baseData['longitude']) as num).toDouble()
          : null,
      // mapping snake_case du backend → camelCase Flutter
      firstName: tutorData?['first_name'] ?? baseData['first_name'] as String?,
      lastName: tutorData?['last_name'] ?? baseData['last_name'] as String?,
      nextExamSubject: tutorData?['next_exam_subject'] ?? baseData['next_exam_subject'] as String?,
      nextExamDate: (tutorData?['next_exam_date'] ?? baseData['next_exam_date']) != null 
          ? DateTime.parse(tutorData?['next_exam_date'] ?? baseData['next_exam_date'] as String)
          : null,
      averageRating: (tutorData?['average_rating'] ?? baseData['average_rating']) != null
          ? ((tutorData?['average_rating'] ?? baseData['average_rating']) as num).toDouble()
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

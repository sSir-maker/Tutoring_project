import 'package:tutorat_core/models/subject.dart';


// class User {
//   final int id;
//   final String email;
//   final bool isTutor;
//   final bool isActive;
//   final List<Subject>? subjects;
//   final double? latitude;
//   final double? longitude;
//   final double? averageRating;  // Optionnel : pour la recherche
// // 👇 NOUVEAUX CHAMPS
//   final String? firstName;
//   final String? lastName;
//   final String? nextExamSubject;
//   final DateTime? nextExamDate;
//   /// Rayon préféré du tuteur en km (vient de service_radius_km côté backend)
//   final double? serviceRadiusKm;


//   User({
//     required this.id,
//     required this.email,
//     required this.isTutor,
//     required this.isActive,
//     this.subjects,
//     this.latitude,
//     this.longitude,
//     this.averageRating,
//     this.firstName,   // 👈
//     this.lastName, 
//     this.nextExamSubject,
//     this.nextExamDate,
//     this.serviceRadiusKm,
//   });

//   factory User.fromJson(Map<String, dynamic> json) {
    
//     return User(
//       id: json['tutor']?['id'] ?? json['id'],
//       email: json['tutor']?['email'] ?? json['email'],
//       isTutor: json['tutor']?['is_tutor'] ?? json['is_tutor'],
//       isActive: json['tutor']?['is_active'] ?? json['is_active'],
//       subjects: json['tutor']?['subjects'] != null
//           ? (json['tutor']['subjects'] as List).map((e) => Subject.fromJson(e)).toList()
//           : (json['subjects'] != null
//               ? (json['subjects'] as List).map((e) => Subject.fromJson(e)).toList()
//               : null),
//       latitude: (json['tutor']?['latitude'] ?? json['latitude'])?.toDouble(),
//       longitude: (json['tutor']?['longitude'] ?? json['longitude'])?.toDouble(),
//       // mapping snake_case du backend → camelCase Flutter
//       firstName: json['tutor'] ?? json['first_name'],
//       lastName: json['tutor'] ?? json['last_name'],
//       nextExamSubject: json['tutor'] ?? json['next_exam_subject'],
//       nextExamDate: json['tutor'] ?? json['next_exam_date'] != null ? DateTime.parse('next_exam_date') : null,

//       averageRating: json['average_rating'] != null
//           ? (json['average_rating'] as num).toDouble()
//           : null,
//     );
//   }
// }

//mis en commentaire suite a la creation de la classe subject.dart
// class Subject {
//   final int id;
//   final String name;

//   Subject({required this.id, required this.name});

//   factory Subject.fromJson(Map<String, dynamic> json) {
//     return Subject(
//       id: json['id'],
//       name: json['name'],
//     );
//   }
// }

class User {
  final int? id;
  final String email;
  final bool isTutor;
  final bool? isActive;

  final String? firstName;
  final String? lastName;

  final double? latitude;
  final double? longitude;

  final String? googleId;

  final String? nextExamSubject;
  final DateTime? nextExamDate;

  final bool? isOnDuty;

  /// Rayon préféré du tuteur en km (vient de service_radius_km côté backend)
  final double? serviceRadiusKm;

  /// Matières enseignées (pour un tuteur)
  final List<Subject>? subjects;
  

  User({
    required this.id,
    required this.email,
    required this.isTutor,
    this.isActive,
    this.firstName,
    this.lastName,
    this.latitude,
    this.longitude,
    this.googleId,
    this.nextExamSubject,
    this.nextExamDate,
    this.serviceRadiusKm,
    this.isOnDuty,
    this.subjects,
  });

  factory User.fromJson(Map<String, dynamic> j) {
    // next_exam_date peut être "YYYY-MM-DD" -> on tente un parse sûr
    DateTime? _parseDate(dynamic v) {
      if (v == null) return null;
      try {
        return DateTime.parse(v as String);
      } catch (_) {
        return null;
      }
    }

    double? _toDouble(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v);
      return null;
    }

    final subsRaw = j['subjects'];
    List<Subject>? subs;
    if (subsRaw is List) {
      subs = subsRaw.map((e) => Subject.fromJson(e as Map<String, dynamic>)).toList();
    }

    return User(
      id: j['id'] as int?,
      email: j['email'] as String,
      isTutor: (j['is_tutor'] as bool?) ?? false,
      isActive: j['is_active'] as bool?,
      firstName: j['first_name'] as String?,
      lastName: j['last_name'] as String?,
      latitude: _toDouble(j['latitude']),
      longitude: _toDouble(j['longitude']),
      googleId: j['google_id'] as String?,
      nextExamSubject: j['next_exam_subject'] as String?,
      nextExamDate: _parseDate(j['next_exam_date']),
      serviceRadiusKm: _toDouble(j['service_radius_km']), // <-- mapping snake_case -> camelCase
      isOnDuty: j['is_on_duty'] as bool?,
      subjects: subs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'is_tutor': isTutor,
    'is_active': isActive,
    'first_name': firstName,
    'last_name': lastName,
    'latitude': latitude,
    'longitude': longitude,
    'google_id': googleId,
    'next_exam_subject': nextExamSubject,
    'next_exam_date': nextExamDate?.toIso8601String(),
    'service_radius_km': serviceRadiusKm,
    'is_on_duty': isOnDuty,
    'subjects': subjects?.map((s) => s.toJson()).toList(),
  };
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

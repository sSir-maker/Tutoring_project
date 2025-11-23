// tutorat_core/lib/models/help_request_match.dart

class HelpRequestLite {
  final int id;
  final int subjectId;

  /// Reçu sous 'is_instant' du backend
  final bool isInstant;

  final String? status;
  final int studentId;
  final int? tutorId;

  /// "online" | "in_person" | "hybrid"
  final String? mode;

  /// Ex: "Comprendre un concept", peut servir d’intitulé
  final String? objective;

  /// Vient du backend si fourni (clé 'subject_name'); sinon null
  final String? subjectName;

  /// Description textuelle de la demande : on accepte 'description' **ou** 'note'
  final String? description;

  final DateTime? createdAt;

  /// Position (si fournie) — le backend peut envoyer lat/lng ou latitude/longitude
  final double? lat;
  final double? lng;

  HelpRequestLite({
    required this.id,
    required this.subjectId,
    required this.isInstant,
    required this.studentId,
    this.status,
    this.tutorId,
    this.mode,
    this.objective,
    this.subjectName,
    this.description,
    this.createdAt,
    this.lat,
    this.lng,
  });

  factory HelpRequestLite.fromJson(Map<String, dynamic> j) {
    // Certaines API renvoient une clé 'request' englobante (ex: dans /tutors/me/matches).
    // On aplatit si nécessaire.
    final m = j.containsKey('id') && j.containsKey('subject_id')
        ? j
        : (j['request'] as Map<String, dynamic>? ?? j);

    final desc = (m['description'] as String?) ?? (m['note'] as String?);

    return HelpRequestLite(
      id: m['id'] as int,
      subjectId: m['subject_id'] as int,
      isInstant: (m['is_instant'] as bool?) ?? false,
      status: m['status'] as String?,
      studentId: m['student_id'] as int,
      tutorId: m['tutor_id'] as int?,
      mode: m['mode'] as String?,
      objective: m['objective'] as String?,
      subjectName: m['subject_name'] as String?, // si disponible côté backend
      description: desc,
      createdAt: m['created_at'] != null ? DateTime.tryParse(m['created_at'].toString()) : null,
      lat: (m['lat'] as num?)?.toDouble() ?? (m['latitude'] as num?)?.toDouble(),
      lng: (m['lng'] as num?)?.toDouble() ?? (m['longitude'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject_id': subjectId,
        'is_instant': isInstant,
        'status': status,
        'student_id': studentId,
        'tutor_id': tutorId,
        'mode': mode,
        'objective': objective,
        'subject_name': subjectName,
        'description': description,
        'created_at': createdAt?.toIso8601String(),
        'lat': lat,
        'lng': lng,
      };

  /// Petit utilitaire pratique si tu veux un libellé toujours présent
  String get subjectLabel => subjectName ?? 'Sujet #$subjectId';
}

class HelpRequestMatch {
  final HelpRequestLite request;
  final double? distanceKm;

  HelpRequestMatch({
    required this.request,
    this.distanceKm,
  });

  factory HelpRequestMatch.fromJson(Map<String, dynamic> j) {
    // Le backend renvoie souvent { "request": {...}, "distance_km": 1.2 }
    final reqMap = (j['request'] as Map<String, dynamic>? ?? j);
    return HelpRequestMatch(
      request: HelpRequestLite.fromJson(reqMap),
      distanceKm: (j['distance_km'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'request': request.toJson(),
        'distance_km': distanceKm,
      };
}

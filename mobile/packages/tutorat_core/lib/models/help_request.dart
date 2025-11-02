class HelpRequest {
  final int id;
  final int studentId;
  final int subjectId;
  final String subjectName;
  final String createdAt;
  final String? description;
  final double? latitude;
  final double? longitude;
  final String? objective;
  final int? durationMin;
  final int? budgetCents;
  final String? mode;

  HelpRequest({
    required this.id,
    required this.studentId,
    required this.subjectId,
    required this.subjectName,
    required this.createdAt,
    this.description,
    this.latitude,
    this.longitude,
    this.objective,
    this.durationMin,
    this.budgetCents,
    this.mode,
  });

  factory HelpRequest.fromJson(Map<String, dynamic> j) {
    final subj = j['subject'] as Map<String, dynamic>?;
    return HelpRequest(
      id: j['id'] as int,
      studentId: j['student_id'] as int,
      subjectId: subj?['id'] as int? ?? j['subject_id'] as int? ?? 0,
      subjectName: subj?['name'] as String? ?? 'Sujet',
      createdAt: j['created_at'] as String,
      description: j['description'] as String?,
      latitude: (j['latitude'] as num?)?.toDouble(),
      longitude: (j['longitude'] as num?)?.toDouble(),
      objective: j['objective'] as String?,
      durationMin: j['duration_min'] as int?,
      budgetCents: j['budget_cents'] as int?,
      mode: j['mode'] as String?,
    );
  }
}

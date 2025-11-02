import 'help_request.dart';

class HelpRequestMatch {
  final HelpRequest request;
  final double? distanceKm;

  HelpRequestMatch({required this.request, this.distanceKm});

  factory HelpRequestMatch.fromJson(Map<String, dynamic> j) {
    return HelpRequestMatch(
      request: HelpRequest.fromJson(j['request'] as Map<String, dynamic>),
      distanceKm: (j['distance_km'] as num?)?.toDouble(),
    );
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tutorat_core/models/price_estimate.dart';

import '../utils/constants.dart';
import '../utils/time_utils.dart';

import '../models/place.dart';
import '../models/user.dart';
import 'package:tutorat_core/models/subject.dart';
import 'package:tutorat_core/models/help_request_match.dart';

class UserMe {
  final String email;
  final bool isTutor;
  UserMe({required this.email, required this.isTutor});

  factory UserMe.fromJson(Map<String, dynamic> j) =>
      UserMe(email: j['email'] as String, isTutor: (j['is_tutor'] as bool?) ?? false);
}

class ApiService {
  final storage = const FlutterSecureStorage();

  // ---------- Helpers ----------
  Future<Map<String, String>> _authHeaders({bool jsonContent = false}) async {
    final t = await storage.read(key: 'access_token');
    if (t == null || t.isEmpty) {
      throw Exception('Non connecté');
    }
    final h = <String, String>{'Authorization': 'Bearer $t'};
    if (jsonContent) h['Content-Type'] = 'application/json';
    return h;
  }

  // ---------- AUTH ----------
  Future<void> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'username': email, 'password': password},
    );
    if (response.statusCode == 200) {
      Map<String, dynamic> data;
      try {
        data = json.decode(response.body) as Map<String, dynamic>;
      } catch (_) {
        throw Exception('Réponse de login invalide (pas du JSON)');
      }
      final token = (data['access_token'] ?? data['token'] ?? '').toString();
      if (token.isEmpty) {
        throw Exception('Réponse de login invalide (jeton manquant)');
      }
      await storage.write(key: 'access_token', value: token);
      return;
    }
    throw Exception('Erreur de connexion (${response.statusCode}) : ${response.body}');
  }

  Future<String> ping() async {
    final res = await http.get(Uri.parse('$baseUrl/subjects/'));
    return 'status=${res.statusCode}, len=${res.body.length}';
  }

  // ---------- REGISTER ----------
  Future<void> registerStudent({
    required String email,
    required String password,
    required String firstName,
    required String lastName,
  }) async {
    final body = {
      'email': email,
      'password': password,
      'first_name': firstName,
      'last_name': lastName,
    };
    final response = await http.post(
      Uri.parse('$baseUrl/register/student'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode(body),
    );
    if (response.statusCode != 201) {
      throw Exception('Inscription étudiant impossible (${response.statusCode}) : ${response.body}');
    }
  }

  Future<void> registerTutor({
    required String email,
    required String password,
    required List<int> subjects,
    required String firstName,
    required String lastName,
  }) async {
    final body = {
      'email': email,
      'password': password,
      'subjects': subjects,
      'first_name': firstName,
      'last_name': lastName,
    };
    final response = await http.post(
      Uri.parse('$baseUrl/register/tutor'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode(body),
    );
    if (response.statusCode != 201) {
      throw Exception('Inscription tuteur impossible (${response.statusCode}) : ${response.body}');
    }
  }

  // ---------- PROFILE ----------
  Future<void> updateProfile({String? firstName, String? lastName}) async {
    final res = await http.put(
      Uri.parse('$baseUrl/me/profile'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'first_name': firstName, 'last_name': lastName}),
    );
    if (res.statusCode != 200) throw Exception('Erreur mise à jour profil');
  }

  Future<User> getCurrentUser() async {
    final response = await http.get(
      Uri.parse('$baseUrl/me'),
      headers: await _authHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Erreur récupération profil (${response.statusCode}) : ${response.body}');
    }
    final Map<String, dynamic> data = json.decode(response.body);
    return User.fromJson(data);
  }

  Future<void> updateMyLocation(double lat, double lng) async {
    final res = await http.put(
      Uri.parse('$baseUrl/me/location'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'latitude': lat, 'longitude': lng}),
    );
    if (res.statusCode != 200) throw Exception('Location update failed');
  }

  Future<User> setNextExam({required String subject, required DateTime date}) async {
    final body = {
      'subject': subject,
      'date': '${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}',
    };
    final res = await http.put(
      Uri.parse('$baseUrl/me/next-exam'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(body),
    );
    if (res.statusCode != 200) throw Exception('Erreur enregistrement examen');
    return User.fromJson(json.decode(res.body));
  }

  // ---------- SUBJECTS ----------
  Future<List<Subject>> fetchSubjects() async {
    final response = await http.get(Uri.parse('$baseUrl/subjects/'));
    if (response.statusCode == 200) {
      final List data = json.decode(response.body);
      return data.map((e) => Subject.fromJson(e)).toList();
    } else {
      throw Exception("Erreur chargement matières");
    }
  }

  Future<User> setTutorSubjects({
    required int tutorId,
    required List<int> subjectIds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/tutors/$tutorId/subjects'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'subject_ids': subjectIds}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur assignation matières: ${res.statusCode} ${res.body}');
    }
    return User.fromJson(json.decode(res.body) as Map<String, dynamic>);
  }

  // ---------- AVAILABILITY (ancienne API créneau à créneau) ----------
  Future<List<Map<String, dynamic>>> getTutorAvailabilities(int tutorId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/tutors/$tutorId/availabilities/'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('Erreur chargement disponibilités');
    final List data = json.decode(res.body);
    return data.cast<Map<String, dynamic>>();
  }

  Future<void> addAvailability({
    required int tutorId,
    required int dayOfWeek,
    required String startTime, // "HH:MM:SS"
    required String endTime,
    bool isOnline = true,
    bool isInPerson = true,
  }) async {
    final body = {
      'day_of_week': dayOfWeek,
      'start_time' : startTime,
      'end_time'   : endTime,
      'is_online'  : isOnline,
      'is_in_person': isInPerson,
    };
    final res = await http.post(
      Uri.parse('$baseUrl/tutors/$tutorId/availabilities/'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(body),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur ajout disponibilité (${res.statusCode}) : ${res.body}');
    }
  }

  // ---------- WEEKLY AVAILABILITY ----------
  Future<List<Map<String, dynamic>>> setWeeklyAvailability({
    required List<Map<String, dynamic>> days,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/tutors/me/weekly-availability'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'days': days}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur weekly availability (${res.statusCode}) : ${res.body}');
    }
    final List data = json.decode(res.body);
    return data.cast<Map<String, dynamic>>();
  }

  Future<void> updateWeeklyAvailability(Map<String, dynamic> payload) async {
    final res = await http.put(
      Uri.parse('$baseUrl/tutors/me/weekly-availability'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(payload),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur enregistrement planning: ${res.body}');
    }
  }

  // ---------- STATUT TUTEUR EN SERVICE ----------
  Future<void> updateTutorStatus({required bool isOnDuty}) async {
    final res = await http.put(
      Uri.parse('$baseUrl/tutors/me/status'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'is_on_duty': isOnDuty}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur statut tuteur (${res.statusCode}) : ${res.body}');
    }
  }

  // ---------- TUTOR SETTINGS (rayon) ----------
  Future<User> updateTutorSettings({double? serviceRadiusKm}) async {
    final body = <String, dynamic>{};
    if (serviceRadiusKm != null) body['service_radius_km'] = serviceRadiusKm;
    final res = await http.put(
      Uri.parse('$baseUrl/tutors/me/settings'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(body),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur mise à jour réglages: ${res.statusCode} ${res.body}');
    }
    return User.fromJson(json.decode(res.body) as Map<String, dynamic>);
  }

  // ---------- HELP REQUESTS ----------
  Future<List<Map<String, dynamic>>> listHelpRequests({int? subjectId}) async {
    final uri = (subjectId == null)
        ? Uri.parse('$baseUrl/help-requests/')
        : Uri.parse('$baseUrl/help-requests/?subject_id=$subjectId');
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('Erreur chargement demandes');
    final List data = json.decode(res.body);
    return data.cast<Map<String, dynamic>>();
  }

  /// ✅ AJOUT : récupérer une demande par id (utile pour savoir si c’est instantané)
  Future<Map<String, dynamic>> getHelpRequest(int id) async {
    final res = await http.get(
      Uri.parse('$baseUrl/help-requests/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur getHelpRequest (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createHelpRequest({
    required int subjectId,
    required String objective,
    required int durationMin,
    int? budgetCents,
    required String mode,
    double? latitude,
    double? longitude,
    String? description,
  }) async {
    final body = {
      'subject_id': subjectId,
      'objective': objective,
      'duration_min': durationMin,
      'budget_cents': budgetCents,
      'mode': mode,
      'latitude': latitude,
      'longitude': longitude,
      'description': description
    };
    final res = await http.post(
      Uri.parse('$baseUrl/help-requests/'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(body),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur création demande d’aide (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  
  // --- Aide Express ---
// --- Aide Express ---
Future<int> createInstantHelpRequest({
  required int subjectId,
  String mode = 'online',
  String note = '',
  double? lat,
  double? lng,
  String objective = 'Aide express',
  int? durationMin,          // ex: 15/30 (optionnel)
  int? budgetCents,          // optionnel
}) async {
  final headers = await _authHeaders(jsonContent: true);
  final body = <String, dynamic>{
    'subject_id': subjectId,
    'mode': mode,
    'objective': objective,           // côté backend: facultatif
    if (durationMin != null) 'duration_min': durationMin,
    if (budgetCents != null) 'budget_cents': budgetCents,

    // 🔴 IMPORTANT: on envoie les NOMS DE COLONNES RÉELS
    if (note.isNotEmpty) 'description': note,
    if (lat != null) 'latitude': lat,
    if (lng != null) 'longitude': lng,
  };

  final res = await http.post(
    Uri.parse('$baseUrl/instant/help-requests'),
    headers: headers,                       // => inclut Authorization + Content-Type: application/json
    body: json.encode(body),                // => JSON (évite le 422)
  );

  if (res.statusCode != 200 && res.statusCode != 201) {
    throw Exception('createInstantHelpRequest: ${res.statusCode} ${res.body}');
  }
  final Map<String, dynamic> jsonBody = json.decode(res.body);
  return jsonBody['id'] as int;
}


Future<void> acceptInstantHelpRequest(int helpRequestId) async {
  final jwt = await storage.read(key: 'access_token');
  if (jwt == null || jwt.isEmpty) throw Exception('Non connecté');
  final res = await http.post(
    Uri.parse('$baseUrl/instant/help-requests/$helpRequestId/accept'),
    headers: {'Authorization': 'Bearer $jwt'},
  );
  if (res.statusCode != 200) {
    throw Exception('Demande instantanee acceptInstantHelpRequest: ${res.statusCode} ${res.body}');
  }
} 
  
  // ---------- SEARCH (étudiant) ----------
  Future<List<TutorSearchResult>> advancedSearchTutors({
    required int subjectId,
    required double latitude,
    required double longitude,
    required DateTime date,
    required TimeOfDayRange time,
    double maxDistance = 20,
    String? mode,                  // "online" | "in_person" | "hybrid"
    bool onDutyOnly = true,
  }) async {
    final desiredDayOfWeek = (date.weekday + 6) % 7;
    String fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}:00';

    final qp = <String, String>{
      'subject_id': '$subjectId',
      'latitude': '$latitude',
      'longitude': '$longitude',
      'max_distance_km': '$maxDistance',
      'desired_day_of_week': '$desiredDayOfWeek',
      'desired_start_time': fmt(time.start),
      'desired_end_time': fmt(time.end),
      'on_duty_only': '$onDutyOnly',
    };
    if (mode != null && mode.isNotEmpty) {
      qp['mode'] = mode;
    }

    final uri = Uri.parse('$baseUrl/tutors/advanced-search').replace(queryParameters: qp);
    final response = await http.get(uri, headers: await _authHeaders());
    if (response.statusCode != 200) {
      throw Exception('Erreur recherche tuteurs (${response.statusCode}) : ${response.body}');
    }
    final List data = json.decode(response.body);
    return data.map((e) => TutorSearchResult.fromJson(e)).toList();
  }

  // ---------- BOOKINGS ----------
  Future<List<Map<String, dynamic>>> getMyBookings() async {
    final res = await http.get(
      Uri.parse('$baseUrl/bookings/me'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('Erreur chargement réservations');
    final List data = json.decode(res.body);
    return data.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createBooking({
    required int tutorId,
    required int availabilityId,
    required DateTime scheduledFor,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/bookings/'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({
        'tutor_id': tutorId,
        'availability_id': availabilityId,
        'scheduled_for': scheduledFor.toIso8601String(),
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur création réservation (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> getBookingById(int bookingId) async {
    // Fallback sans GET /bookings/{id} : on lit /bookings/me et on cherche
    final list = await getMyBookings();
    for (final b in list) {
      if ((b['id'] as int?) == bookingId) return b;
    }
    return null;
  }

  // ---------- PAYMENTS (Stripe) ----------
  Future<Map<String, dynamic>> createPaymentIntent({
    required int bookingId,
    int? amountCents, // optionnel: si non fourni, le backend calcule (recommandé)
    String currency = 'cad',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/create-intent'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({
        'booking_id': bookingId,
        if (amountCents != null) 'amount_cents': amountCents,
        'currency': currency,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur paiement: ${res.statusCode} ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  // PROFIL PUBLIC
  Future<Map<String, dynamic>> getTutorProfileRaw(int tutorId) async {
    final res = await http.get(Uri.parse('$baseUrl/tutors/$tutorId/profile'));
    if (res.statusCode != 200) throw Exception('Profil introuvable');
    return json.decode(res.body) as Map<String, dynamic>;
  }

  // ESTIMATION DU PRIX
  Future<PriceEstimate> getPriceEstimate({
    required int subjectId,
    required double latitude,
    required double longitude,
    required int durationMin,
    required String mode, // 'online' | 'in_person' | 'hybrid'
    int? desiredDayOfWeek,
    String? desiredStartTime, // "HH:MM:SS"
    String? desiredEndTime,
    double? alpha
  }) async {
    final qs = <String, String>{
      'subject_id': '$subjectId',
      'latitude': '$latitude',
      'longitude': '$longitude',
      'duration_min': '$durationMin',
      'mode': mode,
    };
    if (desiredDayOfWeek != null) qs['desired_day_of_week'] = '$desiredDayOfWeek';
    if (desiredStartTime != null) qs['desired_start_time'] = desiredStartTime;
    if (desiredEndTime != null) qs['desired_end_time'] = desiredEndTime;
    if (alpha != null) qs['alpha'] = alpha.toString();

    final uri = Uri.parse('$baseUrl/pricing/estimate').replace(queryParameters: qs);
    final res = await http.get(uri, headers: await _authHeaders());

    if (res.statusCode != 200) {
      throw Exception('Estimation pricing échouée: ${res.statusCode} ${res.body}');
    }
    return PriceEstimate.fromJson(json.decode(res.body));
  }

  // ---------- INSTANT (manual capture) ----------
  /// Démarre une séance instantanée (retourne typiquement { booking_id, client_secret })
  Future<Map<String, dynamic>> instantStart({
    required int helpRequestId,
    required int tutorId,
    String currency = 'cad',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/instant-start'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({
        'help_request_id': helpRequestId,
        'tutor_id': tutorId,
        'currency': currency,
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('instant-start: ${res.statusCode} ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  /// Termine et capture la séance instantanée
  Future<Map<String, dynamic>> instantComplete({
    required int bookingId,
    required int durationSeconds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/instant-complete'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'booking_id': bookingId, 'duration_seconds': durationSeconds}),
    );
    if (res.statusCode != 200) {
      throw Exception('instant-complete: ${res.statusCode} ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  // ---------- UPLOAD (images chat) ----------
  Future<String> uploadChatImage(File file) async {
    final uri = Uri.parse('$baseUrl/upload');
    const field = 'file';
    final req = http.MultipartRequest('POST', uri);
    req.headers.addAll(await _authHeaders());
    req.files.add(await http.MultipartFile.fromPath(field, file.path));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) {
      throw Exception('Upload échoué: ${res.statusCode} ${res.body}');
    }
    final Map<String, dynamic> data = json.decode(res.body);
    return (data['url'] as String);
  }

  // ---------- Devices FCM ----------
  Future<void> registerDeviceToken({required String token, String? platform}) async {
    final jwt = await storage.read(key: 'access_token');
    if (jwt == null || jwt.isEmpty) {
      // Pas connecté -> on ignore silencieusement
      return;
    }
    final res = await http.post(
      Uri.parse('$baseUrl/me/devices'),
      headers: {'Authorization': 'Bearer $jwt', 'Content-Type': 'application/json'},
      body: json.encode({'token': token, 'platform': platform}),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur enregistrement device: ${res.statusCode} ${res.body}');
    }
  }

  // ---------- Tuteur : correspondances (matches) ----------
  Future<List<HelpRequestMatch>> getTutorMatches({
    double maxDistanceKm = 20.0,
    bool includeWithoutLocation = false,
    String? mode,
    int? desiredDayOfWeek,
    String? desiredStartTime,
    String? desiredEndTime,
    int page = 1,
    int pageSize = 20,
    String sortBy = 'distance',
    String order = 'asc',
  }) async {
    final qp = <String, String>{
      'max_distance_km': '$maxDistanceKm',
      'include_without_location': '$includeWithoutLocation',
      'page': '$page',
      'page_size': '$pageSize',
      'sort_by': sortBy,
      'order': order,
    };
    if (mode != null) qp['mode'] = mode;
    if (desiredDayOfWeek != null) qp['desired_day_of_week'] = '$desiredDayOfWeek';
    if (desiredStartTime != null) qp['desired_start_time'] = desiredStartTime;
    if (desiredEndTime != null) qp['desired_end_time'] = desiredEndTime;

    final uri = Uri.parse('$baseUrl/tutors/me/matches').replace(queryParameters: qp);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw Exception('Erreur matches: ${res.statusCode} ${res.body}');
    }
    final decoded = json.decode(res.body);
    // Tolère 2 formats : soit une liste brute, soit { items: [...] }
    final List listJson = (decoded is List)
      ? decoded
      : (decoded is Map<String, dynamic> ? (decoded['items'] as List? ?? const []) : const []);

    return listJson
      .whereType<Map<String, dynamic>>()
      .map((e) => HelpRequestMatch.fromJson(e))
      .toList();
  }



Future<void> acceptInstantRequest({required int helpRequestId}) async {
  final headers = await _authHeaders();
  final uri = Uri.parse('$baseUrl/tutors/me/accept-request')
      .replace(queryParameters: {'help_request_id': '$helpRequestId'});
  final res = await http.post(uri, headers: headers);
  if (res.statusCode != 200) {
    throw Exception('Acceptation express échouée: ${res.statusCode} ${res.body}');
  }
}


  // ---------- Tuteur : accepter une demande -> booking (flux planifié) ----------
  Future<Map<String, dynamic>> acceptHelpRequest({
    required int helpRequestId,
    required int availabilityId,
    required DateTime scheduledFor,
  }) async {
    final body = {
      'help_request_id': helpRequestId,
      'availability_id': availabilityId,
      'scheduled_for': scheduledFor.toIso8601String(),
    };
    final res = await http.post(
      Uri.parse('$baseUrl/tutors/me/accept-request'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode(body),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur acceptation: ${res.statusCode} ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

//   Future<void> acceptInstantRequest(int helpRequestId) async {
//   final jwt = await storage.read(key: 'access_token');
//   final uri = Uri.parse('$baseUrl/tutors/me/accept-request?help_request_id=$helpRequestId');
//   final res = await http.post(
//     uri,
//     headers: {'Authorization': 'Bearer $jwt'},
//   );
//   if (res.statusCode != 200) {
//     throw Exception('Accept échoué: ${res.body}');
//   }
// }

  // ---------- Booking -> PATCH (confirm/cancel/complete) ----------
  Future<Map<String, dynamic>> updateBookingStatus({
    required int bookingId,
    required String action, // "confirm" | "cancel" | "complete"
  }) async {
    final res = await http.patch(
      Uri.parse('$baseUrl/bookings/$bookingId'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'action': action}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur MAJ booking: ${res.statusCode} ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  // ---------- PLACES ----------
  Future<List<Map<String, dynamic>>> findNearbyPlaces({
    required double lat,
    required double lng,
    int radiusMeters = 2000,
    List<String> types = const ['library','cafe','university','school'],
  }) async {
    final results = <Map<String, dynamic>>[];
    for (final t in types) {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/nearbysearch/json'
        '?location=$lat,$lng&radius=$radiusMeters&type=$t&key=$googleMapsApiKey'
      );
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['results'] is List) {
          for (final r in data['results']) {
            results.add(r as Map<String, dynamic>);
          }
        }
      }
    }
    return results;
  }

  // ---------- LOGOUT ----------
  Future<void> logout() async {
    await storage.delete(key: 'access_token');
  }
}

// ---------- Overpass (OSM) ----------
class PlacesService {
  Future<List<Place>> fetchNearbyOSM({
    required double lat,
    required double lon,
    int radiusMeters = 2000,
  }) async {
    final query = """
[out:json][timeout:25];
(
  node["amenity"~"^(cafe|library)\$"](around:$radiusMeters,$lat,$lon);
  way["amenity"~"^(cafe|library)\$"](around:$radiusMeters,$lat,$lon);
  relation["amenity"~"^(cafe|library)\$"](around:$radiusMeters,$lat,$lon);

  node["amenity"~"^(school|university|college)\$"](around:$radiusMeters,$lat,$lon);
  way["amenity"~"^(school|university|college)\$"](around:$radiusMeters,$lat,$lon);
  relation["amenity"~"^(school|university|college)\$"](around:$radiusMeters,$lat,$lon);
);
out center;
""";

    final uri = Uri.parse('https://overpass-api.de/api/interpreter');
    final res = await http.post(uri, body: {'data': query});
    if (res.statusCode != 200) {
      throw Exception('Overpass error: ${res.statusCode}');
    }

    final data = json.decode(res.body) as Map<String, dynamic>;
    final elements = (data['elements'] as List?) ?? [];
    final results = <Place>[];

    for (final e in elements) {
      final m = e as Map<String, dynamic>;
      final id = '${m['type']}/${m['id']}';
      final tags = (m['tags'] as Map?)?.cast<String, dynamic>() ?? {};
      final name = (tags['name'] as String?) ?? '(sans nom)';

      double? plat;
      double? plon;

      if (m.containsKey('lat') && m.containsKey('lon')) {
        plat = (m['lat'] as num).toDouble();
        plon = (m['lon'] as num).toDouble();
      } else if (m.containsKey('center')) {
        final c = m['center'] as Map<String, dynamic>;
        plat = (c['lat'] as num).toDouble();
        plon = (c['lon'] as num).toDouble();
      }

      if (plat == null || plon == null) continue;

      String ptype = 'place';
      final amenity = tags['amenity'] as String?;
      if (amenity != null) ptype = amenity;

      final addr = [
        tags['addr:housenumber'],
        tags['addr:street'],
        tags['addr:city'],
      ].whereType<String>().join(' ');

      results.add(Place(
        id: id,
        name: name,
        lat: plat,
        lon: plon,
        type: ptype,
        address: addr.isEmpty ? null : addr,
      ));
    }

    final dedup = <String, Place>{};
    for (final p in results) {
      dedup[p.id] = p;
    }
    return dedup.values.toList();
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:tutorat_frontend/models/place.dart';
import '../utils/constants.dart';
import '../models/user.dart';
import 'package:flutter/material.dart';
import '../utils/time_utils.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
//import 'package:intl/intl.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:tutorat_frontend/core/api.dart';


class UserMe {
  final String email;
  final bool isTutor;
  UserMe({required this.email, required this.isTutor});

  factory UserMe.fromJson(Map<String, dynamic> j) =>
      UserMe(email: j['email'] as String, isTutor: (j['is_tutor'] as bool?) ?? false);
}

class ApiService {
  final storage = FlutterSecureStorage();

  // LOGIN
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
      return; // ✅ succès
    }

    // 👇 Seulement si ce n'est PAS 200
    throw Exception('Erreur de connexion (${response.statusCode}) : ${response.body}');
  }

  Future<String> ping() async {
  // Petit GET sur une route publique pour tester la connectivité
  final res = await http.get(Uri.parse('${baseUrl}/subjects/'));
  return 'status=${res.statusCode}, len=${res.body.length}';
}

  // REGISTER

  //J'ai commentee pour pouvoir gerer individuellement l'inscription des etudiants et des tuteurs

Future<void> registerStudent({
  required String email,
  required String password,
  String? firstName,
  String? lastName,
}) async {
  final body = {
    'email': email,
    'password': password,
    if (firstName != null) 'first_name': firstName,
    if (lastName != null) 'last_name': lastName,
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
  String? firstName,
  String? lastName,
}) async {
  final body = {
    'email': email,
    'password': password,
    'subjects': subjects, // liste d’IDs entiers
    if (firstName != null) 'first_name': firstName,
    if (lastName != null) 'last_name': lastName,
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

  // Future<void> register(String email, String password, bool isTutor, {List<int>? subjects}) async {
  //   final body = {
  //   'email': email,
  //   'password': password,
  //   'is_tutor': isTutor,
  // };
  // if (isTutor && subjects != null) {
  //   body['subjects'] = subjects;
  // }
  //   final response = await http.post(
  //     Uri.parse('$baseUrl/register'),
  //     headers: {'Content-Type': 'application/json'},
  //     body: json.encode(body),
  //       //{'email': email, 'password': password, 'is_tutor': isTutor}),
  //   );
  //   if (response.statusCode != 200 && response.statusCode != 201) {
  //     throw Exception('Erreur d\'inscription (${response.statusCode}): ${response.body}');
  //   }
  // }
  
  // Ajout le 1er aout. Recuperer la liste des matieres disponibles

  Future<List<Subject>> fetchSubjects() async {
  final response = await http.get(Uri.parse('$baseUrl/subjects/'));
  if (response.statusCode == 200) {
    final List data = json.decode(response.body);
    return data.map((e) => Subject.fromJson(e)).toList();
  } else {
    throw Exception("Erreur chargement matières");
  }
}

//Mettre a jour le profile
Future<void> updateProfile({String? firstName, String? lastName}) async {
    final token = await storage.read(key: 'access_token');
    final res = await http.put(
      Uri.parse('$baseUrl/me/profile'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: json.encode({'first_name': firstName, 'last_name': lastName}),
    );
    if (res.statusCode != 200) throw Exception('Erreur mise à jour profil');
  }

  // GET USER PROFILE
  // Future<User> getCurrentUser() async {
  //   final token = await storage.read(key: 'access_token');
  //   final response = await http.get(
  //     Uri.parse('$baseUrl/me'),
  //     headers: {'Authorization': 'Bearer $token'},
  //   );
  //   if (response.statusCode == 200) {
  //     return User.fromJson(json.decode(response.body));
  //   } else {
  //     throw Exception('Erreur récupération profil');
  //   }
  // }
  Future<User> getCurrentUser() async {
    final token = await storage.read(key: 'access_token');

    if (token == null || token.isEmpty) {
      throw Exception('Aucun jeton. Veuillez vous reconnecter.');
    }

    final response = await http.get(
      Uri.parse('$baseUrl/me'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      throw Exception('Erreur récupération profil (${response.statusCode}) : ${response.body}');
    }

    final Map<String, dynamic> data = json.decode(response.body);
    return User.fromJson(data);
  }

// Montrer les reservations
  Future<List<Map<String, dynamic>>> getMyBookings() async {
    final token = await storage.read(key: 'access_token');
    final res = await http.get(
      Uri.parse('$baseUrl/bookings/me'),
      headers: {'Authorization': 'Bearer $token'}
    );
    if (res.statusCode != 200) throw Exception('Erreur chargement réservations');
    final List data = json.decode(res.body);
    return data.cast<Map<String, dynamic>>();
  }

// demander de l'aide tutorat
  Future<void> createHelpRequest({
    required int subjectId,
    required String objective,
    required int durationMin,
    int? budgetCents,
    required String mode,
    double? latitude,
    double? longitude,
    String? description,
  }) async {
    final token = await storage.read(key: 'access_token');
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
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: json.encode(body),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Erreur création demande d’aide');
    }
  }

  // RECHERCHE TUTEURS
  Future<List<TutorSearchResult>> advancedSearchTutors({
    required int subjectId,
    required double latitude,
    required double longitude,
    required DateTime date,      // yyyy-mm-dd choisi
    required TimeOfDayRange time, // plage horaire choisie
    double maxDistance = 20,
  }) async {
    final token = await storage.read(key: 'access_token');
    // Backend: Monday=0..Sunday=6 ; Flutter: Monday=1..Sunday=7
    
    final desiredDayOfWeek = (date.weekday + 6) % 7;

    String fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}:00';

    
    final uri = Uri.parse(
        '$baseUrl/tutors/advanced-search?subject_id=$subjectId&latitude=$latitude&longitude=$longitude&max_distance_km=$maxDistance''&desired_day_of_week=$desiredDayOfWeek'
      '&desired_start_time=${fmt(time.start)}'
      '&desired_end_time=${fmt(time.end)}');
    final response = await http.get(uri, headers: {'Authorization': 'Bearer $token'});
    if (response.statusCode != 200) throw Exception('Erreur recherche tuteurs'); 
      final List data = json.decode(response.body);
      return data.map((e) => TutorSearchResult.fromJson(e)).toList();
  }


  //Mettre a jour la localisation
    Future<void> updateMyLocation(double lat, double lng) async {
    final token = await storage.read(key: 'access_token');
    final res = await http.put(
      Uri.parse('$baseUrl/me/location'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json'
      },
      body: json.encode({'latitude': lat, 'longitude': lng}),
    );
    if (res.statusCode != 200) throw Exception('Location update failed');
  }

  

  // LOGOUT
  Future<void> logout() async {
    await storage.delete(key: 'access_token');
  }

// Permet d'ajouter un nouvel exam a la page d'accueil
  Future<User> setNextExam({required String subject, required DateTime date}) async {
    final token = await storage.read(key: 'access_token');
    final body = {
      'subject': subject,
      'date': '${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}',
    };
    final res = await http.put(
      Uri.parse('$baseUrl/me/next-exam'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: json.encode(body),
    );
    if (res.statusCode != 200) throw Exception('Erreur enregistrement examen');
    return User.fromJson(json.decode(res.body));
  }

  // Optionnel : Places plus proches (Google Places API)
  Future<List<Map<String, dynamic>>> findNearbyPlaces({
    required double lat,
    required double lng,
    int radiusMeters = 2000,
    List<String> types = const ['library','cafe','university','school'],
  }) async {
    // Combine plusieurs types en plusieurs requêtes et fusionne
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
}
class PlacesService {
  /// Récupère des POI OSM autour d’un point via Overpass (gratuit)
  /// types: amenity=cafe|library ; amenity=school ; amenity=college ; amenity=university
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

      // Déduire un "type" lisible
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

    // Optionnel: déduplication par id
    final dedup = <String, Place>{};
    for (final p in results) {
      dedup[p.id] = p;
    }
    return dedup.values.toList();
  }  

}
// /// Petit type utilitaire pour une plage horaire
// class TimeOfDayRange {
//   final TimeOfDay start;
//   final TimeOfDay end;
//   TimeOfDayRange(this.start, this.end);
// }

// class TimeOfDay {
//   final int hour;
//   final int minute;
//   const TimeOfDay({required this.hour, required this.minute});
// }

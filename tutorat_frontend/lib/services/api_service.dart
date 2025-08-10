import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';
import '../models/user.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
      final data = json.decode(response.body);
      await storage.write(key: 'access_token', value: data['access_token']);
    } else {
      throw Exception('Erreur de connexion');
    }
  }

  // REGISTER
  Future<void> register(String email, String password, bool isTutor, {List<int>? subjects}) async {
    final body = {
    'email': email,
    'password': password,
    'is_tutor': isTutor,
  };
  if (isTutor && subjects != null) {
    body['subjects'] = subjects;
  }
    final response = await http.post(
      Uri.parse('$baseUrl/register'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'email': email, 'password': password, 'is_tutor': isTutor}),
    );
    if (response.statusCode != 200) {
      throw Exception('Erreur d\'inscription');
    }
  }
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

  // GET USER PROFILE
  Future<User> getCurrentUser() async {
    final token = await storage.read(key: 'access_token');
    final response = await http.get(
      Uri.parse('$baseUrl/me'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      return User.fromJson(json.decode(response.body));
    } else {
      throw Exception('Erreur récupération profil');
    }
  }

  // RECHERCHE TUTEURS
  Future<List<User>> searchTutors({
    required int subjectId,
    required double latitude,
    required double longitude,
    double maxDistance = 20,
  }) async {
    final token = await storage.read(key: 'access_token');
    final uri = Uri.parse(
        '$baseUrl/tutors/advanced-search?subject_id=$subjectId&latitude=$latitude&longitude=$longitude&max_distance_km=$maxDistance');
    final response = await http.get(uri, headers: {'Authorization': 'Bearer $token'});
    if (response.statusCode == 200) {
      final List data = json.decode(response.body);
      return data.map((json) => User.fromJson(json)).toList();
    } else {
      throw Exception('Erreur recherche tuteurs');
    }
  }

  // LOGOUT
  Future<void> logout() async {
    await storage.delete(key: 'access_token');
  }
}

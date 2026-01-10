// tutorat_core/lib/services/payments_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/constants.dart';
import '../models/payment_intent_resp.dart';

/// Service dédié aux paiements Stripe
/// Basé sur payments.py du backend
class PaymentsService {
  final _storage = const FlutterSecureStorage();

  /// Récupère les en-têtes d'authentification
  Future<Map<String, String>> _authHeaders({bool jsonContent = false}) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Non connecté');
    }
    final headers = <String, String>{'Authorization': 'Bearer $token'};
    if (jsonContent) headers['Content-Type'] = 'application/json';
    return headers;
  }

  /// Crée un PaymentIntent pour une réservation
  /// Correspond à POST /payments/create-intent
  Future<CreateIntentResp> createIntent({
    required int bookingId,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/create-intent'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'booking_id': bookingId}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur création PaymentIntent (${res.statusCode}) : ${res.body}');
    }
    final data = json.decode(res.body) as Map<String, dynamic>;
    return CreateIntentResp.fromJson(data);
  }

  /// Démarre une séance instantanée (autorisation avec capture manuelle)
  /// Correspond à POST /payments/instant-start
  /// Retourne { booking_id, client_secret }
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
      throw Exception('Erreur instant-start (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  /// Termine et capture une séance instantanée
  /// Correspond à POST /payments/instant-complete
  /// Retourne { status: "captured", final_price_cents: ... }
  Future<Map<String, dynamic>> instantComplete({
    required int bookingId,
    required int durationSeconds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/instant-complete'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({
        'booking_id': bookingId,
        'duration_seconds': durationSeconds,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur instant-complete (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }

  /// Rembourse une réservation
  /// Correspond à POST /payments/refund
  Future<Map<String, dynamic>> refund({
    required int bookingId,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/payments/refund'),
      headers: await _authHeaders(jsonContent: true),
      body: json.encode({'booking_id': bookingId}),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur remboursement (${res.statusCode}) : ${res.body}');
    }
    return json.decode(res.body) as Map<String, dynamic>;
  }
}


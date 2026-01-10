// tutorat_core/lib/services/chat_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/constants.dart';

/// Service dédié au chat en temps réel via WebSocket
/// Basé sur realtime.py du backend
class ChatService {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  final _storage = const FlutterSecureStorage();

  /// Convertit l'URL HTTP en URL WebSocket
  String _wsUrlFromHttp(String httpBase) {
    if (httpBase.startsWith('https://')) {
      return 'wss://${httpBase.substring(8)}';
    } else if (httpBase.startsWith('http://')) {
      return 'ws://${httpBase.substring(7)}';
    }
    return 'ws://$httpBase';
  }

  /// Connecte au WebSocket pour une demande d'aide instantanée
  /// helpRequestId: ID de la demande d'aide (room)
  /// onMessage: callback appelé à chaque message reçu
  Future<void> connect({
    required String helpRequestId,
    required void Function(Map<String, dynamic> message) onMessage,
  }) async {
    final jwt = await _storage.read(key: 'access_token');
    if (jwt == null || jwt.isEmpty) {
      throw Exception('Non connecté - token manquant');
    }

    final wsBase = _wsUrlFromHttp(baseUrl);
    final uri = Uri.parse('$wsBase/ws/instant-help/$helpRequestId?token=$jwt');

    _channel = WebSocketChannel.connect(uri);
    _subscription = _channel!.stream.listen(
      (data) {
        try {
          final Map<String, dynamic> msg = json.decode(data as String);
          onMessage(msg);
        } catch (e) {
          // Ignore les messages malformés
        }
      },
      onError: (error) {
        // Gestion d'erreur silencieuse ou logging
      },
      onDone: () {
        // Connexion fermée
      },
    );
  }

  /// Envoie un message texte dans le chat
  void sendChatMessage(String text) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'chat_message',
      'text': text,
    }));
  }

  /// Envoie une image dans le chat (URL de l'image déjà uploadée)
  void sendChatImage(String imageUrl) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'chat_image',
      'url': imageUrl,
    }));
  }

  /// Annonce la présence de l'utilisateur
  void sendJoin() {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'join',
    }));
  }

  /// Annonce qu'un tuteur a rejoint la session
  void sendTutorJoined() {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'tutor_joined',
    }));
  }

  /// Démarre la session
  void sendSessionStart() {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'session_start',
    }));
  }

  /// Termine la session
  void sendSessionEnd() {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'session_end',
    }));
  }

  /// Envoie une offre WebRTC
  void sendWebRTCOffer(String sdp) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'webrtc_offer',
      'sdp': sdp,
    }));
  }

  /// Envoie une réponse WebRTC
  void sendWebRTCAnswer(String sdp) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'webrtc_answer',
      'sdp': sdp,
    }));
  }

  /// Envoie un candidat ICE WebRTC
  void sendWebRTCIce(Map<String, dynamic> candidate) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'webrtc_ice',
      'candidate': candidate,
    }));
  }

  /// Envoie le client_secret au student (tuteur -> étudiant)
  /// Utilisé pour déclencher le paiement côté étudiant
  void sendBillingReady({
    required int bookingId,
    required String clientSecret,
  }) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode({
      'type': 'billing_ready',
      'booking_id': bookingId,
      'client_secret': clientSecret,
    }));
  }

  /// Envoie un message personnalisé
  void send(Map<String, dynamic> message) {
    if (_channel == null) return;
    _channel!.sink.add(json.encode(message));
  }

  /// Ferme la connexion WebSocket
  Future<void> disconnect() async {
    await _subscription?.cancel();
    await _channel?.sink.close();
    _subscription = null;
    _channel = null;
  }

  /// Vérifie si la connexion est active
  bool get isConnected => _channel != null;
}


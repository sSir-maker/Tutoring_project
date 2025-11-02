// tutorat_core/lib/services/fcm_service.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Callback que les apps peuvent brancher pour réagir à certaines notifs.
/// Ex: dans l’app tuteur, ouvrir l’écran d’auto-join quand une nouvelle
/// demande instantanée arrive.
typedef NewHelpRequestHandler = void Function(String helpRequestId);

/// (Optionnel) Quand le tuteur se connecte à une session (si tu veux un hook)
typedef TutorJoinedHandler = void Function(String helpRequestId);

@pragma('vm:entry-point') // requis par Android pour le handler background
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // En background, on ne peut pas naviguer. On s’assure juste que Firebase est prêt.
  await Firebase.initializeApp();
  // Tu peux logger/précharger ici si besoin.
}

class FcmService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  /// Clé de navigation globale, utilisable par les apps (MaterialApp.navigatorKey)
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Callbacks “branchables” par les apps
  static NewHelpRequestHandler? onNewHelpRequest;
  static TutorJoinedHandler? onTutorJoined;

  /// Initialisation FCM (Firebase, permissions, listeners)
  static Future<void> init() async {
    await Firebase.initializeApp();

    // iOS: demande la permission avant d’essayer d’avoir un token
    await _messaging.requestPermission(
      alert: true, badge: true, sound: true,
      announcement: false, provisional: false,
    );

    // iOS: afficher les notifs en foreground
    if (Platform.isIOS) {
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true, badge: true, sound: true,
      );
    }

    // Laisse FCM démarrer tout seul quand c’est prêt
    await _messaging.setAutoInitEnabled(true);

    // Background handler (Android)
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Foreground + app ouverte via tap
    FirebaseMessaging.onMessage.listen(_handle);
    FirebaseMessaging.onMessageOpenedApp.listen(_handle);

    // Cas app “cold start” ouverte via une notif
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial);
  }

  /// Récupère un FCM token (attend onTokenRefresh si nécessaire).
  static Future<String?> waitForFcmToken({Duration timeout = const Duration(seconds: 10)}) async {
    // Premier essai direct
    String? t = await _messaging.getToken();
    if (t != null) return t;

    // Sinon on écoute le rafraîchissement
    final c = Completer<String?>();
    late final StreamSubscription sub;
    sub = _messaging.onTokenRefresh.listen((tok) {
      if (!c.isCompleted) c.complete(tok);
      sub.cancel();
    });

    // Timeout pour ne pas bloquer l’UI
    return c.future.timeout(timeout, onTimeout: () {
      sub.cancel();
      return null;
    });
  }

  /// Route les messages FCM vers les handlers applicatifs
  static void _handle(RemoteMessage m) {
    final data = m.data;
    final type = (data['type'] ?? '').toString();

    switch (type) {
      case 'new_help_request':
        // On s’attend à recevoir l’ID de la demande
        final id = (data['help_request_id'] ?? '').toString();
        if (id.isEmpty) return;
        if (onNewHelpRequest != null) {
          onNewHelpRequest!(id);
          return;
        }
        // Fallback: si aucun handler n’est branché, tu peux naviguer par défaut ici
        // final nav = navigatorKey.currentState;
        // nav?.pushNamed('/instant-join', arguments: id);
        break;

      case 'tutor_joined':
        final id = (data['help_request_id'] ?? '').toString();
        if (id.isEmpty) return;
        if (onTutorJoined != null) {
          onTutorJoined!(id);
        }
        break;

      // Ajoute d’autres types si besoin
      default:
        // no-op
        break;
    }
  }
}

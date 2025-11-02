// <app>/lib/services/push_notifications.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:tutorat_core/tutorat_core.dart'; // ApiService + baseUrl etc.

import '../screens/tutor_instant_join_screen.dart'; // <- seulement dans l’app tuteur

final _api = ApiService();

/// Handler BACKGROUND (doit être top-level)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Assure l’initialisation de Firebase en background
  try { await Firebase.initializeApp(); } catch (_) {}
  // Tu peux faire du logging ici si besoin
}

/// Local notifications (bannière quand app au premier plan)
final _local = FlutterLocalNotificationsPlugin();

class PushNotifications {
  static bool _inited = false;

  /// Appelle ça depuis `main.dart` APRÈS login (quand on peut envoyer le token au backend).
  static Future<void> init(
    BuildContext context, {
    required bool isTutorApp, // true = app tuteur ; false = app étudiant
  }) async {
    if (_inited) return;
    _inited = true;

    // 1) Firebase init (au cas où ça n’a pas été fait)
    try { await Firebase.initializeApp(); } catch (_) {}

    // 2) Background handler
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // 3) Permission iOS (et Android 13+)
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(
      alert: true, badge: true, sound: true, provisional: false,
    );

    // 4) Local notifications (foreground)
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings();
    await _local.initialize(const InitializationSettings(android: androidInit, iOS: iosInit));

    // 5) Obtenir / envoyer le device token au backend
    final token = await messaging.getToken();
    if (token != null) {
      try {
        // ⚠️ Corrige l’URL backend -> /me/devices (voir plus bas la correction ApiService)
        await _api.registerDeviceToken(token: token, platform: "flutter");
      } catch (e) {
        // ignore: print
        print('registerDeviceToken error: $e');
      }
    }

    // 6) Ecouter les refresh de token
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      try {
        await _api.registerDeviceToken(token: newToken, platform: "flutter");
      } catch (e) {
        // ignore
      }
    });

    // 7) Notifications reçues EN AVANT-PLAN -> montrer une bannière locale
    FirebaseMessaging.onMessage.listen((RemoteMessage rm) async {
      final title = rm.notification?.title ?? 'Notification';
      final body = rm.notification?.body ?? '';
      await _local.show(
        rm.hashCode,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails('default', 'Messages'),
          iOS: DarwinNotificationDetails(),
        ),
        payload: rm.data.isNotEmpty ? rm.data.toString() : null,
      );
    });

    // 8) App ouverte via tap sur notif (app en background)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage rm) {
      _handleNavigationFromData(context, rm.data, isTutorApp: isTutorApp);
    });

    // 9) App démarrée depuis une notif (app terminated)
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      _handleNavigationFromData(context, initial.data, isTutorApp: isTutorApp);
    }
  }

  static void _handleNavigationFromData(
    BuildContext context,
    Map<String, dynamic> data, {
    required bool isTutorApp,
  }) {
    final type = (data['type'] ?? data['action'])?.toString();
    if (type == null) return;

    // 1) Le cas qui nous intéresse : nouvelle demande instantanée
    if (type == 'new_help_request') {
      final helpId = (data['help_request_id'] ?? data['helpRequestId'])?.toString();
      if (helpId == null) return;

      if (isTutorApp) {
        // -> Ouvre l’écran d’auto-join côté tuteur
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TutorInstantJoinScreen(forcedHelpRequestId: helpId),
          ),
        );
      } else {
        // Côté étudiant : selon ton UX, tu peux rouvrir le dialog,
        // ou simplement afficher un SnackBar etc.
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Un tuteur est disponible, ouvre la demande pour discuter')),
        );
      }
    }

    // 2) Optionnel: “tutor_joined”
    if (type == 'tutor_joined' && !isTutorApp) {
      // Ici, tu peux rouvrir la modale de chat si tu l’avais fermée
      // (à condition d’avoir gardé l’helpRequestId sous la main).
    }
  }
}

// student_app/lib/services/push_notifications.dart
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

// ApiService (exporté par tutorat_core)
import 'package:tutorat_core/tutorat_core.dart';

// Le dialog de chat instantané côté étudiant
import '../widgets/instant_session_dialog.dart';

class PushNotifications {
  static bool _inited = false;

  /// Initialisation FCM pour l'app Étudiant
  static Future<void> init(
    BuildContext context, {
    required bool isTutorApp, // on garde la même signature, ignoré ici
  }) async {
    if (_inited) return;
    _inited = true;

    await Firebase.initializeApp();

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    // Récupère et enregistre le token auprès de ton backend
    final token = await messaging.getToken();
    if (token != null) {
      try {
        await ApiService().registerDeviceToken(
          token: token,
          platform: _platformString(),
        );
      } catch (_) {
        // Optionnel: log / snackbar
      }
    }

    // Si l'appli était terminée et ouverte via une notif
    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      _handleMessage(context, initial);
    }

    // Foreground
    FirebaseMessaging.onMessage.listen((m) => _handleMessage(context, m));

    // Background -> ouvert par tap
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _handleMessage(context, m));
  }

  static String _platformString() {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'unknown';
  }

  static void _handleMessage(BuildContext context, RemoteMessage m) {
    final data = m.data;
    final type = (data['type'] ?? '').toString();

    switch (type) {
      // Le tuteur a accepté / rejoint : on ouvre la messagerie instantanée
      case 'tutor_joined': {
        final helpRequestId = (data['help_request_id'] ?? data['helpRequestId'] ?? '').toString();
        if (helpRequestId.isEmpty) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => InstantSessionDialog(
            title: m.notification?.title ?? 'Session instantanée',
            subtitle: m.notification?.body ?? 'Le tuteur a rejoint la session.',
            helpRequestId: helpRequestId,
            showSimulateJoinButton: false,
          ),
        );
        break;
      }

      // Notifications “chat_text”, “new_message”, “start”, etc. (optionnel UI)
      case 'chat_text':
      case 'new_message':
      case 'start': {
        final title = m.notification?.title ?? 'Nouvelle activité';
        final body = m.notification?.body ?? '';
        if (ScaffoldMessenger.maybeOf(context) != null) {
          ScaffoldMessenger.of(context)!.showSnackBar(SnackBar(content: Text('$title ${body.isNotEmpty ? "– $body" : ""}')));
        }
        break;
      }

      default:
        // ignore ou instrumentation
        break;
    }
  }
}

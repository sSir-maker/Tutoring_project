// tutor_app/lib/main.dart
import 'package:flutter/material.dart';
import 'package:tutorat_core/services/fcm_service.dart';

import 'screens/login_screen.dart';
import 'screens/tutor_instant_join_screen.dart';

// Garde-fous simples contre les doubles ouvertures
bool _isOpeningInstant = false;
String? _lastOpenedId;
DateTime? _lastOpenedAt;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FcmService.init();

  // Quand une nouvelle demande "instantanée" arrive (FCM: type=new_help_request)
  FcmService.onNewHelpRequest = (String helpRequestId) async {
    final nav = FcmService.navigatorKey.currentState;
    if (nav == null) return;

    // Debounce: ignore si on vient d’ouvrir la même demande dans les 5s
    if (_isOpeningInstant) return;
    if (_lastOpenedId == helpRequestId &&
        _lastOpenedAt != null &&
        DateTime.now().difference(_lastOpenedAt!) < const Duration(seconds: 5)) {
      return;
    }

    _isOpeningInstant = true;
    try {
      // 👉 Ouvre directement l’écran d’auto-join côté tuteur.
      // (TutorInstantJoinScreen, de ton côté, doit appeler acceptInstantHelpRequest()
      // puis afficher le même InstantSessionDialog que l’étudiant, avec le même ID.)
      await nav.push(
        MaterialPageRoute(
          builder: (_) => TutorInstantJoinScreen(
            forcedHelpRequestId: helpRequestId,
          ),
          fullscreenDialog: true,
        ),
      );
    } finally {
      _isOpeningInstant = false;
      _lastOpenedId = helpRequestId;
      _lastOpenedAt = DateTime.now();
    }
  };

  runApp(const TutorApp());
}

class TutorApp extends StatelessWidget {
  const TutorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tutorat - Tuteurs',
      navigatorKey: FcmService.navigatorKey, // navigation depuis le handler FCM
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      home: const LoginScreen(),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:tutorat_core/services/fcm_service.dart';
import 'screens/login_screen.dart';
import 'screens/tutor_instant_join_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Ouvre l’écran d’auto-join quand un push “new_help_request” arrive
  FcmService.onNewHelpRequest = (helpRequestId) {
    final nav = FcmService.navigatorKey.currentState;
    nav?.push(MaterialPageRoute(
      builder: (_) => TutorInstantJoinScreen(forcedHelpRequestId: helpRequestId),
    ));
  };

  await FcmService.init();
  runApp(const TutorApp());
}

class TutorApp extends StatelessWidget {
  const TutorApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tutorat - Tuteurs',
      navigatorKey: FcmService.navigatorKey, // <— ici
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      home: const LoginScreen(),
    );
  }
}

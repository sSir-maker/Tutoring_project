import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/student_root.dart'; // ⟵ ton shell à onglets
import 'screens/register_screen.dart';
import 'screens/register_tutor_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StudentApp());
}

class StudentApp extends StatelessWidget {
  const StudentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tutorat – Étudiant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      initialRoute: '/login',
      routes: {
        '/login'  : (_) => const LoginScreen(),
        '/student': (_) => const StudentRoot(),   // ⟵ IMPORTANT
        '/register': (_) => const RegisterScreen(),   // ← bouton “Inscription Étudiant”
        '/register_tutor': (_) => const RegisterTutorScreen(),
      
      },
      onUnknownRoute: (settings) =>
          MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:tutorat_frontend/screens/register_tutor_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
//import 'screens/register_tutor_screen.dart';
import 'screens/student_root.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tutorat App',
      debugShowCheckedModeBanner: false,
      initialRoute: '/login',
      routes: {
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/register_tutor': (context) => RegisterTutorScreen(),
        //'/home': (context) => const HomeScreen(),
        '/student': (_) => const StudentRoot(),
        // '/tutor': (_) => const TutorRoot(), 
      },
    );
  }
}

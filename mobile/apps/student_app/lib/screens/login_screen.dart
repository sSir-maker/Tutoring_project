import 'package:flutter/material.dart';
//import 'package:tutorat_core/api.dart';
import 'package:tutorat_core/tutorat_core.dart';
import 'package:tutorat_core/services/api_service.dart';
import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:io' show Platform;

//import 'dart:convert';
//import 'dart:io';
//import 'package:flutter/foundation.dart';
//import 'package:http/http.dart' as http;


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _api = ApiService();
  String? _error;
  bool _loading = false;

  // 
  
  Future<void> _login() async {
    setState(() { _loading = true; _error = null; });
    try {
      // 1) login -> stocke un jeton NON NUL, sinon exception
      await _api.login(_emailController.text.trim(), _passwordController.text);


      // FCM token -> backend (non bloquant)
      try {
        final fcmToken = await FirebaseMessaging.instance.getToken()
            .timeout(const Duration(seconds: 5));
        if (fcmToken != null) {
          await _api.registerDeviceToken(
            token: fcmToken,
            platform: Platform.isIOS ? 'ios' : 'android',
          );
        }
      } catch (_) {
        // FCM non disponible ou timeout - on continue quand même
        debugPrint('FCM token non disponible');
      }

      // 2) on récupère le profil
      final me = await _api.getCurrentUser();

      if (!mounted) return;

      // 3) route selon le type d'utilisateur
      // (pour l'instant tout le monde vers /student)
      //Navigator.pushReplacementNamed(context, '/student');
      Navigator.of(context).pushNamedAndRemoveUntil('/student', (route) => false);

    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _loading = false; });
    }
  }

@override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Connexion')),
      body: Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Formulaire de connexion
                TextField(
                  controller: _emailController,
                  decoration: InputDecoration(labelText: "Email"),
                  keyboardType: TextInputType.emailAddress,
                ),
                SizedBox(height: 10),
                TextField(
                  controller: _passwordController,
                  decoration: InputDecoration(labelText: "Mot de passe"),
                  obscureText: true,
                ),
                SizedBox(height: 10),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: Colors.red)),
                SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loading ? null : _login,
                  child: Text(_loading ? "Connexion..." : "Connexion"),
                ),
                SizedBox(height: 30),

                // Les deux boutons d'inscription bien séparés
                Text(
                  "Vous n'avez pas encore de compte ? Faites le rapidement, future grande personalite :)",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, '/register');
                  },
                  icon: Icon(Icons.person_add),
                  label: Text("Inscription Étudiant"),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                ),
                SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, '/register_tutor');
                  },
                  icon: Icon(Icons.school),
                  label: Text("Inscription Tuteur"),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
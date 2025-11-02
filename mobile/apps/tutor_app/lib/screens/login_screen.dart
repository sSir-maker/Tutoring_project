import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
//import 'package:tutor_app/screens/tutor_instant_join_screen.dart';
import 'package:tutorat_core/services/api_service.dart';
//import 'package:tutorat_core/services/fcm_service.dart';
import 'tutor_home_shell.dart';
import 'register_tutor_screen.dart';
import 'dart:io' show Platform;
//import 'package:firebase_messaging/firebase_messaging.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  final _api = ApiService();
  String? _err; bool _loading=false;

  Future<void> _login() async {
    setState(()=>_loading=true);
    try {
      await _api.login(_email.text.trim(), _pwd.text);
      final me = await _api.getCurrentUser();
      if (me.isTutor != true) {
        setState(() => _err = "Ce compte n'est pas un tuteur.");
        return;
      }

      //  👉 Récupère le FCM token sans casser le flux si null
    //   final fcmToken = await FirebaseMessaging.instance.getToken();//FcmService.waitForFcmToken();
    //   if (fcmToken != null && fcmToken.isNotEmpty) {
    //     try{
    //     await _api.registerDeviceToken(token: fcmToken, platform: Platform.isIOS ? 'ios' : 'android');
    //   } catch(_){
    //       // n'empeche pas la connexion
    //   }
    // }

      if (!mounted) return;
      //Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TutorHomeShell()));
    } catch (e) {
      setState(()=>_err=e.toString());
    } finally {
      setState(()=>_loading=false);
    }
    // Enregistrer le token FCM côté backend
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await _api.registerDeviceToken(token: fcmToken, platform: Platform.isIOS ? 'ios' : 'android');
      }
    } catch (_) { /* ignore */ }

    //Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TutorHomeShell()));

    Navigator.pushReplacement(
      // ignore: use_build_context_synchronously
      context,
      MaterialPageRoute(builder: (_) => const TutorHomeShell()), //TutorInstantJoinScreen()),
    );

    // Passer le tuteur "en service"
    try {
      await _api.updateTutorStatus(isOnDuty: true);
    } catch (_) { /* ignore */ }

  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connexion Tuteur')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email')),
          TextField(controller: _pwd, decoration: const InputDecoration(labelText: 'Mot de passe'), obscureText: true),
          const SizedBox(height: 12),
          if (_err != null) Text(_err!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: _loading?null:_login, child: Text(_loading?'Connexion...':'Connexion')),
         const SizedBox(height: 8),
          TextButton(                                        // <-- AJOUT
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterTutorScreen()));
            },
            child: const Text("Créer un compte"),
          ) 
        ]),
      ),
    );
  }
}

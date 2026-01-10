import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:tutorat_core/services/api_service.dart';
import 'package:tutorat_core/services/fcm_service.dart';

import 'tutor_home_shell.dart';
import 'register_tutor_screen.dart';
// Si tu veux aller direct vers l’écran d’auto-join après login, importe et utilise :
// import 'tutor_instant_join_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  final _api = ApiService();
  String? _err;
  bool _loading = false;

  Future<void> _login() async {
    setState(() => _loading = true);
    try {
      // 1) Auth + stockage du JWT (assuré par ApiService.login)
      await _api.login(_email.text.trim(), _pwd.text);

      // 2) Vérifier le profil
      final me = await _api.getCurrentUser();
      if (me.isTutor != true) {
        setState(() {
          _err = "Ce compte n'est pas un compte tuteur.\nVeuillez créer un compte tuteur ou utiliser un compte existant.";
        });
        // Déconnexion pour permettre la création d'un nouveau compte
        await _api.logout();
        return; // -> le finally remettra _loading à false
      }

      // 3) Récupérer/Enregistrer le token FCM (via service centralisé)
      try {
        final tok = await FcmService.waitForFcmToken();
        if (tok != null && tok.isNotEmpty) {
          await _api.registerDeviceToken(
            token: tok,
            platform: Platform.isIOS ? 'ios' : 'android',
          );
        }
      } catch (_) {
        // On n’empêche pas la connexion si l’enregistrement FCM échoue,
        // mais logge éventuellement pour debug
      }

      // 4) Passer le tuteur en "service" dès maintenant
      try {
        await _api.updateTutorStatus(isOnDuty: true);
      } catch (_) {
        // idem, ne bloque pas la navigation
      }

      if (!mounted) return;

      // 5) Navigation après setup OK
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const TutorHomeShell()),
        // Ou directement vers l’auto-join si tu veux enchaîner :
        // MaterialPageRoute(builder: (_) => const TutorInstantJoinScreen()),
      );
    } catch (e) {
      setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connexion Tuteur')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
          ),
          TextField(
            controller: _pwd,
            decoration: const InputDecoration(labelText: 'Mot de passe'),
            obscureText: true,
          ),
          const SizedBox(height: 12),
          if (_err != null)
            Text(_err!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _loading ? null : _login,
            child: Text(_loading ? 'Connexion...' : 'Connexion'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loading
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const RegisterTutorScreen(),
                      ),
                    );
                  },
            child: const Text("Créer un compte"),
          ),
        ]),
      ),
    );
  }
}

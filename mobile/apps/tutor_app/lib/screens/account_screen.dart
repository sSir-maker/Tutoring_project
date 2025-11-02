import 'package:flutter/material.dart';
import 'package:tutorat_core/tutorat_core.dart';
import 'login_screen.dart';

class AccountScreen extends StatelessWidget {
  AccountScreen({super.key});
  final _api = ApiService();

  Future<void> _logout(BuildContext context) async {
    await _api.logout();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compte')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Vous êtes connecté en tant que tuteur.', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout),
            label: const Text('Se déconnecter'),
          ),
        ]),
      ),
    );
  }
}

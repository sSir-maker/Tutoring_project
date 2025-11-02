import 'package:flutter/material.dart';
//import '../services/api_service.dart';
import 'package:tutorat_core/tutorat_core.dart';

class StudentAccountScreen extends StatefulWidget {
  const StudentAccountScreen({super.key});
  @override
  State<StudentAccountScreen> createState() => _StudentAccountScreenState();
}

class _StudentAccountScreenState extends State<StudentAccountScreen> {
  final _api = ApiService();

  // Controllers des champs
  final _first = TextEditingController();
  final _last  = TextEditingController();

  String? _msg;
  bool _msgIsError = false;
  bool _loading = true; // on affiche un loader pendant la récupération du profil

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final me = await _api.getCurrentUser(); // appelle GET /me
      _first.text = me.firstName ?? '';
      _last.text  = me.lastName  ?? '';
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = null;
      });
    } catch (e) {
      // Si pas de jeton ou 401, renvoie au login
      final message = e.toString();
      if (message.contains('Aucun jeton') || message.contains('401')) {
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
        return;
      }
      if (!mounted) return;
      setState(() {
        _msg = message;
        _msgIsError = true;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    try {
      await _api.updateProfile(firstName: _first.text.trim(), lastName: _last.text.trim());
      if (!mounted) return;
      setState(() {
        _msg = 'Profil mis à jour.';
        _msgIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _msg = e.toString();
        _msgIsError = true;
      });
    }
  }

  Future<void> _testPing() async {
    try {
      final res = await _api.ping();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ping OK: $res')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ping FAIL: $e')),
      );
    }
  }

  Future<void> _logout() async {
    await _api.logout(); // efface le token
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compte')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(controller: _first, decoration: const InputDecoration(labelText: 'Prénom')),
                TextField(controller: _last,  decoration: const InputDecoration(labelText: 'Nom')),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: _save, child: const Text('Enregistrer')),
                if (_msg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _msg!,
                      style: TextStyle(color: _msgIsError ? Colors.red : Colors.green),
                    ),
                  ),
                const Divider(),

                // 🔧 DIAGNOSTIC RÉSEAU
                ListTile(
                  leading: const Icon(Icons.wifi_tethering),
                  title: const Text('Tester la connexion API'),
                  onTap: _testPing,
                ),

                const Divider(),
                SwitchListTile(
                  value: true,
                  onChanged: (_){},
                  title: const Text('Notifications'),
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Se déconnecter'),
                  onTap: _logout,
                ),
              ],
            ),
    );
  }
}

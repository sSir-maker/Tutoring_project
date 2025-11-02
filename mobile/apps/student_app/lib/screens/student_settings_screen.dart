import 'package:flutter/material.dart';
//import '../services/api_service.dart';
import 'package:tutorat_core/tutorat_core.dart';


class StudentSettingsScreen extends StatefulWidget {
  const StudentSettingsScreen({super.key});

  @override
  State<StudentSettingsScreen> createState() => _StudentSettingsScreenState();
}

class _StudentSettingsScreenState extends State<StudentSettingsScreen> {
  bool _dark = false;
  String _lang = 'en';
  final _api = ApiService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          SwitchListTile(
            value: _dark, onChanged: (v) => setState(() => _dark = v),
            title: const Text('Dark mode'),
          ),
          ListTile(
            title: const Text('Language'),
            trailing: DropdownButton<String>(
              value: _lang,
              items: const [
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'fr', child: Text('Français')),
              ],
              onChanged: (v) => setState(() => _lang = v!),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms & Privacy'),
            onTap: () {},
          ),
          
         ListTile(
            leading: const Icon(Icons.wifi_tethering),
            title: const Text('Tester la connexion API'),
            onTap: () async {
              try {
                final msg = await _api.ping();
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ping OK: $msg')));
              } catch (e) {
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ping FAIL: $e')));
              }
            },
          ),
          
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              // TODO: clear token & go /login
              Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
            },
          )
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../services/api_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _api = ApiService();
  String? _error;
  bool _loading = false;

  void _login() async {
    setState(() { _loading = true; _error = null; });
    try {
      await _api.login(_emailController.text, _passwordController.text);
      
      if (!mounted) return; // OU: if (!context.mounted) return;
    Navigator.of(context).pushReplacementNamed('/home');
    } catch (e) {
      if(!mounted) return;
      setState(() { _error = e.toString(); });
    } 
    setState(() { _loading = false; });
    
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
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isTutor = false;
  final _api = ApiService();
  String? _error;
  bool _loading = false;

  void _register() async {
    setState(() { _loading = true; _error = null; });
    try {
      await _api.register(_emailController.text, _passwordController.text, _isTutor, subjects: null);
      if (!mounted) return; // <--- Vérification recommandée
      Navigator.pop(context); // Retour a la connexion
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
    setState(() { _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Inscription Etudiant')),
      body: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(controller: _emailController, decoration: InputDecoration(labelText: "Email")),
            TextField(controller: _passwordController, decoration: InputDecoration(labelText: "Mot de passe"), obscureText: true),
           
           //Modification apportee le 1er pour supprimer la case a cocher pour un tutor et le remplacer par une page distincte
            // Row(
            //   children: [
            //     Checkbox(value: _isTutor, onChanged: (v) => setState(() => _isTutor = v ?? false)),
            //     Text("Je veux être tuteur"),
            //   ],
            // ),
            
            if (_error != null) Text(_error!, style: TextStyle(color: Colors.red)),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: _loading ? null : _register,
              child: Text(_loading ? "Inscription..." : "Inscription"),
            ),
          ],
        ),
      ),
    );
  }
}

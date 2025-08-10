import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/user.dart';

class RegisterTutorScreen extends StatefulWidget {
  @override
  State<RegisterTutorScreen> createState() => _RegisterTutorScreenState();
}

class _RegisterTutorScreenState extends State<RegisterTutorScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _api = ApiService();
  List<Subject> subjects = [];
  List<int> selectedSubjectIds = [];
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  void _loadSubjects() async {
    try {
      final fetched = await _api.fetchSubjects();
      setState(() { subjects = fetched; });
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
  }

  void _register() async {
    setState(() { _loading = true; _error = null; });
    try {
      await _api.register(
        _emailController.text,
        _passwordController.text,
        true, // isTutor = true
        subjects: selectedSubjectIds,
      );
      Navigator.pop(context); // Retour à la connexion
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
    setState(() { _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Inscription Tuteur')),
      body: Padding(
        padding: EdgeInsets.all(20),
        child: ListView(
          children: [
            TextField(controller: _emailController, decoration: InputDecoration(labelText: "Email")),
            TextField(controller: _passwordController, decoration: InputDecoration(labelText: "Mot de passe"), obscureText: true),
            SizedBox(height: 16),
            Text("Choisissez vos matières :"),
            ...subjects.map((s) => CheckboxListTile(
                  value: selectedSubjectIds.contains(s.id),
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        selectedSubjectIds.add(s.id);
                      } else {
                        selectedSubjectIds.remove(s.id);
                      }
                    });
                  },
                  title: Text(s.name),
                )),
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

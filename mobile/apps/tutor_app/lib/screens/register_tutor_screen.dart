import 'package:flutter/material.dart';
import 'package:tutorat_core/tutorat_core.dart'; // ApiService, Subject

class RegisterTutorScreen extends StatefulWidget {
  const RegisterTutorScreen({super.key});
  @override
  State<RegisterTutorScreen> createState() => _RegisterTutorScreenState();
}

class _RegisterTutorScreenState extends State<RegisterTutorScreen> {
  final _first = TextEditingController();
  final _last  = TextEditingController();
  final _email = TextEditingController();
  final _pwd   = TextEditingController();

  final _api = ApiService();
  bool _loading = false; String? _err;

  List<Subject> _subjects = [];
  final Set<int> _selected = {};

  @override
  void initState() { super.initState(); _loadSubjects(); }

  Future<void> _loadSubjects() async {
    try {
      final list = await _api.fetchSubjects();
      setState(()=>_subjects = list);
    } catch (e) { setState(()=>_err=e.toString()); }
  }

  Future<void> _register() async {
    setState(()=>_loading=true); _err=null;
    try {
      if (_first.text.trim().isEmpty || _last.text.trim().isEmpty) {
        throw Exception("Nom et prénom sont obligatoires");
      }
      if (_selected.isEmpty) throw Exception("Choisis au moins une matière");

      await _api.registerTutor(
        email: _email.text.trim(),
        password: _pwd.text,
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        subjects: _selected.toList(),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Compte créé. Tu peux te connecter.")));
      Navigator.pop(context);
    } catch (e) {
      setState(()=>_err=e.toString());
    }
    setState(()=>_loading=false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Inscription Tuteur")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _first, decoration: const InputDecoration(labelText: "Prénom *")),
          const SizedBox(height: 8),
          TextField(controller: _last, decoration: const InputDecoration(labelText: "Nom *")),
          const SizedBox(height: 8),
          TextField(controller: _email, decoration: const InputDecoration(labelText: "Email *")),
          const SizedBox(height: 8),
          TextField(controller: _pwd, decoration: const InputDecoration(labelText: "Mot de passe *"), obscureText: true),
          const SizedBox(height: 16),
          const Text("Choisis tes matières *", style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),

          if (_subjects.isEmpty) const Text("Aucune matière (crée-les côté backend via /subjects/)"),
          ..._subjects.map((s) => CheckboxListTile(
                value: _selected.contains(s.id),
                onChanged: (v) {
                  setState(()=> v==true ? _selected.add(s.id) : _selected.remove(s.id));
                },
                title: Text(s.name),
              )),

          if (_err != null) ...[
            const SizedBox(height: 8),
            Text(_err!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _loading?null:_register,
            child: Text(_loading? "Création..." : "Créer mon compte"),
          ),
        ],
      ),
    );
  }
}

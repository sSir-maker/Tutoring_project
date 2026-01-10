import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/user.dart';

class RegisterTutorScreen extends StatefulWidget {
  const RegisterTutorScreen({super.key});

  @override
  State<RegisterTutorScreen> createState() => _RegisterTutorScreenState();
}

class _RegisterTutorScreenState extends State<RegisterTutorScreen> {
  final _firstNameController = TextEditingController();
  final _lastNameController  = TextEditingController();
  final _emailController     = TextEditingController();
  final _passwordController  = TextEditingController();

  final _formKey = GlobalKey<FormState>();
  final _api = ApiService();
  List<Subject> subjects = [];
  List<int> selectedSubjectIds = [];
  String? _error;
  bool _loading = false;
  bool _loadingSubjects = true; // Indicateur de chargement des matières

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSubjects() async {
    setState(() { _loadingSubjects = true; });
    try {
      final fetched = await _api.fetchSubjects();
      setState(() { 
        subjects = fetched;
        _loadingSubjects = false;
        if (_error != null && _error!.contains('matières')) {
          _error = null; // Effacer l'erreur de chargement si succès
        }
      });
    } catch (e) {
      setState(() { 
        _error = 'Erreur chargement matières: ${e.toString()}';
        _loadingSubjects = false;
      });
    }
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    if (selectedSubjectIds.isEmpty) {
      setState(() { _error = "Veuillez choisir au moins une matière."; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await _api.registerTutor(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        subjects: selectedSubjectIds,
        firstName: _firstNameController.text.trim(), //.isEmpty ? null : _firstNameController.text.trim(),
        lastName:  _lastNameController.text.trim(), //.isEmpty  ? null : _lastNameController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
    setState(() { _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inscription Tuteur')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              // Prénom
              TextFormField(
                controller: _firstNameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Prénom'),
                autofillHints: const [AutofillHints.givenName],
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Prénom requis' : null,
              ),
              const SizedBox(height: 12),

              // Nom
              TextFormField(
                controller: _lastNameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nom'),
                autofillHints: const [AutofillHints.familyName],
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
              ),
              const SizedBox(height: 12),

              // Email
              TextFormField(
                controller: _emailController,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                autofillHints: const [AutofillHints.email],
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Email requis';
                  if (!v.contains('@')) return 'Email invalide';
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Mot de passe
              TextFormField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Mot de passe requis';
                  if (v.length < 6) return '6 caractères minimum';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              Text("Choisissez vos matières :", style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              
              // Indicateur de chargement
              if (_loadingSubjects)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(child: CircularProgressIndicator()),
                )
              // Liste des matières avec checkboxes
              else if (subjects.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Text(
                    'Aucune matière disponible',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                )
              else
                ...subjects.map((s) => CheckboxListTile(
                      value: selectedSubjectIds.contains(s.id),
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            selectedSubjectIds.add(s.id);
                          } else {
                            selectedSubjectIds.remove(s.id);
                          }
                          // Effacer l'erreur si une matière est sélectionnée
                          if (selectedSubjectIds.isNotEmpty && _error == "Veuillez choisir au moins une matière.") {
                            _error = null;
                          }
                        });
                      },
                      title: Text(s.name),
                    )),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 8),

              ElevatedButton(
                onPressed: _loading ? null : _register,
                child: Text(_loading ? "Inscription..." : "Inscription"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

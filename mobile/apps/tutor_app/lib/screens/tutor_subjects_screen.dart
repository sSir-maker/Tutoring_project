import 'package:flutter/material.dart';
import 'package:tutorat_core/tutorat_core.dart'; // User, Subject, ApiService

class TutorSubjectsScreen extends StatefulWidget {
  const TutorSubjectsScreen({super.key});
  @override
  State<TutorSubjectsScreen> createState() => _TutorSubjectsScreenState();
}

class _TutorSubjectsScreenState extends State<TutorSubjectsScreen> {
  final _api = ApiService();
  bool _loading = true; String? _err;
  List<Subject> _all = [];
  final Set<int> _selected = {};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(()=>_loading=true); _err=null;
    try {
      final me = await _api.getCurrentUser();       // contient déjà subjects
      final all = await _api.fetchSubjects();       // liste complète
      setState(() {
        _all = all;
        _selected
          ..clear()
          ..addAll((me.subjects ?? []).map((s) => s.id));
      });
    } catch (e) {
      _err = e.toString();
    }
    setState(()=>_loading=false);
  }

  Future<void> _save() async {
    setState(()=>_loading=true);
    try {
      final me = await _api.getCurrentUser();
      final updated = await _api.setTutorSubjects(
        tutorId: me.id!, subjectIds: _selected.toList(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Matières enregistrées')),
      );
      // Optionnel: refresh local
      setState(() {
        _selected
          ..clear()
          ..addAll((updated.subjects ?? []).map((s) => s.id));
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e')),
      );
    }
    setState(()=>_loading=false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes matières'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _err != null
          ? Center(child: Text(_err!))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_all.isEmpty) const Text("Aucune matière (ajoute-les côté backend via /subjects/)"),
                ..._all.map((s) => CheckboxListTile(
                      value: _selected.contains(s.id),
                      onChanged: (v) => setState(() {
                        v == true ? _selected.add(s.id) : _selected.remove(s.id);
                      }),
                      title: Text(s.name),
                    )),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save),
                  label: const Text('Enregistrer'),
                ),
              ],
            ),
    );
  }
}

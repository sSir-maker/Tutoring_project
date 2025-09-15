import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tutorat_frontend/screens/student_places_map_screen.dart';
import '../services/api_service.dart';
import '../models/user.dart';
import '../utils/time_utils.dart';
import '../utils/prefs.dart';
import 'tutor_results_screen.dart';
import '../widgets/intent_sheet.dart';
import '../widgets/pomodoro.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});
  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  final _api = ApiService();

  User? _me;
  List<Subject> _subjects = [];
  String? _error;
  bool _loading = true;

  // exam info (local)
  String? _nextExamSubject;
  DateTime? _nextExamDate;

  // timeline (bookings du jour)
  List<Map<String, dynamic>> _todaysBookings = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    try {
      final me = await _api.getCurrentUser();
      final subs = await _api.fetchSubjects();
      final (esub, edate) = await Prefs.getNextExam();
      DateTime? examDate;
      if (edate != null) {
        final parts = edate.split('-');
        examDate = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      }
      final bookings = await _api.getMyBookings();
      final today = DateTime.now();
      final todays = bookings.where((b) {
        final dt = DateTime.parse(b['scheduled_for']);
        return dt.year == today.year && dt.month == today.month && dt.day == today.day;
      }).toList();

      setState(() {
        _me = me;
        _subjects = subs;
        _nextExamSubject = me.nextExamSubject; //esub;
        _nextExamDate = me.nextExamDate; //examDate;
        _todaysBookings = todays;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Bonjour';
    if (h < 18) return 'Bon après-midi';
    return 'Bonsoir';
  }

  String? _examCountdown() {
    if (_nextExamDate == null || _nextExamSubject == null) return null;
    final now = DateTime.now();
    final diff = _nextExamDate!.difference(DateTime(now.year, now.month, now.day)).inDays;
    if (diff < 0) return '$_nextExamSubject aujourd\'hui ? Courage !';
    if (diff == 0) return '$_nextExamSubject aujourd\'hui';
    return '$_nextExamSubject dans ${diff}j';
    }

  Future<void> _setExam() async {
    Subject? subject = _subjects.isNotEmpty ? _subjects.first : null;
    DateTime date = DateTime.now().add(const Duration(days: 3));
    await showDialog(context: context, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setState) {
        return AlertDialog(
          title: const Text('Prochain examen'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<Subject>(
                value: subject,
                items: _subjects.map((s) => DropdownMenuItem(value: s, child: Text(s.name))).toList(),
                onChanged: (v) => setState(() => subject = v),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx, firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 180)),
                    initialDate: date,
                  );
                  if (picked != null) setState(() => date = picked);
                },
                child: Text('Date: ${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            ElevatedButton(
              onPressed: () async {
                if (subject != null) {
                try {
                  final updated = await _api.setNextExam(subject: subject!.name, date: date);
                  // Mets à jour l’état local depuis la réponse backend
                  setState(() {
                    _nextExamSubject = updated.nextExamSubject;
                    _nextExamDate = updated.nextExamDate;
                  });
                  // ferme la boîte
                  // ignore: use_build_context_synchronously
                  Navigator.pop(ctx);
                } catch (e) {
                  // ignore: use_build_context_synchronously
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
              },
              child: const Text('Enregistrer'),
            ),
          ],
        );
      });
    });
    await _loadAll();
  }

  Future<Position?> _ensureLocationIfNeeded() async {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever || perm == LocationPermission.denied) {
      return null;
    }
    return Geolocator.getCurrentPosition();
  }

  Future<void> _openIntent(String preset) async {
    final result = await showIntentSheet(
      context: context,
      subjects: _subjects,
      presetObjective: preset,
    );
    if (result == null) {
      // L’utilisateur a cliqué “Passer en Recherche” ou Annuler.
      // Tu peux basculer vers l’onglet Recherche ici si tu veux :
      // final root = context.findAncestorStateOfType<_StudentRootState>();
      return;
    }
    // Créer une HelpRequest côté backend
    double? lat, lng;
    if (result.mode != 'online') {
      final pos = await _ensureLocationIfNeeded();
      if (pos != null) { lat = pos.latitude; lng = pos.longitude; }
    }
    await _api.createHelpRequest(
      subjectId: result.subject.id,
      objective: result.objective,
      durationMin: result.durationMin,
      budgetCents: result.budgetCents,
      mode: result.mode,
      latitude: lat,
      longitude: lng,
      description: 'Demande rapide depuis Accueil',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Demande envoyée.')));
  }

  Widget _header() {
    final name = _me?.firstName ?? _me?.email.split('@').first ?? '';
    final greet = '${_greeting()} ${name.isNotEmpty ? name : ''}'.trim();
    final examText = _examCountdown();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(greet, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(examText ?? 'Définis ton prochain examen pour un coaching ciblé.',
                    style: Theme.of(context).textTheme.bodyMedium),
              ]),
            ),
            IconButton(icon: const Icon(Icons.event), onPressed: _setExam),
            if (examText != null)
              Chip(label: Text(examText)), // S’AFFICHE A CÔTÉ
          ],
        ),
      ),
    );
  }

  Widget _weatherAndPlaces() {
    // Placeholder: suggère 2 lieux
    return Card(
      child: ListTile(
        leading: const Icon(Icons.place),
        title: const Text('Lieux calmes proches'),
        subtitle: const Text('Bibliothèque du quartier, Café Lumière'),
        trailing: TextButton(onPressed: () {Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const StudentPlacesMapScreen()),
       );
      }, 
      child: const Text('Voir')),
      ),
    );
  }

  Widget _quickActions() {
    final cards = [
      ('Aide express 15’', 'Aide express'),
      ('Débloquer un exercice', 'Débloquer un exercice'),
      ('Comprendre un concept', 'Comprendre un concept'),
      ('Préparer un examen', 'Préparer un examen'),
    ];
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (title, preset) = (cards[i].$1, cards[i].$2);
          return SizedBox(
            width: 260,
            child: Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: InkWell(
                onTap: () => _openIntent(preset),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: FilledButton.icon(
                          onPressed: () => _openIntent(preset),
                          icon: const Icon(Icons.flash_on),
                          label: const Text('Demander'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _resumeSection() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.play_circle_outline),
        title: const Text('Reprendre là où tu t’es arrêté'),
        subtitle: FutureBuilder(
          future: Future.wait([Prefs.getLastResource(), Prefs.getLastQuiz()]),
          builder: (_, snap) {
            if (!snap.hasData) return const Text('Chargement...');
            final lastResource = snap.data![0];
            final lastQuiz = snap.data![1];
            final parts = <String>[];
            if (lastResource != null) parts.add('Ressource: $lastResource');
            if (lastQuiz != null) parts.add('Quiz: $lastQuiz');
            return Text(parts.isEmpty ? 'Rien pour le moment' : parts.join(' · '));
          },
        ),
        trailing: ElevatedButton(onPressed: () {}, child: const Text('Continuer')),
      ),
    );
  }

  Widget _todayTimeline() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Aujourd’hui', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_todaysBookings.isEmpty)
              const Text('Aucun cours, commence un focus 25 min 😊'),
            for (final b in _todaysBookings) ...[
              ListTile(
                leading: const Icon(Icons.event_available),
                title: Text('Séance avec tuteur #${b['tutor_id']}'),
                subtitle: Text('À ${DateTime.parse(b['scheduled_for']).toLocal()}'),
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    TextButton(onPressed: () {}, child: const Text('Décaler')),
                    FilledButton(onPressed: () {}, child: const Text('Rejoindre')),
                  ],
                ),
              ),
              const Divider(),
            ],
            Pomodoro(minutes: 25),
          ],
        ),
      ),
    );
  }

  Widget _progress() {
    return FutureBuilder(
      future: Future.wait([Prefs.getStreak(), Prefs.getStudyMinutes()]),
      builder: (_, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final streak = snap.data![0] as int;
        final minutes = snap.data![1] as int;
        return Card(
          child: ListTile(
            leading: const Icon(Icons.insights),
            title: const Text('Objectifs & progrès'),
            subtitle: Text('Streak: $streak jours • $minutes min d’étude'),
            trailing: const Text('+ 2 cartes de proba (5 min)'),
          ),
        );
      },
    );
  }

  Widget _careerSpot() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.work_outline),
        title: const Text('Astuce carrière du jour'),
        subtitle: const Text('“Prépare 1 exemple STAR pour les entretiens”'),
        trailing: TextButton(onPressed: () {
          // bascule vers onglet Carrières
          // tu peux aussi utiliser un state manager pour switch d’onglet
        }, child: const Text('Voir')),
      ),
    );
  }

  Widget _resourceSuggestions() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.menu_book),
        title: const Text('Ressources suggérées'),
        subtitle: const Text('Informatique : 1) Complexité 2) POO 3) SQL'),
        trailing: TextButton(onPressed: () {}, child: const Text('Ouvrir')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!));

    return Scaffold(
      appBar: AppBar(title: const Text('Accueil')),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _header(),
            const SizedBox(height: 8),
            _weatherAndPlaces(),
            const SizedBox(height: 8),
            _quickActions(),
            const SizedBox(height: 8),
            _resumeSection(),
            const SizedBox(height: 8),
            _todayTimeline(),
            const SizedBox(height: 8),
            _progress(),
            const SizedBox(height: 8),
            _careerSpot(),
            const SizedBox(height: 8),
            _resourceSuggestions(),
          ],
        ),
      ),
    );
  }
}

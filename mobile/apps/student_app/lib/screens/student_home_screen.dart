import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:student_app/screens/student_places_map_screen.dart';
import 'package:tutorat_core/tutorat_core.dart';
import '../widgets/intent_sheet.dart';
import '../widgets/instant_session_dialog.dart';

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

  // exam info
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

      final bookings = await _api.getMyBookings();
      final today = DateTime.now();
      final todays = bookings.where((b) {
        final dt = DateTime.parse(b['scheduled_for']);
        return dt.year == today.year && dt.month == today.month && dt.day == today.day;
      }).toList();

      setState(() {
        _me = me;
        _subjects = subs;
        _nextExamSubject = me.nextExamSubject;
        _nextExamDate = me.nextExamDate;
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
    if (_subjects.isEmpty) return;
    Subject? subject = _subjects.first;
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
                    setState(() {
                      _nextExamSubject = updated.nextExamSubject;
                      _nextExamDate = updated.nextExamDate;
                    });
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

  // ----------------- Demandes express -----------------
  Future<void> _openIntent(String preset) async {
  final result = await showIntentSheet(
    context: context,
    subjects: _subjects,
    presetObjective: preset,
  );
  if (result == null) return;

  double? lat, lng;
  if (result.mode != 'online') {
    final pos = await _ensureLocationIfNeeded();
    if (pos != null) { lat = pos.latitude; lng = pos.longitude; }
  }

  try {
    // 👉 Cas 1 : Aide express = création d’une "instant help request"
    if (result.objective == 'Aide express') {
      final instantId = await _api.createInstantHelpRequest(
        subjectId: result.subject.id,
        mode: result.mode,     // 'online' ou autre
        note: 'Demande rapide depuis Accueil',
        lat: lat,
        lng: lng,
      );

      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => InstantSessionDialog(
          title: 'Aide express — ${result.subject.name}',
          subtitle: 'En attente d’un tuteur…',
          helpRequestId: instantId.toString(), // même ID pour étudiant/tuteur
          showSimulateJoinButton: false,       // ✅ vrai flux (plus de simulation)
        ),
      );
      return;
    }

    // 👉 Cas 2 : autres objectifs (ex: Entraide, Préparer un examen)
    // (tu gardes ton flux historique createHelpRequest)
    final created = await _api.createHelpRequest(
      subjectId: result.subject.id,
      objective: result.objective,
      durationMin: result.durationMin,
      budgetCents: result.budgetCents,
      mode: result.mode,
      latitude: lat,
      longitude: lng,
      description: 'Demande rapide depuis Accueil',
    );

    final helpRequestId = (created['id'] as int).toString();

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => InstantSessionDialog(
        title: '${result.objective} — ${result.subject.name}',
        subtitle: 'En attente d’un tuteur…',
        helpRequestId: helpRequestId,
        showSimulateJoinButton: false, // tu peux laisser false ici aussi
      ),
    );
  } catch (e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Impossible de demarrer: $e')),
    );
  }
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

  // ----------------- UI allégée -----------------
  Widget _header() {
    final name = _me?.firstName ?? _me?.email.split('@').first ?? '';
    final greet = '${_greeting()} ${name.isNotEmpty ? name : ''}'.trim();
    final examText = _examCountdown();
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person)),
        title: Text(greet, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(examText ?? 'Définis ton prochain examen'),
        trailing: IconButton(icon: const Icon(Icons.event), onPressed: _setExam),
      ),
    );
  }

  Widget _quickIntents() {
    final items = [
      ('Aide express 15’', 'Aide express', Icons.flash_on),
      ('Entraide', 'Entraide', Icons.groups_2),
      ('Préparer un examen', 'Préparer un examen', Icons.school),
    ];
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (title, preset, icon) = (items[i].$1, items[i].$2, items[i].$3);
          return SizedBox(
            width: 220,
            child: Card(
              child: InkWell(
                onTap: () => _openIntent(preset),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 20),
                      const SizedBox(height: 8),
                      Text(title, style: Theme.of(context).textTheme.titleSmall),
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: FilledButton(
                          onPressed: () => _openIntent(preset),
                          child: const Text('Demander'),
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
              const Text('Aucun cours aujourd’hui.'),
            for (final b in _todaysBookings)
              ListTile(
                leading: const Icon(Icons.event_available),
                title: Text('Séance avec tuteur #${b['tutor_id']}'),
                subtitle: Text('À ${DateTime.parse(b['scheduled_for']).toLocal()}'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _twoCards() {
    return Row(
      children: [
        Expanded(
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.place),
              title: const Text('Lieux calmes proches'),
              subtitle: const Text('Bibliothèques, cafés, campus'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StudentPlacesMapScreen()),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.timer),
              title: const Text('Focus 25 min'),
              subtitle: const Text('Démarrer un Pomodoro'),
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text('Respire. 25 minutes, c’est parti !'),
                        SizedBox(height: 12),
                        LinearProgressIndicator(minHeight: 8),
                        SizedBox(height: 12),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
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
            _quickIntents(),
            const SizedBox(height: 8),
            _todayTimeline(),
            const SizedBox(height: 8),
            _twoCards(),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _setExam,
                  icon: const Icon(Icons.event_note),
                  label: const Text('Prochain examen'),
                ),
                OutlinedButton.icon(
                  onPressed: () {}, // TODO: ouvrir Ressources
                  icon: const Icon(Icons.menu_book),
                  label: const Text('Ressources'),
                ),
                OutlinedButton.icon(
                  onPressed: () {}, // TODO: ouvrir Carrières
                  icon: const Icon(Icons.work_outline),
                  label: const Text('Carrières'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

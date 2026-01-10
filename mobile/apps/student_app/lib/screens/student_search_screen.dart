import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:student_app/screens/student_map_results_screen.dart';
import 'package:tutorat_core/tutorat_core.dart'; // ApiService, Subject, TimeOfDayRange, etc.

import '../widgets/intent_sheet.dart';                // Intentions rapides
import '../widgets/instant_session_dialog.dart';      // Dialog de chat instantané

class StudentSearchScreen extends StatefulWidget {
  const StudentSearchScreen({super.key});

  @override
  State<StudentSearchScreen> createState() => _StudentSearchScreenState();
}

class _StudentSearchScreenState extends State<StudentSearchScreen> {
  final _api = ApiService();

  // Bandeau du haut : intentions rapides
  String _modeHeader = 'Tutorat'; // 'Aide express' | 'Entraide' | 'Tutorat'

  // --- Formulaire ---

  // Matières
  List<Subject> _subjects = [];
  Subject? _selectedSubject;

  // Date & plage horaire (début/fin choisis par l’étudiant)
  DateTime? _selectedDate;
  TimeOfDay? _start;
  TimeOfDay? _end;

  // Filtre de mode pour la recherche : 'online' | 'in_person' | 'hybrid'
  String _modeFilter = 'in_person';

  // Localisation calculée si besoin
  double? _lat;
  double? _lng;

  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    try {
      final list = await _api.fetchSubjects();
      setState(() => _subjects = list);
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
      initialDate: _selectedDate ?? now,
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _start ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _end ?? TimeOfDay(hour: (TimeOfDay.now().hour + 1) % 24, minute: 0),
    );
    if (picked != null) setState(() => _end = picked);
  }

  Future<void> _ensureLocation() async {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever || perm == LocationPermission.denied) {
      throw Exception('Location permission denied');
    }
    final pos = await Geolocator.getCurrentPosition();
    _lat = pos.latitude;
    _lng = pos.longitude;
  }

  TimeOfDayRange _range() {
    final s = _start ?? TimeOfDay.now();
    final e = _end ?? TimeOfDay(hour: (s.hour + 1) % 24, minute: s.minute);
    return TimeOfDayRange(s, e);
  }

  // ----------------- Intentions rapides (Aide express / Entraide) -----------------
  Future<void> _openIntent(String preset) async {
    // 1) Ouvre la feuille d’intention (sujet, durée, mode)
    final result = await showIntentSheet(
      context: context,
      subjects: _subjects,
      presetObjective: preset, // "Aide express" ou "Entraide"
    );
    if (result == null) return;

    // 2) Localisation si besoin (on base la décision sur le mode choisi dans l’intention)
    double? lat, lng;
    if (result.mode != 'online') {
      final pos = await _ensureLocationIfNeeded(result.mode);
      if (pos != null) { lat = pos.latitude; lng = pos.longitude; }
    }

    try {
      String helpRequestId;

      if (preset == 'Aide express') {
        // ✅ EXPRESS: on CRÉE d’abord la demande instantanée côté backend
        final id = await _api.createInstantHelpRequest(
          subjectId: result.subject.id,
          mode: result.mode,                // 'online' | 'in_person' | 'hybrid'
          note: result.objective,           // petite note/description
          lat: lat,
          lng: lng,
        );
        helpRequestId = id.toString();
      } else {
        // 🟡 ENTRAIDE (on gardera un flux dédié plus tard) : conserve la création standard
        final created = await _api.createHelpRequest(
          subjectId: result.subject.id,
          objective: result.objective,
          durationMin: result.durationMin,
          budgetCents: result.budgetCents,
          mode: result.mode,
          latitude: lat,
          longitude: lng,
          description: 'Demande rapide depuis Recherche',
        );
        helpRequestId = (created['id'] as int).toString();
      }

      if (!mounted) return;

      // 3) Ouvre la messagerie instantanée (dialog) avec l’ID créé
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => InstantSessionDialog(
          title: '${result.objective} — ${result.subject.name}',
          subtitle: 'En attente d’un tuteur…',
          helpRequestId: helpRequestId,     // <<< requis
          showSimulateJoinButton: false,    // désactivé en prod
          onCallAudio: () {
            // TODO: intégrer l’audio call
          },
          onCallVideo: () {
            // TODO: intégrer la vidéo
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  // accepte un mode facultatif, sinon utilise _modeFilter
  Future<Position?> _ensureLocationIfNeeded([String? mode]) async {
    final m = mode ?? _modeFilter;
    if (m == 'online') return null;
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever || perm == LocationPermission.denied) {
      return null;
    }
    return Geolocator.getCurrentPosition();
  }

  // ----------------- Recherche tutorat classique (avec carte) -----------------
  Future<void> _search() async {
    setState(() { _error = null; _loading = true; });
    try {
      if (_selectedSubject == null) throw Exception('Please choose a subject');
      if (_selectedDate == null) throw Exception('Please choose a date');
      if (_start == null || _end == null) throw Exception('Choisis une plage horaire');

      // Localisation requise si présentiel/hybride (pour la carte & distance)
      if (_modeFilter != 'online') {
        await _ensureLocation();
      } else {
        // Online: point de référence par défaut (Montréal) pour éviter les NPE
        _lat ??= 45.5017;
        _lng ??= -73.5673;
      }

      final range = _range();
      final desiredDayOfWeek = (_selectedDate!.weekday + 6) % 7; // Mon=0..Sun=6

      final results = await _api.advancedSearchTutors(
        subjectId: _selectedSubject!.id,
        latitude: _lat!,
        longitude: _lng!,
        date: _selectedDate!,
        time: range,
        maxDistance: 20,
        mode: _modeFilter,
        onDutyOnly: true,
      );

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StudentMapResultsScreen(
            results: results,
            latitude: _lat!,
            longitude: _lng!,
            subjectId: _selectedSubject!.id,
            date: _selectedDate!,
            timeRange: range,
            mode: _modeFilter,
            durationMin: ((range.end.hour * 60 + range.end.minute) -
                          (range.start.hour * 60 + range.start.minute)).clamp(15, 240),
            desiredDayOfWeek: desiredDayOfWeek,
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _intentChips() {
    // Bandeau “Aide express / Entraide / Tutorat”
    final items = ['Aide express', 'Entraide', 'Tutorat'];
    return Wrap(
      spacing: 8, runSpacing: 8,
      children: items.map((label) {
        final selected = _modeHeader == label;
        return ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) async {
            setState(() => _modeHeader = label);
            if (label == 'Aide express' || label == 'Entraide') {
              await _openIntent(label);
            }
          },
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recherche')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1) Intentions rapides (identique à l’accueil)
          _intentChips(),
          const SizedBox(height: 16),

          // 2) Recherche tutorat classique
          const Text('What subject do you need help with?'),
          const SizedBox(height: 8),
          DropdownButtonFormField<Subject>(
            decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Choose your subject'),
            items: _subjects.map((s) => DropdownMenuItem(value: s, child: Text(s.name))).toList(),
            initialValue: _selectedSubject,
            onChanged: (v) => setState(() => _selectedSubject = v),
          ),

          const SizedBox(height: 16),
          const Text('When do you need help?'),
          const SizedBox(height: 8),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'yyyy-mm-dd'),
              child: Text(
                _selectedDate == null
                  ? 'Select date'
                  : '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2,'0')}-${_selectedDate!.day.toString().padLeft(2,'0')}',
              ),
            ),
          ),

          const SizedBox(height: 16),
          const Text('Time window'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickStart,
                  icon: const Icon(Icons.access_time),
                  label: Text(_start == null
                    ? 'Start'
                    : '${_start!.hour.toString().padLeft(2,'0')}:${_start!.minute.toString().padLeft(2,'0')}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickEnd,
                  icon: const Icon(Icons.timelapse),
                  label: Text(_end == null
                      ? 'End'
                      : '${_end!.hour.toString().padLeft(2,'0')}:${_end!.minute.toString().padLeft(2,'0')}'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Text('Mode'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('En ligne'),
                selected: _modeFilter == 'online',
                onSelected: (_) => setState(() => _modeFilter = 'online'),
              ),
              ChoiceChip(
                label: const Text('Présentiel'),
                selected: _modeFilter == 'in_person',
                onSelected: (_) => setState(() => _modeFilter = 'in_person'),
              ),
              ChoiceChip(
                label: const Text('Hybride'),
                selected: _modeFilter == 'hybrid',
                onSelected: (_) => setState(() => _modeFilter = 'hybrid'),
              ),
            ],
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loading ? null : _search,
            icon: _loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.search),
            label: Text(_loading ? 'Searching...' : 'Search'),
          ),
        ],
      ),
    );
  }
}

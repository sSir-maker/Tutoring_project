import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../models/user.dart';
import 'tutor_results_screen.dart';
import '../utils/time_utils.dart'; 

//Debut reel du code

class StudentSearchScreen extends StatefulWidget {
  const StudentSearchScreen({super.key});

  @override
  State<StudentSearchScreen> createState() => _StudentSearchScreenState();
}

class _StudentSearchScreenState extends State<StudentSearchScreen> {
  final _api = ApiService();

  // Top options
  String _mode = 'Aide Express'; // 'Aide Express' | 'Solidarité' | 'Tutorat'

  // Form fields
  List<Subject> _subjects = [];
  Subject? _selectedSubject;

  DateTime? _selectedDate;
  String? _timePref; // 'Morning' | 'Afternoon' | 'Evening' | 'Exact time'
  TimeOfDay? _exactTime; // si "Exact time"

  String? _locationPref; // 'Online' | 'Near me' | 'Hybrid'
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

  Future<void> _pickExactTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: TimeOfDay.now().hour, minute: 0),
    );
    if (picked != null) setState(() => _exactTime = picked);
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

  // Convertit la préférence en plage horaire
  TimeOfDayRange _timeRangeFromPref() {
    switch (_timePref) {
      case 'Morning':
        return TimeOfDayRange(const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 12, minute: 0));
      case 'Afternoon':
        return TimeOfDayRange(const TimeOfDay(hour: 12, minute: 0), const TimeOfDay(hour: 17, minute: 0));
      case 'Evening':
        return TimeOfDayRange(const TimeOfDay(hour: 17, minute: 0), const TimeOfDay(hour: 21, minute: 0));
      case 'Exact time':
        final t = _exactTime ?? const TimeOfDay(hour: 19, minute: 0);
        // plage 1h par défaut autour de l'heure exacte
        return TimeOfDayRange(t, TimeOfDay(hour: (t.hour + 1) % 24, minute: t.minute));
      default:
        // fallback "now → +2h"
        final now = TimeOfDay(hour: TimeOfDay.now().hour, minute: 0);
        return TimeOfDayRange(now, TimeOfDay(hour: (now.hour + 2) % 24, minute: 0));
    }
  }

  Future<void> _search() async {
    setState(() { _error = null; _loading = true; });
    try {
      if (_selectedSubject == null) throw Exception('Please choose a subject');
      if (_selectedDate == null) throw Exception('Please choose a date');
      if (_locationPref == null) throw Exception('Please choose a location');

      // Gère localisation si besoin
      if (_locationPref != 'Online') {
        await _ensureLocation();
      } else {
        // Pour Online, on peut garder des coords nulles -> on met Montréal centre par défaut pour éviter backend fail
        _lat ??= 45.5017; _lng ??= -73.5673;
      }

      final range = _timeRangeFromPref();

      final results = await _api.advancedSearchTutors(
        subjectId: _selectedSubject!.id,
        latitude: _lat!,
        longitude: _lng!,
        date: _selectedDate!,
        time: range,
      );

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TutorResultsScreen(results: results)),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _modeChip(String label) {
    final selected = _mode == label;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _mode = label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Les trois options en haut
          Wrap(
            spacing: 8, runSpacing: 8,
            children: [
              _modeChip('Aide Express'),
              _modeChip('Entraide'),
              _modeChip('Tutorat'),
            ],
          ),
          const SizedBox(height: 16),

          // Sujet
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
          const Text('Preferred time'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Select time preference'),
            items: const [
              DropdownMenuItem(value: 'Morning', child: Text('Morning (08:00–12:00)')),
              DropdownMenuItem(value: 'Afternoon', child: Text('Afternoon (12:00–17:00)')),
              DropdownMenuItem(value: 'Evening', child: Text('Evening (17:00–21:00)')),
              DropdownMenuItem(value: 'Exact time', child: Text('Exact time')),
            ],
            initialValue: _timePref,
            onChanged: (v) => setState(() => _timePref = v),
          ),
          if (_timePref == 'Exact time') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickExactTime,
              icon: const Icon(Icons.access_time),
              label: Text(_exactTime == null
                  ? 'Pick time'
                  : '${_exactTime!.hour.toString().padLeft(2,'0')}:${_exactTime!.minute.toString().padLeft(2,'0')}'),
            ),
          ],

          const SizedBox(height: 16),
          const Text('Where would you like to meet?'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Choose location'),
            items: const [
              DropdownMenuItem(value: 'Online', child: Text('Online')),
              DropdownMenuItem(value: 'School Near me', child: Text('Near me (in-person)')),
              DropdownMenuItem(value: 'Home', child: Text('Home')),
            ],
            initialValue: _locationPref,
            onChanged: (v) => setState(() => _locationPref = v),
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loading ? null : _search,
            icon: _loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
            label: Text(_loading ? 'Searching...' : 'Search'),
          ),
        ],
      ),
    );
  }
}

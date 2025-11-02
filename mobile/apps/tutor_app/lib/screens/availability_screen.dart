import 'package:flutter/material.dart';
import 'package:tutor_app/screens/tutor_subjects_screen.dart';
import 'package:tutor_app/screens/weekly_availability_screen.dart';
import 'package:tutorat_core/services/api_service.dart';

class AvailabilityScreen extends StatefulWidget {
  const AvailabilityScreen({super.key});
  @override
  State<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends State<AvailabilityScreen> {
  final _api = ApiService();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true; String? _err;

  double _radius = 20;   // <-- AJOUT

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final me = await _api.getCurrentUser();
      _radius = (me.serviceRadiusKm ?? 20).toDouble();            // <-- AJOUT
      final list = await _api.getTutorAvailabilities(me.id!);
      setState(() => _items = list);
    } catch (e) { setState(() => _err = e.toString()); }
    setState(() => _loading = false);
  }

  Future<void> _saveRadius() async {                               // <-- AJOUT
    try {
      await _api.updateTutorSettings(serviceRadiusKm: _radius);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rayon enregistré')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  Future<void> _add() async {
    final res = await showDialog(context: context, builder: (_) => const _AddAvailabilityDialog());
    if (res == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes disponibilités'),
        actions: [
          IconButton(
            tooltip: 'Planning hebdo',
            icon: const Icon(Icons.calendar_view_week),
            onPressed: () async {
              final res = await Navigator.push(context, MaterialPageRoute(builder: (_)=>const WeeklyAvailabilityScreen()));
              if (res == true) _load();
            },
          ),
          IconButton(
            icon: const Icon(Icons.book_outlined),
            tooltip: 'Mes matières',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const TutorSubjectsScreen()));
            },
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _err != null
          ? Center(child: Text(_err!))
          : Column(
              children: [
                // Bloc rayon préféré
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Rayon de préférence (km)', style: TextStyle(fontWeight: FontWeight.bold)),
                      Row(
                        children: [
                          Expanded(
                            child: Slider(
                              value: _radius,
                              min: 2, max: 50, divisions: 48,
                              label: '${_radius.toStringAsFixed(0)} km',
                              onChanged: (v) => setState(() => _radius = v),
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text('${_radius.toStringAsFixed(0)} km', textAlign: TextAlign.right),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: _saveRadius,
                          icon: const Icon(Icons.save),
                          label: const Text('Enregistrer'),
                        ),
                      ),
                    ],
                  ),
                ),
                // Liste des disponibilités
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final it = _items[i];
                      final dow = ['Lun','Mar','Mer','Jeu','Ven','Sam','Dim'][it['day_of_week']];
                      return ListTile(
                        leading: const Icon(Icons.schedule),
                        title: Text('$dow ${it['start_time']} — ${it['end_time']}'),
                        subtitle: Text(
                          '${(it['is_online']==true)?'En ligne':''}'
                          '${(it['is_in_person']==true)? (it['is_online']==true? ' & Présentiel':'Présentiel') : ''}',
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(onPressed: _add, child: const Icon(Icons.add)),
    );
  }
}

class _AddAvailabilityDialog extends StatefulWidget {
  const _AddAvailabilityDialog();
  @override
  State<_AddAvailabilityDialog> createState() => _AddAvailabilityDialogState();
}

class _AddAvailabilityDialogState extends State<_AddAvailabilityDialog> {
  int _day = 0;
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end   = const TimeOfDay(hour: 12, minute: 0);
  bool _online = true, _inPerson = true;
  final _api = ApiService(); bool _saving = false; String? _err;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final me = await _api.getCurrentUser();
      await _api.addAvailability(
        tutorId: me.id!,
        dayOfWeek: _day,
        startTime: '${_start.hour.toString().padLeft(2,'0')}:${_start.minute.toString().padLeft(2,'0')}:00',
        endTime:   '${_end.hour.toString().padLeft(2,'0')}:${_end.minute.toString().padLeft(2,'0')}:00',
        isOnline: _online,
        isInPerson: _inPerson,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) { setState(() => _err = e.toString()); }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajouter une disponibilité'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButton<int>(
          value: _day,
          items: List.generate(7, (i) => DropdownMenuItem(value: i, child: Text(['Lun','Mar','Mer','Jeu','Ven','Sam','Dim'][i]))),
          onChanged: (v) => setState(() => _day = v ?? 0),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(
            onPressed: () async {
              final picked = await showTimePicker(context: context, initialTime: _start);
              if (picked != null) setState(() => _start = picked);
            }, child: Text('Début ${_start.format(context)}'),
          )),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(
            onPressed: () async {
              final picked = await showTimePicker(context: context, initialTime: _end);
              if (picked != null) setState(() => _end = picked);
            }, child: Text('Fin ${_end.format(context)}'),
          )),
        ]),
        const SizedBox(height: 8),
        CheckboxListTile(value: _online, onChanged: (v) => setState(() => _online = v ?? true), title: const Text('En ligne')),
        CheckboxListTile(value: _inPerson, onChanged: (v) => setState(() => _inPerson = v ?? true), title: const Text('Présentiel')),
        if (_err != null) Text(_err!, style: const TextStyle(color: Colors.red)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ElevatedButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Enregistrement...' : 'Enregistrer')),
      ],
    );
  }
}

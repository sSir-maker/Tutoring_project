// tutor_app/lib/screens/tutor_dashboard_screen.dart
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tutorat_core/services/api_service.dart';
import 'package:tutorat_core/tutorat_core.dart'; // si tu exportes les modèles/services depuis le core
import 'tutor_subjects_screen.dart';
import 'weekly_availability_screen.dart';
import 'tutor_request_screen.dart';
import 'tutor_bookings_screen.dart';

class TutorDashboardScreen extends StatefulWidget {
  const TutorDashboardScreen({super.key});
  @override
  State<TutorDashboardScreen> createState() => _TutorDashboardScreenState();
}

class _TutorDashboardScreenState extends State<TutorDashboardScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _err;

  // état affiché
  bool _onDuty = false;
  double _radius = 20;
  User? _me; // modèle User depuis le core

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final me = await _api.getCurrentUser();
      if (me.isTutor != true) {
        setState(() {
          _err = "Ce compte n'est pas un tuteur.";
          _loading = false;
        });
        return;
      }
      setState(() {
        _me = me;
        _onDuty = me.isOnDuty ?? false;
        _radius = (me.serviceRadiusKm ?? 20).toDouble();
        _loading = false;
      });
    } catch (e) {
      setState(() { _err = e.toString(); _loading = false; });
    }
  }

  Future<void> _toggleDuty(bool v) async {
    setState(()=> _onDuty = v);
    try {
      await _api.updateTutorStatus(isOnDuty: v);
      // refresh affichage
      await _load();
    } catch (e) {
      setState(()=> _onDuty = !v);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  Future<void> _saveLocation() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw Exception('Permission localisation refusée');
      }
      final pos = await Geolocator.getCurrentPosition();
      await _api.updateMyLocation(pos.latitude, pos.longitude);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Localisation enregistrée')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  Future<void> _saveRadius() async {
    try {
      await _api.updateTutorSettings(serviceRadiusKm: _radius);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rayon enregistré')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accueil tuteur'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _err != null
          ? Center(child: Text(_err!))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Carte "En service"
                Card(
                  child: SwitchListTile(
                    value: _onDuty,
                    onChanged: _toggleDuty,
                    title: const Text('En service'),
                    subtitle: const Text("Recevoir des demandes maintenant"),
                  ),
                ),

                const SizedBox(height: 12),

                // Carte localisation + rayon
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ma zone d’activité', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _saveLocation,
                                icon: const Icon(Icons.my_location),
                                label: const Text('Enregistrer ma position'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text('Rayon de préférence (km)'),
                        Row(
                          children: [
                            Expanded(
                              child: Slider(
                                value: _radius,
                                min: 2, max: 50, divisions: 48,
                                label: '${_radius.toStringAsFixed(0)} km',
                                onChanged: (v) => setState(()=> _radius = v),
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
                ),

                const SizedBox(height: 12),

                // Raccourcis
                const Text('Raccourcis', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12, runSpacing: 12,
                  children: [
                    _QuickAction(
                      icon: Icons.book_outlined,
                      label: 'Mes matières',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_)=> const TutorSubjectsScreen())),
                    ),
                    _QuickAction(
                      icon: Icons.calendar_view_week,
                      label: 'Planning hebdo',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_)=> const WeeklyAvailabilityScreen())),
                    ),
                    _QuickAction(
                      icon: Icons.inbox_outlined,
                      label: 'Demandes',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_)=> const TutorRequestsScreen())),
                    ),
                    _QuickAction(
                      icon: Icons.event_available_outlined,
                      label: 'Réservations',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_)=> const TutorBookingsScreen())),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // (Optionnel) mini-stats placeholder
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.query_stats),
                    title: const Text('Aujourd’hui'),
                    subtitle: const Text('Sessions confirmées: 0 • En attente: 0'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {}, // plus tard
                  ),
                ),
              ],
            ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: (MediaQuery.of(context).size.width - 16*2 - 12*3) / 2, // 2 par ligne
      child: InkWell(
        onTap: onTap,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            child: Column(
              children: [
                Icon(icon, size: 28),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

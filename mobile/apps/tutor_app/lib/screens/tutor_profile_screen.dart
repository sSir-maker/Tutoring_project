import 'package:flutter/material.dart';
import 'package:tutorat_core/services/api_service.dart';
import 'package:geolocator/geolocator.dart';

class TutorProfileScreen extends StatefulWidget {
  const TutorProfileScreen({super.key});

  @override
  State<TutorProfileScreen> createState() => _TutorProfileScreenState();
}

class _TutorProfileScreenState extends State<TutorProfileScreen> {
  final _api = ApiService();
  final _first = TextEditingController();
  final _last  = TextEditingController();
  String? _msg;

  Future<void> _save() async {
    try {
      await _api.updateProfile(firstName: _first.text.trim(), lastName: _last.text.trim());
      setState(()=>_msg='Profil mis à jour');
    } catch (e) {
      setState(()=>_msg='Erreur: $e');
    }
  }

  Future<void> _updateLocation() async {
    try {
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        setState(()=>_msg='Permission localisation refusée');
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      await _api.updateMyLocation(pos.latitude, pos.longitude);
      setState(()=>_msg='Localisation enregistrée');
    } catch (e) { setState(()=>_msg='Erreur: $e'); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compte')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(controller: _first, decoration: const InputDecoration(labelText: 'Prénom')),
          const SizedBox(height: 8),
          TextField(controller: _last, decoration: const InputDecoration(labelText: 'Nom')),
          const SizedBox(height: 8),
          Row(children: [
            ElevatedButton(onPressed: _save, child: const Text('Enregistrer')),
            const SizedBox(width: 12),
            OutlinedButton(onPressed: _updateLocation, child: const Text('Mettre à jour ma position')),
          ]),
          if (_msg!=null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_msg!)),
        ]),
      ),
    );
  }
}

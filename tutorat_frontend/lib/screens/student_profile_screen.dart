import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../models/user.dart';

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  final _api = ApiService();
  User? _me;
  String? _msg;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await _api.getCurrentUser();
      setState(() { _me = me; _loading = false; });
    } catch (e) {
      setState(() { _msg = e.toString(); _loading = false; });
    }
  }

  Future<void> _updateLocation() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever || perm == LocationPermission.denied) {
        setState(() => _msg = 'Location permission denied');
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      await _api.updateMyLocation(pos.latitude, pos.longitude);
      setState(() => _msg = 'Location updated.');
      await _load();
    } catch (e) {
      setState(() => _msg = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(_me?.email ?? ''),
            subtitle: const Text('Student account'),
          ),
          const SizedBox(height: 12),
          const Text('Personal info', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          // Champs illustratifs (non-connectés backend pour l’instant)
          TextField(decoration: const InputDecoration(labelText: 'Full name')),
          TextField(decoration: const InputDecoration(labelText: 'Phone number')),
          const SizedBox(height: 12),
          const Text('Preferences', style: TextStyle(fontWeight: FontWeight.bold)),
          SwitchListTile(value: true, onChanged: (_) {}, title: const Text('Notifications')),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _updateLocation,
            icon: const Icon(Icons.my_location),
            label: const Text('Update my location'),
          ),
          if (_msg != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_msg!, style: const TextStyle(color: Colors.green)),
          ),
        ],
      ),
    );
  }
}

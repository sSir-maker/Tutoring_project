import 'package:flutter/material.dart';
import 'package:tutorat_core/services/api_service.dart';

class TutorPublicProfileScreen extends StatefulWidget {
  final int tutorId;
  const TutorPublicProfileScreen({super.key, required this.tutorId});

  @override
  State<TutorPublicProfileScreen> createState() => _TutorPublicProfileScreenState();
}

class _TutorPublicProfileScreenState extends State<TutorPublicProfileScreen> {
  final _api = ApiService();
  bool _loading = true; String? _err;
  Map<String, dynamic>? _p;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final p = await _api.getTutorProfileRaw(widget.tutorId);
      setState(()=>_p = p);
    } catch (e) {
      setState(()=>_err = e.toString());
    }
    setState(()=>_loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_err != null) return Scaffold(appBar: AppBar(), body: Center(child: Text(_err!)));

    final p = _p!;
    final fullName = '${(p['first_name'] ?? '')} ${(p['last_name'] ?? '')}'.trim();
    final displayName = fullName.isEmpty ? (p['email'] as String? ?? 'Tuteur') : fullName;
    final subjects = ((p['subjects'] as List?) ?? []).map((e)=>e['name']).join(', ');
    final rateCents = p['hourly_rate_cents'] as int?;
    final avg = p['average_rating'];
    final cnt = p['reviews_count'];

    return Scaffold(
      appBar: AppBar(title: Text(displayName)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(p['bio'] ?? 'Tuteur'),
          ),
          if (subjects.isNotEmpty) const Divider(),
          if (subjects.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.school),
              title: const Text('Matières'),
              subtitle: Text(subjects),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.star_rate),
            title: const Text('Avis'),
            subtitle: Text(
              (avg == null) ? 'Aucun avis' : '${(avg as num).toStringAsFixed(2)} / 5 • $cnt avis',
            ),
          ),
          if (rateCents != null) const Divider(),
          if (rateCents != null)
            ListTile(
              leading: const Icon(Icons.attach_money),
              title: const Text('Tarif'),
              subtitle: Text('${(rateCents/100).toStringAsFixed(2)} \$ / h'),
            ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: ()=> Navigator.pop(context, 'book'),
            icon: const Icon(Icons.calendar_month),
            label: const Text('Réserver une séance'),
          ),
        ],
      ),
    );
  }
}

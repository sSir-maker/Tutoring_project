import 'package:flutter/material.dart';
import '../models/user.dart';
import '../services/api_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<User> tutors = [];
  bool _loading = false;
  String? _error;
  final _api = ApiService();

  // Pour la démo, remplace subjectId, lat, long par tes valeurs
  void _searchTutors() async {
    setState(() { _loading = true; _error = null; });
    try {
      tutors = await _api.searchTutors(
        subjectId: 1,
        latitude: 45.5017,
        longitude: -73.5673,
        maxDistance: 20,
      );
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
    setState(() { _loading = false; });
  }

  @override
  void initState() {
    super.initState();
    _searchTutors();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Accueil')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : tutors.isEmpty
              ? Center(child: Text(_error ?? 'Aucun tuteur trouvé'))
              : ListView.builder(
                  itemCount: tutors.length,
                  itemBuilder: (context, index) {
                    final t = tutors[index];
                    return Card(
                      child: ListTile(
                        title: Text(t.email),
                        subtitle: Text(
                          'Note: ${t.averageRating?.toStringAsFixed(2) ?? 'N/A'}\n'
                          'Distance: ${t.latitude != null && t.longitude != null ? 'voir API' : 'inconnue'}'
                        ),
                        // Tu peux ajouter des boutons pour réserver, voir le profil, etc.
                      ),
                    );
                  },
                ),
    );
  }
}

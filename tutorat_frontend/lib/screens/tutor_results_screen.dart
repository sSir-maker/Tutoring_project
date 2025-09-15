import 'package:flutter/material.dart';
import '../models/user.dart';

class TutorResultsScreen extends StatelessWidget {
  final List<TutorSearchResult> results;
  const TutorResultsScreen({super.key, required this.results});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Results')),
      body: results.isEmpty
          ? const Center(child: Text('No tutors found'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: results.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final r = results[i];
                return Card(
                  child: ListTile(
                    title: Text(r.tutor.email),
                    subtitle: Text(
                      'Avg rating: ${r.averageRating?.toStringAsFixed(2) ?? 'N/A'}\n'
                      'Distance: ${r.distanceKm.toStringAsFixed(2)} km'
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      // TODO: aller vers fiche tuteur / réservation
                    },
                  ),
                );
              },
            ),
    );
  }
}

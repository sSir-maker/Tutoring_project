import 'package:flutter/material.dart';

class StudentCareersScreen extends StatelessWidget {
  const StudentCareersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = const [
      'Astuce: méthode STAR en entretien',
      'Stage dev mobile — Montréal',
      'CV: impact en 2 lignes',
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Carrières')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => Card(
          child: ListTile(
            leading: const Icon(Icons.work_outline),
            title: Text(items[i]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
//import '../models/user.dart';
import 'package:tutorat_core/tutorat_core.dart';

class IntentResult {
  final Subject subject;
  final String objective;   // "Aide express", etc.
  final int durationMin;    // 5/15/30/60
  final int? budgetCents;   // optionnel
  final String mode;        // "online"/"in_person"/"hybrid"
  IntentResult({required this.subject, required this.objective, required this.durationMin, this.budgetCents, required this.mode});
}

Future<IntentResult?> showIntentSheet({
  required BuildContext context,
  required List<Subject> subjects,
  required String presetObjective, // pré-rempli selon la carte
}) {
  Subject? subject;
  String objective = presetObjective;
  int duration = 15;
  String mode = 'online';
  final budgetCtl = TextEditingController();

  return showModalBottomSheet<IntentResult>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            shrinkWrap: true,
            children: [
              Text('Intention', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              DropdownButtonFormField<Subject>(
                decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Matière'),
                items: subjects.map((s) => DropdownMenuItem(value: s, child: Text(s.name))).toList(),
                initialValue: subject,
                onChanged: (v) => setState(() => subject = v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: objective,
                decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Objectif'),
                onChanged: (v) => objective = v,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Durée'),
                initialValue: duration,
                items: const [
                  DropdownMenuItem(value: 5,  child: Text('5 min')),
                  DropdownMenuItem(value: 15, child: Text('15 min')),
                  DropdownMenuItem(value: 30, child: Text('30 min')),
                  DropdownMenuItem(value: 60, child: Text('60 min')),
                ],
                onChanged: (v) => setState(() => duration = v ?? 15),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Modalité'),
                initialValue: mode,
                items: const [
                  DropdownMenuItem(value: 'online', child: Text('En ligne')),
                  DropdownMenuItem(value: 'in_person', child: Text('Présentiel')),
                  DropdownMenuItem(value: 'hybrid', child: Text('Hybride')),
                ],
                onChanged: (v) => setState(() => mode = v ?? 'online'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: budgetCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Budget (en dollar)'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, null),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: subject == null ? null : () {
                        final cents = budgetCtl.text.isEmpty ? null : (double.tryParse(budgetCtl.text) ?? 0) * 100;
                        Navigator.pop(ctx, IntentResult(
                          subject: subject!, objective: objective, durationMin: duration, budgetCents: cents?.toInt(), mode: mode
                        ));
                      },
                      child: const Text('Demander maintenant'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, null), // on laisse l’app basculer vers l’onglet Recherche
                child: const Text('Passer en Recherche'),
              )
            ],
          ),
        ),
      ),
    ),
  );
}

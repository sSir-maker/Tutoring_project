import 'package:flutter/material.dart';
import 'package:tutorat_core/tutorat_core.dart';
import '../widgets/instant_session_dialog.dart'; // <-- on réutilise le même dialog que l’étudiant

class TutorRequestsScreen extends StatefulWidget {
  const TutorRequestsScreen({super.key});
  @override
  State<TutorRequestsScreen> createState() => _TutorRequestsScreenState();
}

class _TutorRequestsScreenState extends State<TutorRequestsScreen> {
  final _api = ApiService();
  bool _loading = true; String? _err;
  List<HelpRequestMatch> _items = [];
  double _radius = 20;

  @override
  void initState() { 
    super.initState(); 
    _load(); 
  }

  Future<void> _load() async {
    try {
      final me = await _api.getCurrentUser();
      if (me.isTutor != true) { 
        setState(()=>_err="Compte non tuteur"); 
      }
      // NOTE: côté backend, assure-toi que /tutors/me/matches inclut bien les demandes instantanées
      final matches = await _api.getTutorMatches(
        maxDistanceKm: _radius, 
        includeWithoutLocation: false,
        // si ton API accepte des flags, tu peux aussi ajouter: includeInstant: true
      );
      setState(()=>_items = matches);
    } catch (e) { 
      setState(()=>_err=e.toString()); 
    }
    setState(()=>_loading=false);
  }

  // Détermine si la demande est "instantanée" sans casser le typage actuel.
  bool _isInstant(dynamic r) {
    try {
      final v = (r as dynamic).isInstant;
      if (v is bool) return v;
    } catch (_) {}
    try {
      final v2 = (r as dynamic).is_instant;
      if (v2 is bool) return v2;
    } catch (_) {}
    // Fallback via l'objective si tu n'as pas encore le champ dans le modèle
    final obj = (r.objective as String?)?.toLowerCase() ?? '';
    return obj.contains('express'); // "Aide express"
  }

  Future<void> _accepter(HelpRequestMatch m) async {
    final r = m.request;
    final isInstant = _isInstant(r);

    if (isInstant) {
      // --------- FLUX INSTANTANÉ : accepter directement + ouvrir la messagerie ---------
      try {
        await _api.acceptInstantHelpRequest(r.id); // <-- nouvelle API (backend /instant/help-requests/{id}/accept)
        if (!mounted) return;

        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => InstantSessionDialog(
            title: '${r.subjectName} — Aide express',
            subtitle: 'Connexion avec l’étudiant…',
            helpRequestId: r.id.toString(),
            showSimulateJoinButton: false,
          ),
        );

        // Après fermeture: on rafraîchit la liste
        if (mounted) _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Echec acceptation instantanée: $e')),
        );
      }
      return;
    }

    // --------- FLUX NON-INSTANTANÉ : on garde exactement ton flow existant ---------
    final me = await _api.getCurrentUser();
    final avs = await _api.getTutorAvailabilities(me.id!);

    if (!mounted) return;
    final result = await showModalBottomSheet<(int, DateTime)>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        int? selectedAvId;
        DateTime selectedDate = DateTime.now().add(const Duration(days: 1));

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom, 
            left: 16, right: 16, top: 16
          ),
          child: StatefulBuilder(
            builder: (ctx, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Choisir un créneau', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                DropdownButton<int>(
                  isExpanded: true,
                  hint: const Text('Disponibilité'),
                  value: selectedAvId,
                  items: avs.map<DropdownMenuItem<int>>((a) {
                    final dow = ['Lun','Mar','Mer','Jeu','Ven','Sam','Dim'][a['day_of_week']];
                    return DropdownMenuItem(
                      value: a['id'] as int,
                      child: Text('$dow ${a['start_time']}–${a['end_time']}'),
                    );
                  }).toList(),
                  onChanged: (v) => setState(() => selectedAvId = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 90)),
                          );
                          if (picked != null) setState(() => selectedDate = picked);
                        },
                        child: Text('Date: ${selectedDate.toString().split(' ').first}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: (selectedAvId == null)
                            ? null
                            : () {
                                Navigator.pop(ctx, (selectedAvId!, selectedDate));
                              },
                        child: const Text('Valider'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );

    if (result == null) return;

    final (avId, date) = result;

    try {
      // choisir une heure dans la dispo: simple == heure de début
      final av = avs.firstWhere((a) => a['id'] == avId);
      final startStr = (av['start_time'] as String); // "HH:MM:SS"
      final parts = startStr.split(':');
      final scheduledFor = DateTime(
        date.year, date.month, date.day, int.parse(parts[0]), int.parse(parts[1])
      );

      await _api.acceptHelpRequest(
        helpRequestId: r.id,
        availabilityId: avId,
        scheduledFor: scheduledFor,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Demande acceptée')));
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  void _refuser(int index) {
    setState(() {
      _items.removeAt(index); // MVP: on retire localement
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_err != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Demandes compatibles')), 
        body: Center(child: Text(_err!)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Demandes compatibles'),
        actions: [
          PopupMenuButton<double>(
            onSelected: (v){ setState(()=>_radius=v); _loading=true; _load(); },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 5,  child: Text('Rayon 5 km')),
              PopupMenuItem(value: 10, child: Text('Rayon 10 km')),
              PopupMenuItem(value: 20, child: Text('Rayon 20 km')),
              PopupMenuItem(value: 50, child: Text('Rayon 50 km')),
            ],
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _items.length,
        separatorBuilder: (_, __)=>const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final m = _items[i];
          final r = m.request;
          final isInstant = _isInstant(r);

          return Card(
            child: ListTile(
              leading: Icon(isInstant ? Icons.bolt_outlined : Icons.help_outline),
              title: Row(
                children: [
                  Expanded(child: Text('${r.subjectName} — ${r.objective ?? "Aide"}')),
                  if (isInstant)
                    const Padding(
                      padding: EdgeInsets.only(left: 6.0),
                      child: Chip(label: Text('Express')),
                    ),
                ],
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (r.description != null) Text(r.description!),
                  Text('Créée le ${r.createdAt}'),
                  if (m.distanceKm != null) Text('~ ${m.distanceKm!.toStringAsFixed(1)} km'),
                  if (r.mode != null) Text('Mode: ${r.mode}'),
                ],
              ),
              isThreeLine: true,
              trailing: Wrap(spacing: 8, children: [
                TextButton(
                  onPressed: () => _refuser(i),
                  child: const Text('Refuser'),
                ),
                ElevatedButton(
                  onPressed: () => _accepter(m),
                  child: Text(isInstant ? 'Accepter (Instant)' : 'Accepter'),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

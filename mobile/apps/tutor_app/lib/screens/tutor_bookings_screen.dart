import 'package:flutter/material.dart';
import 'package:tutorat_core/tutorat_core.dart'; // ApiService, etc.
import 'package:intl/intl.dart';

class TutorBookingsScreen extends StatefulWidget {
  const TutorBookingsScreen({super.key});

  @override
  State<TutorBookingsScreen> createState() => _TutorBookingsScreenState();
}

class _TutorBookingsScreenState extends State<TutorBookingsScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _err;
  List<Map<String, dynamic>> _items = [];
  String _filter = 'all'; // all | pending | confirmed | completed | cancelled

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
        setState(() => _err = "Compte non tuteur");
      } else {
        final list = await _api.getMyBookings(); // renvoie mes bookings (tuteur si is_tutor=true)
        setState(() => _items = list);
      }
    } catch (e) {
      setState(() => _err = e.toString());
    }
    setState(() => _loading = false);
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'all') return _items;
    return _items.where((b) => (b['status'] as String?) == _filter).toList();
  }

  Future<void> _doAction(int bookingId, String action) async {
    try {
      await _api.updateBookingStatus(bookingId: bookingId, action: action);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action "$action" effectuée')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('yyyy-MM-dd HH:mm');

    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_err != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mes réservations')),
        body: Center(child: Text(_err!)),
      );
    }

    final items = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes réservations'),
        actions: [
          PopupMenuButton<String>(
            initialValue: _filter,
            onSelected: (v) => setState(() => _filter = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'all', child: Text('Toutes')),
              PopupMenuItem(value: 'pending', child: Text('En attente')),
              PopupMenuItem(value: 'confirmed', child: Text('Confirmées')),
              PopupMenuItem(value: 'completed', child: Text('Terminées')),
              PopupMenuItem(value: 'cancelled', child: Text('Annulées')),
            ],
            icon: const Icon(Icons.filter_list),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: items.isEmpty
          ? const Center(child: Text('Aucune réservation.'))
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final b = items[i];
                final id = b['id'] as int;
                final status = (b['status'] as String?) ?? 'pending';
                final whenStr = (b['scheduled_for'] as String?) ?? '';
                DateTime? when;
                try {
                  when = DateTime.parse(whenStr);
                } catch (_) {}
                final subtitle = [
                  if (when != null) 'Le ${df.format(when)}',
                  'Étudiant #${b['student_id']}',
                  'Dispo #${b['availability_id']}',
                ].join(' • ');

                return Card(
                  child: ListTile(
                    leading: _statusIcon(status),
                    title: Text('Séance #$id — ${_labelStatus(status)}'),
                    subtitle: Text(subtitle),
                    isThreeLine: true,
                    trailing: _actionsForStatus(id, status),
                  ),
                );
              },
            ),
    );
  }

  Widget _statusIcon(String s) {
    switch (s) {
      case 'confirmed': return const Icon(Icons.check_circle, color: Colors.green);
      case 'completed': return const Icon(Icons.verified, color: Colors.blue);
      case 'cancelled': return const Icon(Icons.cancel, color: Colors.redAccent);
      default: return const Icon(Icons.hourglass_top, color: Colors.amber);
    }
  }

  String _labelStatus(String s) {
    switch (s) {
      case 'confirmed': return 'Confirmée';
      case 'completed': return 'Terminée';
      case 'cancelled': return 'Annulée';
      default: return 'En attente';
    }
  }

  Widget _actionsForStatus(int bookingId, String status) {
    // Règles (côté backend on a aussi sécurisé):
    // - pending: tuteur peut "confirm" ou "cancel"
    // - confirmed: tuteur peut "complete" ou "cancel"
    // - completed/cancelled: pas d’action
    switch (status) {
      case 'pending':
        return Wrap(spacing: 8, children: [
          TextButton(
            onPressed: () => _doAction(bookingId, 'cancel'),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => _doAction(bookingId, 'confirm'),
            child: const Text('Confirmer'),
          ),
        ]);
      case 'confirmed':
        return Wrap(spacing: 8, children: [
          TextButton(
            onPressed: () => _doAction(bookingId, 'cancel'),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => _doAction(bookingId, 'complete'),
            child: const Text('Terminer'),
          ),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }
}

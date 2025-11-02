import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tutorat_core/tutorat_core.dart';

class BookingConfirmationScreen extends StatefulWidget {
  final int bookingId;
  final int? initialAmountCents; // montant retourné par /payments/create-intent
  final String? currency;        // "cad" etc.

  const BookingConfirmationScreen({
    super.key,
    required this.bookingId,
    this.initialAmountCents,
    this.currency,
  });

  @override
  State<BookingConfirmationScreen> createState() => _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  final _api = ApiService();
  Map<String, dynamic>? _booking;
  String? _err;
  Timer? _timer;
  int _pollCount = 0; // limite pour arrêter au bout d’un moment

  @override
  void initState() {
    super.initState();
    _load();                 // 1er load immédiat
    _startPollingStatus();   // puis on poll toutes les 2s
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPollingStatus() {
    _timer = Timer.periodic(const Duration(seconds: 2), (t) async {
      _pollCount++;
      await _load(silent: true);

      // Si confirmé (webhook reçu) ou trop long, on arrête
      final status = (_booking?['status'] as String?) ?? '';
      if (status == 'confirmed' || _pollCount >= 15) {
        t.cancel();
      }
    });
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final b = await _api.getBookingById(widget.bookingId);
      if (!mounted) return;
      setState(() => _booking = b);
    } catch (e) {
      if (!silent && mounted) {
        setState(() => _err = e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('yyyy-MM-dd HH:mm');

    final status = (_booking?['status'] as String?) ?? 'pending';
    DateTime? when;
    final whenStr = (_booking?['scheduled_for'] as String?) ?? '';
    if (whenStr.isNotEmpty) {
      try { when = DateTime.parse(whenStr); } catch (_) {}
    }

    final amount = widget.initialAmountCents;
    final currency = (widget.currency ?? 'cad').toUpperCase();

    return Scaffold(
      appBar: AppBar(title: const Text('Confirmation de réservation')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _err != null
          ? Center(child: Text(_err!, style: const TextStyle(color: Colors.red)))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                  status == 'confirmed' ? Icons.check_circle : Icons.hourglass_top,
                  color: status == 'confirmed' ? Colors.green : Colors.amber,
                ),
                const SizedBox(width: 8),
                Text(
                  status == 'confirmed' ? 'Réservation confirmée' : 'Paiement reçu, en attente de confirmation…',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ]),
              const SizedBox(height: 16),

              if (when != null)
                Text('Quand : ${df.format(when)}'),
              Text('Réservation #${widget.bookingId}'),

              const SizedBox(height: 12),
              if (amount != null)
                Text('Montant payé (estimé) : ${(amount / 100).toStringAsFixed(2)} $currency'),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 12),

              // Boutons d’action
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.home),
                    label: const Text('Accueil'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      // Aller voir “Mes réservations”
                      // Si tu as déjà un écran dédié, navigue vers lui.
                      // Ici on fait juste recharger les bookings côté API pour l’exemple :
                      await _api.getMyBookings();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Réservations mises à jour')),
                      );
                    },
                    icon: const Icon(Icons.event_available),
                    label: const Text('Mes réservations'),
                  ),
                ),
              ]),
            ]),
      ),
    );
  }
}

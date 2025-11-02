import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart' as stripe hide Card;
import 'package:tutorat_core/tutorat_core.dart';
import 'booking_confirmation_screen.dart';

class TutorResultsScreen extends StatefulWidget {
  final List<TutorSearchResult> results;

  // Contexte de recherche
  final int subjectId;
  final DateTime date;
  final TimeOfDayRange timeRange; // plage demandée (début/fin)
  final double latitude;
  final double longitude;
  final String mode;        // 'online' | 'in_person' | 'hybrid'
  final int durationMin;    // ex. 60 (plage demandée)
  final int? desiredDayOfWeek;

  const TutorResultsScreen({
    super.key,
    required this.results,
    required this.subjectId,
    required this.date,
    required this.timeRange,
    required this.latitude,
    required this.longitude,
    required this.mode,
    required this.durationMin,
    this.desiredDayOfWeek,
  });

  @override
  State<TutorResultsScreen> createState() => _TutorResultsScreenState();
}

class _TutorResultsScreenState extends State<TutorResultsScreen> {
  final api = ApiService();
  late Future<PriceEstimate> _futureEstimate;

  @override
  void initState() {
    super.initState();
    _futureEstimate = _loadEstimate();
  }

  // ---------- Helpers temps ----------
  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  int _parseHmsToMinutes(String hms) {
    final p = hms.split(':');
    final h = int.parse(p[0]);
    final m = int.parse(p[1]);
    return h * 60 + m;
  }

  TimeOfDay _todFromMinutes(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

  String _fmtDisplay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';

  bool _availabilityCoversRange(Map<String, dynamic> av, TimeOfDayRange want) {
    final avStart = _parseHmsToMinutes(av['start_time'] as String);
    final avEnd   = _parseHmsToMinutes(av['end_time']   as String);
    final wantStart = _toMinutes(want.start);
    final wantEnd   = _toMinutes(want.end);
    return avStart <= wantStart && avEnd >= wantEnd;
  }

  /// Retourne (availability, overlapRange) ayant le maximum de chevauchement,
  /// ou null si aucun chevauchement >= minOverlapMinutes.
  (Map<String,dynamic>, TimeOfDayRange)? _bestPartialOverlap(
    List<Map<String,dynamic>> avs,
    TimeOfDayRange want, {
    int minOverlapMinutes = 30,
  }) {
    final ws = _toMinutes(want.start);
    final we = _toMinutes(want.end);
    int best = -1;
    Map<String,dynamic>? bestAv;
    TimeOfDayRange? bestRange;

    for (final a in avs) {
      final as_ = _parseHmsToMinutes(a['start_time'] as String);
      final ae  = _parseHmsToMinutes(a['end_time'] as String);
      final oStart = (as_ > ws) ? as_ : ws;
      final oEnd   = (ae  < we) ? ae  : we;
      final overlap = oEnd - oStart;
      if (overlap >= minOverlapMinutes && overlap > best) {
        best = overlap;
        bestAv = a;
        bestRange = TimeOfDayRange(_todFromMinutes(oStart), _todFromMinutes(oEnd));
      }
    }

    if (bestAv == null || bestRange == null) return null;
    return (bestAv, bestRange);
  }

  String _fmtTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

  Future<PriceEstimate> _loadEstimate() {
    final start = _fmtTimeOfDay(widget.timeRange.start);
    final end = _fmtTimeOfDay(widget.timeRange.end);
    return api.getPriceEstimate(
      subjectId: widget.subjectId,
      latitude: widget.latitude,
      longitude: widget.longitude,
      durationMin: widget.durationMin,
      mode: widget.mode,
      desiredDayOfWeek: widget.desiredDayOfWeek ?? ((widget.date.weekday + 6) % 7),
      desiredStartTime: start,
      desiredEndTime: end,
    );
  }

  // ---------- Bottom sheet de confirmation ----------
  Future<bool?> _showConfirmBottomSheet({
    required TutorSearchResult tutor,
    required DateTime date,
    required TimeOfDayRange requested,
    required bool isPartial,
    TimeOfDayRange? proposed,             // seulement si partiel
    PriceEstimate? estimate,              // estimation pricing
  }) {
    final req = '${_fmtDisplay(requested.start)}–${_fmtDisplay(requested.end)}';
    final prop = proposed == null ? null : '${_fmtDisplay(proposed.start)}–${_fmtDisplay(proposed.end)}';

    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16, right: 16, top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Confirmer la réservation',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('Tuteur : ${tutor.tutor.firstName ?? tutor.tutor.email}'),
              Text('Date : ${date.toString().split(' ').first}'),

              const SizedBox(height: 8),
              Text('Plage demandée : $req'),
              if (isPartial) ...[
                const SizedBox(height: 4),
                Text('Créneau proposé : $prop', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: const [
                    Icon(Icons.info_outline, color: Colors.orange, size: 18),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Aucun créneau ne couvre entièrement la plage demandée. '
                        'Nous vous proposons le meilleur chevauchement disponible.',
                        style: TextStyle(color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ],

              if (estimate != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Estimation : '
                  '${(estimate.hourlyCents / 100).toStringAsFixed(2)}\$/h • '
                  'Total ${(estimate.estimatedTotalCents / 100).toStringAsFixed(2)}\$',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text('x${estimate.surgeMultiplier} (offre/demande) • '
                    '${estimate.supplyCount} tuteurs • ${estimate.demandCount} demandes'),
              ],

              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Confirmer'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  // ---------- Réservation (avec fallback partiel + bottom-sheet) ----------
  Future<void> _reserve(TutorSearchResult r) async {
    try {
      final want = widget.timeRange;                     // plage choisie au search
      final day  = (widget.date.weekday + 6) % 7;

      // 1) Dispos du tuteur
      final avs = await api.getTutorAvailabilities(r.tutor.id!);
      if (avs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ce tuteur n’a pas encore de disponibilités.')),
        );
        return;
      }

      // 2) Filtrer sur le jour demandé
      final sameDay = avs.where((a) => (a['day_of_week'] as int?) == day).toList();

      // 3) Chercher une dispo qui couvre toute la plage
      Map<String, dynamic>? chosen;
      bool isPartial = false;
      TimeOfDayRange? overlapRange;

      for (final a in sameDay) {
        if (_availabilityCoversRange(a, want)) {
          chosen = a;
          break;
        }
      }

      // 4) Sinon, meilleur chevauchement (≥ 30 min)
      if (chosen == null) {
        final best = _bestPartialOverlap(sameDay, want, minOverlapMinutes: 30);
        if (best == null) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aucun créneau compatible ce jour pour ce tuteur.')),
          );
          return;
        }
        isPartial = true;
        chosen = best.$1;
        overlapRange = best.$2;
      }

      // 5) Estimation : réutilise l’estimation initiale si full,
      //    sinon recalcule pour la durée chevauchée.
      PriceEstimate? estimate;
      try {
        if (!isPartial) {
          estimate = await _futureEstimate;
        } else {
          final ovMinutes = _toMinutes(overlapRange!.end) - _toMinutes(overlapRange.start);
          estimate = await api.getPriceEstimate(
            subjectId: widget.subjectId,
            latitude: widget.latitude,
            longitude: widget.longitude,
            durationMin: ovMinutes,
            mode: widget.mode,
            desiredDayOfWeek: (widget.date.weekday + 6) % 7,
            desiredStartTime: _fmtTimeOfDay(overlapRange.start),
            desiredEndTime:   _fmtTimeOfDay(overlapRange.end),
          );
        }
      } catch (_) {
        estimate = null; // on continue même sans estimation
      }

      // 6) Bottom-sheet de confirmation
      final ok = await _showConfirmBottomSheet(
        tutor: r,
        date: widget.date,
        requested: want,
        isPartial: isPartial,
        proposed: isPartial ? overlapRange : null,
        estimate: estimate,
      );
      if (ok != true) return;

      // 7) Calculer scheduled_for
      final startForBooking = isPartial ? overlapRange!.start : want.start;
      final startMin = _toMinutes(startForBooking);
      final scheduledFor = DateTime(
        widget.date.year,
        widget.date.month,
        widget.date.day,
        startMin ~/ 60,
        startMin % 60,
      );

      // 8) Créer la réservation
      final booking = await api.createBooking(
        tutorId: r.tutor.id!,
        availabilityId: chosen['id'] as int,
        scheduledFor: scheduledFor,
      );
      final bookingId = booking['id'] as int;

      // 9) PaymentIntent (le backend renvoie client_secret)
      final intent = await api.createPaymentIntent(
        bookingId: bookingId,
        currency: 'cad',
      );
      final clientSecret = intent['client_secret'] as String;

      // 10) Stripe PaymentSheet
      await stripe.Stripe.instance.initPaymentSheet(
        paymentSheetParameters: stripe.SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: merchantDisplayName,
          style: ThemeMode.system,
          allowsDelayedPaymentMethods: true,
        ),
      );
      await stripe.Stripe.instance.presentPaymentSheet();

      if (!mounted) return;

      // 11) Confirmation
      final amountCents = (intent['amount_cents'] as int?);
      final currency = (intent['currency'] as String?);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(
            bookingId: bookingId,
            initialAmountCents: amountCents,
            currency: currency,
          ),
        ),
      );
    } on stripe.StripeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paiement annulé/échoué: ${e.error.localizedMessage ?? e.toString()}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.results;

    return Scaffold(
      appBar: AppBar(title: const Text('Results')),
      body: results.isEmpty
          ? const Center(
              child: Text(
                'Je suis désolé, aucun tuteur n’est disponible selon vos critères de recherche.\n'
                'Réessayez plus tard ou consultez les ressources.',
                textAlign: TextAlign.center,
              ),
            )
          : FutureBuilder<PriceEstimate>(
              future: _futureEstimate,
              builder: (ctx, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }

                final est = snap.data;
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final r = results[i];
                    final title = (r.tutor.firstName != null && r.tutor.firstName!.isNotEmpty)
                        ? '${r.tutor.firstName} ${r.tutor.lastName ?? ''}'.trim()
                        : r.tutor.email;

                    final subtitle = [
                      'Note: ${r.averageRating?.toStringAsFixed(2) ?? 'N/A'}',
                      'Distance: ${r.distanceKm.toStringAsFixed(2)} km',
                      if (est != null)
                        '≈ ${(est.hourlyCents / 100).toStringAsFixed(2)}\$/h • '
                        'Total ≈ ${(est.estimatedTotalCents / 100).toStringAsFixed(2)}\$',
                    ].join('\n');

                    return Card(
                      child: ListTile(
                        title: Text(title),
                        subtitle: Text(subtitle),
                        trailing: ElevatedButton(
                          onPressed: () => _reserve(r),
                          child: const Text('Réserver'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

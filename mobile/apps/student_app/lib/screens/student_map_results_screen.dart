// student_app/lib/screens/student_map_results_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:latlong2/latlong.dart';
import 'package:tutorat_core/tutorat_core.dart'; // TutorSearchResult, ApiService, TimeOfDayRange, PriceEstimate, constants
import 'tutor_results_screen.dart';
import 'tutor_public_profile_screen.dart';
import 'booking_confirmation_screen.dart';

class StudentMapResultsScreen extends StatefulWidget {
  final List<TutorSearchResult> results;
  final double latitude;
  final double longitude;

  // paramètres pour estimation & retour vers liste
  final int subjectId;
  final DateTime date;
  final TimeOfDayRange timeRange; // <-- plage demandée (début/fin)
  final String mode;              // 'online' | 'in_person' | 'hybrid'
  final int durationMin;          // ex: 60
  final int desiredDayOfWeek;     // 0=Mon..6=Sun

  const StudentMapResultsScreen({
    super.key,
    required this.results,
    required this.latitude,
    required this.longitude,
    required this.subjectId,
    required this.date,
    required this.timeRange,
    required this.mode,
    required this.durationMin,
    required this.desiredDayOfWeek,
  });

  @override
  State<StudentMapResultsScreen> createState() => _StudentMapResultsScreenState();
}

class _StudentMapResultsScreenState extends State<StudentMapResultsScreen> {
  final _mapController = MapController();
  final _api = ApiService();

  // Estimation globale pour la requête
  PriceEstimate? _estimate;
  bool _loadingEstimate = true;
  String? _estimateError;

  // ---------- Helpers temps ----------
  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // "HH:MM:SS" -> minutes
  int _parseHmsToMinutes(String hms) {
    final p = hms.split(':');
    final h = int.parse(p[0]);
    final m = int.parse(p[1]);
    return h * 60 + m;
  }

  TimeOfDay _todFromMinutes(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

  String _fmtDisplay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';

  String _fmtHms(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

  bool _availabilityCoversRange(Map<String, dynamic> av, TimeOfDayRange want) {
    final avStart = _parseHmsToMinutes(av['start_time'] as String);
    final avEnd   = _parseHmsToMinutes(av['end_time']   as String);
    final wStart  = _toMinutes(want.start);
    final wEnd    = _toMinutes(want.end);
    return avStart <= wStart && avEnd >= wEnd;
  }

  /// Retourne (availability, overlapRange) avec meilleur chevauchement >= minOverlapMinutes, sinon null.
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

  List<_MarkerData> get _markers {
    final items = <_MarkerData>[];

    // Étudiant (centre)
    items.add(_MarkerData(
      latLng: LatLng(widget.latitude, widget.longitude),
      kind: _MarkerKind.student,
      title: "Vous êtes ici",
    ));

    // Tuteurs
    for (final r in widget.results) {
      final t = r.tutor;
      if (t.latitude == null || t.longitude == null) continue;
      items.add(_MarkerData(
        latLng: LatLng(t.latitude!, t.longitude!),
        kind: _MarkerKind.tutor,
        title: (t.firstName != null || t.lastName != null)
            ? '${t.firstName ?? ''} ${t.lastName ?? ''}'.trim()
            : t.email,
        subtitle: [
          if (r.averageRating != null) 'Note: ${r.averageRating!.toStringAsFixed(2)}',
          'Dist.: ${r.distanceKm.toStringAsFixed(1)} km',
        ].join(' • '),
        data: r,
      ));
    }
    return items;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitToMarkers());
    _loadEstimate();
  }

  Future<void> _loadEstimate() async {
    setState(() { _loadingEstimate = true; _estimateError = null; });
    try {
      final est = await _api.getPriceEstimate(
        subjectId: widget.subjectId,
        latitude: widget.latitude,
        longitude: widget.longitude,
        durationMin: widget.durationMin,
        mode: widget.mode,
        desiredDayOfWeek: widget.desiredDayOfWeek,
        desiredStartTime: _fmtHms(widget.timeRange.start),
        desiredEndTime: _fmtHms(widget.timeRange.end),
      );
      setState(() => _estimate = est);
    } catch (e) {
      setState(() => _estimateError = e.toString());
    }
    setState(() => _loadingEstimate = false);
  }

  void _fitToMarkers() {
    final mks = _markers;
    if (mks.isEmpty) return;

    if (mks.length == 1) {
      _mapController.move(mks.first.latLng, 14);
      return;
    }

    final pts = mks.map((e) => e.latLng).toList();
    final bounds = LatLngBounds(pts.first, pts.first);
    for (final p in pts.skip(1)) {
      bounds.extend(p);
    }

    _mapController.fitBounds(
      bounds,
      options: const FitBoundsOptions(padding: EdgeInsets.all(32)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final markersData = _markers;

    final markerWidgets = markersData.map((m) {
      return Marker(
        width: 44,
        height: 44,
        point: m.latLng,
        child: GestureDetector(
          onTap: () => _onMarkerTap(m),
          child: _buildMarker(m),
        ),
      );
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tuteurs sur la carte'),
        actions: [
          IconButton(
            tooltip: 'Liste',
            icon: const Icon(Icons.list),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TutorResultsScreen(
                    results: widget.results,
                    subjectId: widget.subjectId,
                    date: widget.date,
                    timeRange: widget.timeRange,
                    latitude: widget.latitude,
                    longitude: widget.longitude,
                    mode: widget.mode,
                    durationMin: widget.durationMin,
                    desiredDayOfWeek: widget.desiredDayOfWeek,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Ma position',
            icon: const Icon(Icons.my_location),
            onPressed: () {
              _mapController.move(LatLng(widget.latitude, widget.longitude), 14);
            },
          ),
        ],
      ),
      body: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          center: LatLng(widget.latitude, widget.longitude),
          zoom: 13,
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
            subdomains: const ['a', 'b', 'c'],
            userAgentPackageName: 'com.example.tutorat',
          ),
          MarkerClusterLayerWidget(
            options: MarkerClusterLayerOptions(
              markers: markerWidgets,
              maxClusterRadius: 60,
              size: const Size(40, 40),
              zoomToBoundsOnClick: true,
              builder: (context, clustered) {
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.85),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${clustered.length}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarker(_MarkerData m) {
    switch (m.kind) {
      case _MarkerKind.student:
        return const Icon(Icons.person_pin_circle, size: 36, color: Colors.blue);
      case _MarkerKind.tutor:
        return const Icon(Icons.location_on, size: 36, color: Colors.redAccent);
    }
  }

  void _onMarkerTap(_MarkerData m) {
    if (m.kind == _MarkerKind.student) return;
    final r = m.data as TutorSearchResult?;
    if (r == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TutorInfoSheet(
        result: r,
        estimate: _estimate,
        loadingEstimate: _loadingEstimate,
        estimateError: _estimateError,
        onRequestSession: () {
          Navigator.pop(context);
          _openBookingFlow(r); // <-- NOUVELLE VERSION : pas de liste déroulante, on réutilise la plage demandée
        },
        onViewProfile: () async {
          final tutorId = r.tutor.id!;
          final res = await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TutorPublicProfileScreen(tutorId: tutorId)),
          );
          if (res == 'book') {
            _openBookingFlow(r);
          }
        },
      ),
    );
  }

  // ---------- Bottom-sheet de confirmation ----------
  Future<bool?> _showConfirmBottomSheet({
    required TutorSearchResult tutor,
    required DateTime date,
    required TimeOfDayRange requested,
    required bool isPartial,
    TimeOfDayRange? proposed,             // pour partiel
    PriceEstimate? estimate,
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

  // ---------- Nouveau flow de réservation : réutilise la plage demandée ----------
  Future<void> _openBookingFlow(TutorSearchResult r) async {
    try {
      final want = widget.timeRange;
      final day = widget.desiredDayOfWeek;

      // 1) Dispos du tuteur
      final avs = await _api.getTutorAvailabilities(r.tutor.id!);
      if (avs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ce tuteur n’a pas encore de disponibilités.')),
        );
        return;
      }

      // 2) Filtrer sur le jour
      final sameDay = avs.where((a) => (a['day_of_week'] as int?) == day).toList();

      // 3) Chercher une dispo couvrant entièrement la plage
      Map<String, dynamic>? chosen;
      bool isPartial = false;
      TimeOfDayRange? overlapRange;

      for (final a in sameDay) {
        if (_availabilityCoversRange(a, want)) {
          chosen = a;
          break;
        }
      }

      // 4) Fallback meilleur chevauchement (≥30 min)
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

      // 5) Estimation (reuse si full, sinon recalcul durée chevauchée)
      PriceEstimate? estimate;
      try {
        if (!isPartial) {
          estimate = _estimate; // reuse estimation globale
          estimate ??= await _api.getPriceEstimate(
            subjectId: widget.subjectId,
            latitude: widget.latitude,
            longitude: widget.longitude,
            durationMin: widget.durationMin,
            mode: widget.mode,
            desiredDayOfWeek: day,
            desiredStartTime: _fmtHms(want.start),
            desiredEndTime: _fmtHms(want.end),
          );
        } else {
          final ovMin = _toMinutes(overlapRange!.end) - _toMinutes(overlapRange.start);
          estimate = await _api.getPriceEstimate(
            subjectId: widget.subjectId,
            latitude: widget.latitude,
            longitude: widget.longitude,
            durationMin: ovMin,
            mode: widget.mode,
            desiredDayOfWeek: day,
            desiredStartTime: _fmtHms(overlapRange.start),
            desiredEndTime: _fmtHms(overlapRange.end),
          );
        }
      } catch (_) {
        estimate = null;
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

      // 7) Calcul de l'heure de début pour la réservation
      final startForBooking = isPartial ? overlapRange!.start : want.start;
      final startMin = _toMinutes(startForBooking);
      final scheduledFor = DateTime(
        widget.date.year, widget.date.month, widget.date.day,
        startMin ~/ 60, startMin % 60,
      );

      // 8) Créer la réservation
      final booking = await _api.createBooking(
        tutorId: r.tutor.id!,
        availabilityId: chosen['id'] as int,
        scheduledFor: scheduledFor,
      );
      final bookingId = booking['id'] as int;

      // 9) PaymentIntent (backend -> client_secret)
      final intent = await _api.createPaymentIntent(
        bookingId: bookingId,
        currency: 'cad',
      );
      final clientSecret = intent['client_secret'] as String;

      // 10) Stripe PaymentSheet
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: merchantDisplayName,
          style: ThemeMode.system,
          allowsDelayedPaymentMethods: true,
        ),
      );
      await Stripe.instance.presentPaymentSheet();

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
    } on StripeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paiement annulé/échoué: ${e.error.localizedMessage ?? e.toString()}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }
}

enum _MarkerKind { student, tutor }

class _MarkerData {
  final LatLng latLng;
  final _MarkerKind kind;
  final String title;
  final String? subtitle;
  final Object? data;

  _MarkerData({
    required this.latLng,
    required this.kind,
    required this.title,
    this.subtitle,
    this.data,
  });
}

class _TutorInfoSheet extends StatelessWidget {
  final TutorSearchResult result;
  final PriceEstimate? estimate;
  final bool loadingEstimate;
  final String? estimateError;

  final VoidCallback onRequestSession;
  final VoidCallback onViewProfile;

  const _TutorInfoSheet({
    required this.result,
    required this.onRequestSession,
    required this.onViewProfile,
    this.estimate,
    this.loadingEstimate = false,
    this.estimateError,
  });

  @override
  Widget build(BuildContext context) {
    final t = result.tutor;

    Widget _estimationWidget() {
      if (loadingEstimate) return const Text('Calcul de l’estimation…');
      if (estimateError != null) {
        return Text('Estimation indisponible: $estimateError', style: const TextStyle(color: Colors.red));
      }
      if (estimate == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          Text('≈ ${(estimate!.hourlyCents/100).toStringAsFixed(2)} \$ / h'),
          Text('Estimation ~ ${(estimate!.estimatedTotalCents/100).toStringAsFixed(2)} \$'),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 16, right: 16, top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const CircleAvatar(child: Icon(Icons.school)),
            const SizedBox(width: 12),
            Expanded(child: Text(
              (t.firstName != null || t.lastName != null)
                ? '${t.firstName ?? ''} ${t.lastName ?? ''}'.trim()
                : t.email,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            )),
          ]),
          const SizedBox(height: 8),
          if (result.averageRating != null)
            Text('Note: ${result.averageRating!.toStringAsFixed(2)}'),
          Text('Distance ~ ${result.distanceKm.toStringAsFixed(1)} km'),
          const SizedBox(height: 8),

          _estimationWidget(),

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onViewProfile,
                  icon: const Icon(Icons.info_outline),
                  label: const Text('Voir le profil'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onRequestSession,
                  icon: const Icon(Icons.calendar_month),
                  label: const Text('Demander une séance'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

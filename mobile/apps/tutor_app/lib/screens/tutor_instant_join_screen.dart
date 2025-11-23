// tutor_app/lib/screens/tutor_instant_join_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

import 'package:tutorat_core/services/api_service.dart';
import 'package:tutorat_core/utils/constants.dart'; // baseUrl
import '../widgets/instant_session_dialog.dart';
import 'package:tutorat_core/models/help_request_match.dart';


class TutorInstantJoinScreen extends StatefulWidget {
  /// Si défini (ex. via FCM), on rejoint directement cette demande
  final String? forcedHelpRequestId;
  const TutorInstantJoinScreen({super.key, this.forcedHelpRequestId});

  @override
  State<TutorInstantJoinScreen> createState() => _TutorInstantJoinScreenState();
}

class _TutorInstantJoinScreenState extends State<TutorInstantJoinScreen> {
  final _api = ApiService();
  final _storage = const FlutterSecureStorage();

  bool _loading = true;
  String? _error;

  // La "meilleure" demande instantanée sélectionnée
  HelpRequestMatch? _best;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Cas FCM: ouvrir directement la demande ciblée (sans passer par la liste)
    if (widget.forcedHelpRequestId != null && widget.forcedHelpRequestId!.isNotEmpty) {
      setState(() => _loading = false);
      await _acceptAndOpen(widget.forcedHelpRequestId!);
      return;
    }
    await _pickBestAndOpen();
  }

  /// Récupère les matches et choisit la meilleure demande **instantanée**,
  /// puis l’accepte et ouvre la messagerie.
  Future<void> _pickBestAndOpen() async {
    setState(() { _loading = true; _error = null; _best = null; });

    try {
      // On récupère les demandes compatibles (l’API renvoie un mix possible).
      final matches = await _api.getTutorMatches(
        sortBy: 'distance',
        order: 'asc',
        page: 1,
        pageSize: 20,
      );

      // Filtrer côté client pour garder uniquement l’Aide Express
      final instant = matches.where((m) => (m.request.isInstant == true)).toList();

      if (instant.isEmpty) {
        setState(() {
          _loading = false;
          _error = "Aucune demande instantanée à proximité pour l’instant.";
        });
        return;
      }

      final best = instant.first;
      setState(() { _best = best; _loading = false; });

      // 👉 On ACCEPTE avant d'ouvrir la session (pas d’écran de disponibilités)
      await _acceptAndOpen(best.request.id.toString());
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  /// Accepte côté backend, ping WS “tutor_joined” pour lever l’attente chez l’étudiant,
  /// puis ouvre le dialog de messagerie (même room WS).
  Future<void> _acceptAndOpen(String helpRequestId) async {
    // 1) Acceptation côté backend (gère 409 si déjà pris)
    try {
      await _api.acceptInstantHelpRequest(int.parse(helpRequestId));
    } catch (e) {
      // Si déjà acceptée par un autre tuteur on peut informer et arrêter ici,
      // ou tenter quand même d’ouvrir la session si ton backend permet les observateurs.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Acceptation: $e")),
        );
      }
    }

    // 2) Ping WebSocket pour réveiller l’étudiant immédiatement
    unawaited(_emitTutorJoinedOnce(helpRequestId));

    // 3) Ouvrir la messagerie instantanée (WS/chat/RTC gérés par le dialog)
    await _openDialogFor(helpRequestId);
  }

  // Émet un "tutor_joined" rapide sur la room WS correspondante
  Future<void> _emitTutorJoinedOnce(String helpRequestId) async {
    try {
      final jwt = await _storage.read(key: 'access_token');
      if (jwt == null || jwt.isEmpty) return;

      final uri = _buildWsUri(helpRequestId, jwt);
      final ch = IOWebSocketChannel.connect(uri);

      ch.sink.add(json.encode({"type": "join", "role": "tutor"}));
      ch.sink.add(json.encode({"type": "tutor_joined"}));

      await Future.delayed(const Duration(milliseconds: 150));
      await ch.sink.close(ws_status.normalClosure);
    } catch (_) {
      // silencieux: le dialog prendra le relais
    }
  }

  Uri _buildWsUri(String helpRequestId, String jwt) {
    final httpUri = Uri.parse(baseUrl); // ex: http://10.0.2.2:8000
    final scheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return Uri(
      scheme: scheme,
      host: httpUri.host,
      port: httpUri.hasPort ? httpUri.port : (httpUri.scheme == 'https' ? 443 : 80),
      path: '/ws/instant-help/$helpRequestId',
      queryParameters: {'token': jwt},
    );
  }

  Future<void> _openDialogFor(String helpRequestId) async {
    if (!mounted) return;

    final title = _best != null
        ? 'Aide ${_best!.request.objective ?? "instantanée"} — #${_best!.request.subjectId}'
        : 'Aide instantanée';
    final subtitle = _best != null
        ? (_best!.distanceKm != null
            ? 'À ~${_best!.distanceKm!.toStringAsFixed(1)} km • ${_best!.request.mode ?? "mode ?"}'
            : (_best!.request.mode ?? ''))
        : 'Connexion en cours…';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => InstantSessionDialog(
        title: title,
        subtitle: subtitle,
        helpRequestId: helpRequestId,
        isTutor: true,                  // ✅ côté tuteur
        showSimulateJoinButton: false,  // ✅ pas de bouton test côté tuteur
      ),
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Session terminée')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demandes proches')),
      body: _buildBody(),
      floatingActionButton: (_loading || _best == null)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _acceptAndOpen(_best!.request.id.toString()),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Accepter'),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pickBestAndOpen,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    if (_best == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Aucune demande à proximité pour l’instant."),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickBestAndOpen,
                icon: const Icon(Icons.near_me),
                label: const Text('Chercher à nouveau'),
              ),
            ],
          ),
        ),
      );
    }

    final r = _best!.request;
    final dist = _best!.distanceKm != null
        ? '${_best!.distanceKm!.toStringAsFixed(1)} km'
        : 'distance ?';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.bolt_outlined),
            title: Text(r.objective ?? 'Aide instantanée'),
            subtitle: Text('Sujet #${r.subjectId} • $dist • ${r.mode ?? "mode ?"}'),
            trailing: FilledButton(
              onPressed: () => _acceptAndOpen(r.id.toString()),
              child: const Text('Accepter'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Astuce : laissez cet écran ouvert “En service”. '
          'À chaque nouvelle demande, appuyez sur “Accepter” pour vous connecter instantanément.',
        ),
      ],
    );
  }
}

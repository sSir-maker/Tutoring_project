// tutor_app/lib/screens/tutor_instant_join_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:tutorat_core/tutorat_core.dart'; // ApiService, HelpRequestMatch, baseUrl

import '../widgets/instant_session_dialog.dart';

// ------------------------------------------------------------
// Ecran "Auto-join" pour les tuteurs
// ------------------------------------------------------------
class TutorInstantJoinScreen extends StatefulWidget {
  /// Optionnel: si tu veux forcer un helpRequestId précis (par ex. depuis une notif)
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

  // Meilleure demande trouvée
  HelpRequestMatch? _best;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (widget.forcedHelpRequestId != null) {
      // On a un ID reçu (ex. via FCM) => on ouvre directement
      _loading = false;
      setState(() {});
      _openDialogFor(widget.forcedHelpRequestId!);
      return;
    }
    await _pickBestAndOpen();
  }

  // ------------------------------------------------------------
  // Sélection de la meilleure demande
  // ------------------------------------------------------------
  Future<void> _pickBestAndOpen() async {
    setState(() {
      _loading = true;
      _error = null;
      _best = null;
    });

    try {
      final matches = await _api.getTutorMatches(
        sortBy: 'distance',
        order: 'asc',
        page: 1,
        pageSize: 20,
      );

      if (matches.isEmpty) {
        setState(() {
          _loading = false;
          _error = "Aucune demande proche pour l'instant.";
        });
        return;
      }

      final best = matches.first;

      setState(() {
        _best = best;
        _loading = false;
      });

      // Ouvrir immédiatement la session
      _openDialogFor(best.request.id.toString());
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ------------------------------------------------------------
  // Connexion WS "fantôme" pour émettre tutor_joined dès l’arrivée
  // (le vrai chat/RTC est géré par le dialog)
  // ------------------------------------------------------------
  Future<void> _emitTutorJoinedOnce(String helpRequestId) async {
    try {
      final jwt = await _storage.read(key: 'access_token');
      if (jwt == null || jwt.isEmpty) return;

      final url = _wsUrl(helpRequestId, jwt);
      final channel = IOWebSocketChannel.connect(Uri.parse(url));

      channel.sink.add(json.encode({"type": "join", "role": "tutor"}));
      channel.sink.add(json.encode({"type": "tutor_joined"}));

      await Future.delayed(const Duration(milliseconds: 200));
      await channel.sink.close(ws_status.normalClosure);
    } catch (_) {
      // ignore; le dialog prendra le relais
    }
  }

  String _wsUrl(String helpRequestId, String jwt) {
    final uri = Uri.parse(baseUrl);
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
  return Uri(
    scheme: scheme,
    host: uri.host,
    port: (uri.hasPort && uri.port != 0) ? uri.port : null,
    // ÉTAIT: '/ws/instant/$helpRequestId'
    // DOIT ÊTRE:
    path: '/ws/instant-help/$helpRequestId',
    queryParameters: {'token': jwt},
  ).toString();
}

  // ------------------------------------------------------------
  // Ouvrir le dialog de session instantanée
  // ------------------------------------------------------------
  Future<void> _openDialogFor(String helpRequestId) async {
    unawaited(_emitTutorJoinedOnce(helpRequestId));

    if (!mounted) return;

    final title = _best != null
        ? 'Aide ${_best!.request.objective ?? "instantanée"} — #${_best!.request.subjectId}'
        : 'Aide instantanée';
    final subtitle = _best != null
        ? (_best!.distanceKm != null
            ? 'À ~${_best!.distanceKm!.toStringAsFixed(1)} km — ${_best!.request.mode ?? "mode ?"}'
            : (_best!.request.mode ?? ''))
        : 'Connexion en cours…';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => InstantSessionDialog(
        title: title,
        subtitle: subtitle,
        helpRequestId: helpRequestId,
      ),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session terminée')),
      );
      // Optionnel: relancer la recherche automatique
      // await _pickBestAndOpen();
    }
  }

  // ------------------------------------------------------------
  // UI
  // ------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demandes proches')),
      body: _buildBody(),
      floatingActionButton: (_loading || _best == null)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openDialogFor(_best!.request.id.toString()),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Rejoindre'),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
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
              onPressed: () => _openDialogFor(r.id.toString()),
              child: const Text('Rejoindre'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Astuce : laissez ce screen ouvert “En service”. A chaque nouvelle demande, '
          'vous pouvez re-cliquer “Rejoindre” pour vous connecter instantanément.',
        ),
      ],
    );
  }
}

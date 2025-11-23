// lib/widgets/instant_session_dialog.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as ws;
import 'package:flutter_stripe/flutter_stripe.dart' as stripe;
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:tutorat_core/services/api_service.dart';
import 'package:tutorat_core/utils/constants.dart'; // baseUrl, merchantDisplayName

class InstantSessionDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String helpRequestId;

  /// Indique si ce dialog est ouvert côté tuteur (true) ou étudiant (false)
  final bool isTutor;

  /// Bouton de debug pour simuler l’arrivée du tuteur (étudiant seulement)
  final bool showSimulateJoinButton;

  final void Function()? onCallAudio;
  final void Function()? onCallVideo;
  final void Function()? onEnd;

  const InstantSessionDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.helpRequestId,
    this.isTutor = false,
    this.showSimulateJoinButton = false,
    this.onCallAudio,
    this.onCallVideo,
    this.onEnd,
  });

  @override
  State<InstantSessionDialog> createState() => _InstantSessionDialogState();
}

class _InstantSessionDialogState extends State<InstantSessionDialog> {
  final _api = ApiService();
  final _storage = const FlutterSecureStorage();

  late IOWebSocketChannel _ws;
  StreamSubscription? _wsSub;

  final _msgs = <_Msg>[];
  final _input = TextEditingController();

  bool _joinedByTutor = false; // pour l’UI “en attente…”
  bool _running = false;
  int _elapsedSec = 0;
  Timer? _timer;

  // WebRTC (facultatif)
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final _remoteRenderer = RTCVideoRenderer();
  final _localRenderer = RTCVideoRenderer();
  bool _inCall = false;
  int _iceRetry = 0;

  int? _currentBookingId;

  @override
  void initState() {
    super.initState();
    _remoteRenderer.initialize();
    _localRenderer.initialize();
    _connectWS();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _wsSub?.cancel();
    _ws.sink.close(ws.normalClosure);
    _hangup();
    _remoteRenderer.dispose();
    _localRenderer.dispose();
    super.dispose();
  }

  void _safeSet(VoidCallback f) { if (mounted) setState(f); }

  Uri _buildWsUri(String jwt) {
    final httpUri = Uri.parse(baseUrl);
    final scheme = (httpUri.scheme == 'https') ? 'wss' : 'ws';
    return Uri(
      scheme: scheme,
      host: httpUri.host,
      port: httpUri.hasPort ? httpUri.port : (httpUri.scheme == 'https' ? 443 : 80),
      path: '/ws/instant-help/${widget.helpRequestId}',
      queryParameters: {'token': jwt},
    );
  }

  Future<void> _connectWS() async {
    try {
      final jwt = await _storage.read(key: 'access_token');
      if (jwt == null || jwt.isEmpty) {
        throw Exception('JWT manquant, reconnecte-toi.');
      }
      final uri = _buildWsUri(jwt);
      _ws = IOWebSocketChannel.connect(uri);

      _wsSub?.cancel();
      _wsSub = _ws.stream.listen(_onWsData, onError: (_) {}, onDone: () {});

      // Déclare la présence + le rôle
      _ws.sink.add(json.encode({"type": "join", "role": widget.isTutor ? "tutor" : "student"}));

      // Côté tuteur : lève immédiatement le flag côté étudiant
      if (widget.isTutor) {
        _ws.sink.add(json.encode({"type": "tutor_joined"}));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connexion temps réel échouée: $e')),
      );
    }
  }

  void _onWsData(dynamic raw) {
    try {
      final m = json.decode(raw as String) as Map<String, dynamic>;
      final type = (m['type'] ?? '').toString();

      switch (type) {
        // ✅ le serveur renvoie 'chat_text'
        case 'chat_text':
        _safeSet(() => _msgs.add(_Msg.text(m['text']?.toString() ?? '', fromMe: false)));
        break;

        case 'chat_message':
          _safeSet(() => _msgs.add(_Msg.text(m['text']?.toString() ?? '', fromMe: false)));
          break;

        case 'chat_image':
          _safeSet(() => _msgs.add(_Msg.image(m['url']?.toString() ?? '', fromMe: false)));
          break;

        case 'tutor_joined':
          _safeSet(() => _joinedByTutor = true);
          break;

        case 'user_joined':
          // Optionnel : afficher une info si besoin
          final user = (m['user'] as Map<String, dynamic>?) ?? const {};
          final isTutor = user['is_tutor'] == true;
          if (!widget.isTutor && isTutor) {
            _safeSet(() => _joinedByTutor = true);
        }
          break;

        case 'session_started': // émis par le serveur quand on envoie "session_start"
        case 'start':
          _startTimer();
          break;

        case 'session_ended': // émis par le serveur quand on envoie "session_end"
        case 'end':
          _stopTimer();
          break;

        case 'billing_ready':
            if (!widget.isTutor) {
              final cs = m['client_secret'] as String?;
              _currentBookingId = (m['booking_id'] as num?)?.toInt();
              if (cs != null && cs.isNotEmpty) {
                unawaited(() async {
                  try {
                    await stripe.Stripe.instance.initPaymentSheet(
                      paymentSheetParameters: stripe.SetupPaymentSheetParameters(
                        paymentIntentClientSecret: cs,
                        merchantDisplayName: merchantDisplayName,
                      ),
                    );
                    await stripe.Stripe.instance.presentPaymentSheet();
                    _ws.sink.add(json.encode({"type": "session_start"}));
                    _startTimer();
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Paiement: $e')),
                    );
                  }
                }());
              }
            }
          break;

        // Si tu gères WebRTC côté serveur (non implémenté dans ton WS actuel),
        // ces messages seraient routés ici.
        case 'webrtc_offer':
          _onRemoteOffer(m['sdp'] as String);
          break;
        case 'webrtc_answer':
          _onRemoteAnswer(m['sdp'] as String);
          break;
        case 'webrtc_ice':
          _onRemoteIce(m['candidate']);
          break;
      }
    } catch (_) {
      // ignore parse errors
    }
  }

  // --- Timer / facturation (optionnel) ---
  void _startTimer() {
    if (_running) return;
    _safeSet(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _safeSet(() => _elapsedSec++);
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _safeSet(() => _running = false);
  }

  String _fmtElapsed() {
    final m = (_elapsedSec ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsedSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // --- Chat ---
  Future<void> _sendText() async {
    final t = _input.text.trim();
    if (t.isEmpty) return;
    _safeSet(() {
      _msgs.add(_Msg.text(t, fromMe: true));
      _input.clear();
    });
    _ws.sink.add(json.encode({"type": "chat_message", "text": t}));
  }

  Future<void> _pickAndSendImage() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img == null) return;

    try {
      final url = await _api.uploadChatImage(File(img.path));
      _safeSet(() => _msgs.add(_Msg.image(url, fromMe: true)));
      _ws.sink.add(json.encode({"type": "chat_image", "url": url}));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload échoué: $e')),
      );
    }
  }

  // --- Debug côté étudiant: simuler "tutor_joined" + démarrer la session ---
  Future<void> _simulateTutorJoinAndAuthorize() async {
    if (widget.isTutor) return; // pas côté tuteur
    _ws.sink.add(json.encode({"type": "tutor_joined"}));
    _safeSet(() => _joinedByTutor = true);

    // (Optionnel) Paiement -> start
    try {
      final start = await _api.instantStart(
        helpRequestId: int.parse(widget.helpRequestId),
        tutorId: 1, // tuteur factice en dev
        currency: 'cad',
      );
      final clientSecret = start['client_secret'] as String?;
      if (clientSecret != null && clientSecret.isNotEmpty) {
        await stripe.Stripe.instance.initPaymentSheet(
          paymentSheetParameters: stripe.SetupPaymentSheetParameters(
            paymentIntentClientSecret: clientSecret,
            merchantDisplayName: merchantDisplayName,
          ),
        );
        await stripe.Stripe.instance.presentPaymentSheet();
      }
      _currentBookingId = start['booking_id'] as int?;
      _ws.sink.add(json.encode({"type": "session_start"})); // ✅ aligné serveur
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paiement/Start échoué: $e')),
      );
    }
  }

  Future<void> _endAndCapture() async {
    try {
      if (_currentBookingId != null) {
        await _api.instantComplete(
          bookingId: _currentBookingId!,
          durationSeconds: _elapsedSec,
        );
      }
      _ws.sink.add(json.encode({"type": "session_end"})); // ✅ aligné serveur
      _stopTimer();
      widget.onEnd?.call();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Séance terminée ✅')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur capture: $e')),
      );
    }
  }

  // --- WebRTC (placeholder, pas géré par ton WS actuel) ---
  Future<void> _ensurePeer({bool video = true}) async {
    if (_pc != null) return;
    final config = {
      "iceServers": [
        {"urls": ["stun:stun.l.google.com:19302"]}
      ]
    };
    _pc = await createPeerConnection(config);

    _pc!.onIceCandidate = (c) {
      if (c.candidate != null) {
        _ws.sink.add(json.encode({
          "type": "webrtc_ice",
          "candidate": {
            "candidate": c.candidate,
            "sdpMid": c.sdpMid,
            "sdpMlineIndex": c.sdpMLineIndex
          }
        }));
      }
    };
    _pc!.onConnectionState = (state) async {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed && _iceRetry < 2) {
        _iceRetry++;
        await _renegotiate();
      }
    };
    _pc!.onIceConnectionState = (state) async {
      if (state == RTCIceConnectionState.RTCIceConnectionStateDisconnected && _iceRetry < 2) {
        _iceRetry++;
        await _renegotiate();
      }
    };
    _pc!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams[0];
      }
    };

    final media = <String, dynamic>{"audio": true};
    if (video) media["video"] = {"facingMode": "user"};

    _localStream = await navigator.mediaDevices.getUserMedia(media);
    for (var t in _localStream!.getTracks()) {
      await _pc!.addTrack(t, _localStream!);
    }
    _localRenderer.srcObject = _localStream;
  }

  Future<void> _renegotiate() async {
    if (_pc == null) return;
    try {
      final offer = await _pc!.createOffer();
      await _pc!.setLocalDescription(offer);
      _ws.sink.add(json.encode({"type": "webrtc_offer", "sdp": offer.sdp}));
    } catch (_) {}
  }

  Future<void> _call({bool video = true}) async {
    await _ensurePeer(video: video);
    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);
    _ws.sink.add(json.encode({"type": "webrtc_offer", "sdp": offer.sdp}));
    _safeSet(() => _inCall = true);
  }

  Future<void> _onRemoteOffer(String sdp) async {
    await _ensurePeer(video: true);
    await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    final ans = await _pc!.createAnswer();
    await _pc!.setLocalDescription(ans);
    _ws.sink.add(json.encode({"type": "webrtc_answer", "sdp": ans.sdp}));
    _safeSet(() => _inCall = true);
  }

  Future<void> _onRemoteAnswer(String sdp) async {
    await _pc?.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
  }

  Future<void> _onRemoteIce(dynamic cand) async {
    if (cand == null) return;
    try {
      await _pc?.addCandidate(RTCIceCandidate(cand['candidate'], cand['sdpMid'], cand['sdpMlineIndex']));
    } catch (_) {}
  }

  Future<void> _hangup() async {
    await _pc?.close();
    await _localStream?.dispose();
    _pc = null; _localStream = null;
    _safeSet(() => _inCall = false);
  }

  @override
  Widget build(BuildContext context) {
    final waiting = !widget.isTutor && !_joinedByTutor;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16, right: 16, top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Expanded(child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
                if (_running) Chip(label: Text(_fmtElapsed())),
                IconButton(
                  onPressed: _endAndCapture,
                  icon: const Icon(Icons.stop_circle_outlined),
                  tooltip: 'Terminer',
                ),
              ],
            ),
            Align(alignment: Alignment.centerLeft, child: Text(widget.subtitle)),

            const SizedBox(height: 8),

            if (waiting)
              Row(
                children: const [
                  SizedBox(width: 4),
                  CircularProgressIndicator(strokeWidth: 2),
                  SizedBox(width: 10),
                  Text("En attente d’un tuteur…"),
                ],
              ),

            const SizedBox(height: 8),

            // Video (si en appel)
            if (_inCall) ...[
              AspectRatio(
                aspectRatio: 16 / 9,
                child: RTCVideoView(
                  _remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(height: 90, child: RTCVideoView(_localRenderer, mirror: true)),
              const SizedBox(height: 8),
            ],

            // Messages
            SizedBox(
              height: 220,
              child: ListView.builder(
                itemCount: _msgs.length,
                itemBuilder: (_, i) => _msgs[i].build(context),
              ),
            ),

            // Actions (audio/vidéo)
            Row(
              children: [
                IconButton(onPressed: () => _call(video: false), icon: const Icon(Icons.call)),
                const SizedBox(width: 8),
                IconButton(onPressed: () => _call(video: true), icon: const Icon(Icons.videocam)),
                const Spacer(),
                if (!widget.isTutor && widget.showSimulateJoinButton && !_joinedByTutor)
                  FilledButton(
                    onPressed: _simulateTutorJoinAndAuthorize,
                    child: const Text('Simuler “tuteur rejoint”'),
                  ),
              ],
            ),

            // Input
            Row(
              children: [
                IconButton(onPressed: _pickAndSendImage, icon: const Icon(Icons.photo)),
                Expanded(
                  child: TextField(
                    controller: _input,
                    decoration: const InputDecoration(hintText: 'Écris ton message…'),
                    onSubmitted: (_) => _sendText(),
                  ),
                ),
                IconButton(onPressed: _sendText, icon: const Icon(Icons.send)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Msg {
  final String? text;
  final String? imageUrl;
  final bool fromMe;

  _Msg.text(this.text, {this.fromMe = false}) : imageUrl = null;
  _Msg.image(this.imageUrl, {this.fromMe = false}) : text = null;

  Widget build(BuildContext context) {
    final bubbleColor = fromMe
        ? Theme.of(context).colorScheme.primaryContainer
        : Colors.grey.shade300;

    final child = imageUrl != null
        ? Image.network(imageUrl!, height: 120)
        : Text(text ?? '');

    return Align(
      alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      ),
    );
  }
}

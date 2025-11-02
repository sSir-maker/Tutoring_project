// lib/widgets/instant_session_dialog.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as ws;
import 'package:flutter_stripe/flutter_stripe.dart' as stripe;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:tutorat_core/tutorat_core.dart'; // si tu y réexportes des éléments communs
import 'package:tutorat_core/services/api_service.dart';
import 'package:tutorat_core/utils/constants.dart'; // <- baseUrl, merchantDisplayName

class InstantSessionDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String helpRequestId;
  final bool showSimulateJoinButton;
  final void Function()? onCallAudio;
  final void Function()? onCallVideo;
  final void Function()? onEnd;

  const InstantSessionDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.helpRequestId,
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

  bool _joinedByTutor = false;
  bool _running = false;
  int _elapsedSec = 0;
  Timer? _timer;

  // WebRTC
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final _remoteRenderer = RTCVideoRenderer();
  final _localRenderer = RTCVideoRenderer();
  bool _inCall = false;
  int _iceRetry = 0;

  int? _currentBookingId;

  // ------------- lifecycle -------------
  @override
  void initState() {
    super.initState();
    _remoteRenderer.initialize();
    _localRenderer.initialize();
    _connectWS();
  }

  // ------------- helper anti setState après dispose -------------
  void _safeSetState(void Function() fn) {
    if (!mounted) return;
    setState(fn);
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

  // ------------- helpers -------------
  Uri _buildWsUri(String jwt) {
    // Convertit http(s) -> ws(s) + ajoute ?token=JWT
    final httpUri = Uri.parse(baseUrl); // ex: http://10.0.2.2:8000
    final scheme = (httpUri.scheme == 'https') ? 'wss' : 'ws';
    return Uri(
      scheme: scheme,
      host: httpUri.host,
      port: httpUri.hasPort ? httpUri.port : (httpUri.scheme == 'https' ? 443 : 80),
      path: '/ws/instant-help/${widget.helpRequestId}', // <<< endpoint correct
      queryParameters: {'token': jwt},                   // <<< auth
    );
  }

  Future<void> _connectWS() async {
    try {
      final jwt = await _storage.read(key: 'access_token');
      if (jwt == null || jwt.isEmpty) {
        throw Exception('JWT manquant (reconnecte-toi).');
      }
      final uri = _buildWsUri(jwt);
      _ws = IOWebSocketChannel.connect(uri);

      await _wsSub?.cancel();
      _wsSub = _ws.stream.listen(
        (raw) {
          try {
            final m = json.decode(raw as String) as Map<String, dynamic>;
            switch (m['type']) {
              case 'chat_text':
                _safeSetState(() => _msgs.add(_Msg.fromRemote(m['text'] as String)));
                break;
              case 'chat_image':
                _safeSetState(() => _msgs.add(_Msg.image(m['url'] as String)));
                break;
              case 'tutor_joined':
                _safeSetState(() => _joinedByTutor = true);
                final tid = (m['tutor_id'] as int?);
                if (tid != null && _currentBookingId == null) {
                  // Auto-start: autorisation via PaymentSheet (capture manuelle)
                  () async {
                    try {
                      final start = await _api.instantStart(
                        helpRequestId: int.parse(widget.helpRequestId),
                        tutorId: tid,
                        currency: 'cad',
                      );
                      final clientSecret = start['client_secret'] as String;

                      // NOTE: on reste cohérent avec le reste de ton code qui utilise SetupPaymentSheetParameters.
                      await stripe.Stripe.instance.initPaymentSheet(
                        paymentSheetParameters: stripe.SetupPaymentSheetParameters(
                          paymentIntentClientSecret: clientSecret,
                          merchantDisplayName: merchantDisplayName,
                        ),
                      );
                      await stripe.Stripe.instance.presentPaymentSheet();

                      _currentBookingId = start['booking_id'] as int;
                      _ws.sink.add(json.encode({"type":"start"}));
                      _startTimer();
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Paiement/Start échoué: $e')),
                      );
                    }
                  }();
                }
                break;
              case 'start':
                _startTimer();
                break;
              case 'end':
                _stopTimer();
                break;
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
            // ignore parsing errors
          }
        },
        onError: (e) {
          // logger si besoin
        },
        onDone: () {
          // fermé serveur ou réseau; ici pas de reconnexion auto
        },
      );

      // signale présence
      _ws.sink.add(json.encode({"type":"join","role":"student"}));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connexion temps réel échouée: $e')),
      );
    }
  }

  // ---------------- Timer ----------------
  void _startTimer() {
    if (_running) return;
    _safeSetState(() { _running = true; });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _safeSetState(() => _elapsedSec++);
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _safeSetState(() { _running = false; });
  }

  String _fmtElapsed() {
    final m = (_elapsedSec ~/ 60).toString().padLeft(2,'0');
    final s = (_elapsedSec % 60).toString().padLeft(2,'0');
    return '$m:$s';
  }

  // ------------- Chat -------------
  Future<void> _sendText() async {
    final t = _input.text.trim();
    if (t.isEmpty) return;
    _safeSetState(() { _msgs.add(_Msg.fromMe(t)); _input.clear(); });
    _ws.sink.add(json.encode({"type":"chat_text","text":t}));
  }

  Future<void> _pickAndSendImage() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img == null) return;
    try {
      final url = await _api.uploadChatImage(File(img.path));
      _safeSetState(() => _msgs.add(_Msg.image(url, fromMe: true)));
      _ws.sink.add(json.encode({"type":"chat_image","url": url}));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload échoué: $e')));
    }
  }


  // ignore: unused_element
  Future<void> _onTutorJoined(int tutorId) async {
  // 1) Créer (ou récupérer) la réservation instantanée côté backend
  //    et obtenir un client_secret (PaymentIntent en manual capture / setup intent).
  try {
    final start = await _api.instantStart(
      helpRequestId: int.parse(widget.helpRequestId),
      tutorId: tutorId,
      currency: 'cad',
    );
    final clientSecret = (start['client_secret'] as String?) ?? '';
    if (clientSecret.isEmpty) {
      throw Exception('client_secret manquant');
    }

    // 2) Présenter la feuille de paiement (autorisation)
    await stripe.Stripe.instance.initPaymentSheet(
      paymentSheetParameters: stripe.SetupPaymentSheetParameters(
        paymentIntentClientSecret: clientSecret,
        merchantDisplayName: merchantDisplayName,
      ),
    );
    await stripe.Stripe.instance.presentPaymentSheet();

    // 3) Mémoriser le booking et démarrer le timer
    _currentBookingId = start['booking_id'] as int?;
    _ws.sink.add(json.encode({"type": "start"}));
    _startTimer();
    _safeSetState(() => _joinedByTutor = true);
  } catch (e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Autorisation de paiement échouée: $e')),
    );
  }
}


  // ------------- Simulation “tuteur rejoint” + Stripe (autorisation) -------------
  Future<void> _simulateTutorJoinAndAuthorize() async {
    _ws.sink.add(json.encode({"type":"tutor_joined"}));
    _safeSetState(()=>_joinedByTutor = true);

    try {
      // tuteur factice id=1 (dev)
      final start = await _api.instantStart(helpRequestId: int.parse(widget.helpRequestId), tutorId: 1, currency: 'cad');
      final clientSecret = start['client_secret'] as String;

      await stripe.Stripe.instance.initPaymentSheet(
        paymentSheetParameters: stripe.SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: merchantDisplayName,
        ),
      );
      await stripe.Stripe.instance.presentPaymentSheet();

      _currentBookingId = start['booking_id'] as int;
      _ws.sink.add(json.encode({"type":"start"}));
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Paiement/Start échoué: $e')));
    }
  }

  Future<void> _endAndCapture() async {
    try {
      if (_currentBookingId != null) {
        await _api.instantComplete(bookingId: _currentBookingId!, durationSeconds: _elapsedSec);
      }
      _ws.sink.add(json.encode({"type":"end"}));
      _stopTimer();
      widget.onEnd?.call();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Séance terminée ✅')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur capture: $e')));
    }
  }

  // ------------- WebRTC -------------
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
          "type":"webrtc_ice",
          "candidate": {"candidate": c.candidate, "sdpMid": c.sdpMid, "sdpMlineIndex": c.sdpMLineIndex}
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
    if (video) media["video"] = {"facingMode":"user"};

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
      _ws.sink.add(json.encode({"type":"webrtc_offer","sdp": offer.sdp}));
    } catch (_) {}
  }

  Future<void> _call({bool video=true}) async {
    await _ensurePeer(video: video);
    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);
    _ws.sink.add(json.encode({"type":"webrtc_offer","sdp": offer.sdp}));
    _safeSetState(()=>_inCall=true);
  }

  Future<void> _onRemoteOffer(String sdp) async {
    await _ensurePeer(video:true);
    await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    final ans = await _pc!.createAnswer();
    await _pc!.setLocalDescription(ans);
    _ws.sink.add(json.encode({"type":"webrtc_answer","sdp": ans.sdp}));
    _safeSetState(()=>_inCall=true);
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
    _safeSetState(()=>_inCall=false);
  }

  // ------------- UI -------------
  @override
  Widget build(BuildContext context) {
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
                  icon: const Icon(Icons.stop_circle_outlined), tooltip: 'Terminer',
                ),
              ],
            ),
            Align(alignment: Alignment.centerLeft, child: Text(widget.subtitle)),

            const SizedBox(height: 8),

            // Video (si en appel)
            if (_inCall) ...[
              AspectRatio(
                aspectRatio: 16/9,
                child: RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 90,
                child: RTCVideoView(_localRenderer, mirror: true),
              ),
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
                IconButton(
                  onPressed: () => _call(video:false),
                  icon: const Icon(Icons.call)),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _call(video:true),
                  icon: const Icon(Icons.videocam)),
                const Spacer(),
                if (widget.showSimulateJoinButton && !_joinedByTutor)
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
  _Msg.text(this.text, {this.fromMe=false}) : imageUrl=null;
  _Msg.image(this.imageUrl, {this.fromMe=false}) : text=null;

  factory _Msg.fromMe(String t)=>_Msg.text(t, fromMe:true);
  factory _Msg.fromRemote(String t)=>_Msg.text(t, fromMe:false);

  Widget build(BuildContext context) {
    final bubbleColor = fromMe ? Theme.of(context).colorScheme.primaryContainer : Colors.grey.shade300;
    final child = imageUrl!=null ? Image.network(imageUrl!, height: 120) : Text(text ?? '');
    return Align(
      alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: BorderRadius.circular(12)),
        child: child,
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/constants.dart'; // baseUrl => on en déduit wsBaseUrl

String _wsUrlFromHttp(String httpBase) {
  // http://127.0.0.1:8000 -> ws://127.0.0.1:8000
  // https -> wss
  if (httpBase.startsWith('https://')) {
    return 'wss://${httpBase.substring(8)}';
  } else if (httpBase.startsWith('http://')) {
    return 'ws://${httpBase.substring(7)}';
  }
  // fallback
  return 'ws://$httpBase';
}

class RealtimeService {
  WebSocketChannel? _chan;
  StreamSubscription? _sub;

  final _storage = const FlutterSecureStorage();

  Future<void> connectInstantHelp({
    required String helpRequestId,
    required void Function(Map<String, dynamic> event) onEvent,
  }) async {
    final jwt = await _storage.read(key: 'access_token');
    if (jwt == null || jwt.isEmpty) throw Exception('No token for websocket');

    final wsBase = _wsUrlFromHttp(baseUrl);
    final uri = Uri.parse('$wsBase/ws/instant-help/$helpRequestId?token=$jwt');

    _chan = WebSocketChannel.connect(uri);
    _sub = _chan!.stream.listen((data) {
      try {
        final Map<String, dynamic> evt = json.decode(data as String);
        onEvent(evt);
      } catch (_) {}
    });
  }

  void send(Map<String, dynamic> msg) {
    final c = _chan;
    if (c == null) return;
    c.sink.add(json.encode(msg));
  }

  Future<void> close() async {
    await _sub?.cancel();
    await _chan?.sink.close();
    _sub = null;
    _chan = null;
  }
}
